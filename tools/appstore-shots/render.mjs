#!/usr/bin/env node
// Renders local HTML/SVG files to PNG with one headless Chrome (DevTools protocol, no npm packages).
//
//   node tools/appstore-shots/render.mjs jobs.json
//
// jobs.json: [{ "src": "/abs/file.html", "out": "/abs/out.png", "width": 1320, "height": 2868, "scale": 1 }, …]
// A job with "eval": "<js expression>" writes the expression's JSON value to `out` instead of a screenshot.
// width/height are CSS px; the PNG is width*scale × height*scale. Pages may set `window.renderReady = false`
// and flip it to true when their fonts/images are in; the renderer also waits for document.fonts.ready.
// Chrome: $CHROME, else Google Chrome.app, else Playwright's cached chrome-headless-shell.
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync, existsSync, readdirSync, mkdirSync, rmSync } from 'node:fs';
import { tmpdir, homedir } from 'node:os';
import { join, dirname } from 'node:path';
import { pathToFileURL } from 'node:url';

const jobs = JSON.parse(readFileSync(process.argv[2], 'utf8'));

function findChrome() {
  if (process.env.CHROME) return process.env.CHROME;
  const app = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
  if (existsSync(app)) return app;
  const pw = join(homedir(), 'Library/Caches/ms-playwright');
  for (const d of existsSync(pw) ? readdirSync(pw) : []) {
    const p = join(pw, d, 'chrome-headless-shell-mac-arm64/chrome-headless-shell');
    if (existsSync(p)) return p;
  }
  throw new Error('No Chrome found; set CHROME=/path/to/chrome');
}

const profile = mkdtempSync(join(tmpdir(), 'cal-render-'));
const chrome = spawn(findChrome(), [
  '--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-first-run', '--no-default-browser-check',
  '--allow-file-access-from-files', '--force-color-profile=srgb', '--font-render-hinting=none',
  `--user-data-dir=${profile}`, '--remote-debugging-port=0', 'about:blank',
], { stdio: ['ignore', 'ignore', 'pipe'] });

const wsUrl = await new Promise((resolve, reject) => {
  let buf = '';
  const t = setTimeout(() => reject(new Error('Chrome did not start')), 120000);
  chrome.stderr.on('data', (d) => {
    buf += d;
    const m = buf.match(/DevTools listening on (ws:\/\/\S+)/);
    if (m) { clearTimeout(t); resolve(m[1]); }
  });
});

const ws = new WebSocket(wsUrl);
await new Promise((r) => ws.addEventListener('open', r, { once: true }));
let nextId = 1;
const pending = new Map();
const waiters = [];
ws.addEventListener('message', (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) {
    const { resolve, reject } = pending.get(msg.id);
    pending.delete(msg.id);
    msg.error ? reject(new Error(JSON.stringify(msg.error))) : resolve(msg.result);
  } else if (msg.method) {
    for (const w of [...waiters]) if (w.method === msg.method && w.session === msg.sessionId) { waiters.splice(waiters.indexOf(w), 1); w.resolve(msg.params); }
  }
});
const send = (method, params = {}, sessionId) => new Promise((resolve, reject) => {
  const id = nextId++;
  pending.set(id, { resolve, reject });
  ws.send(JSON.stringify({ id, method, params, ...(sessionId ? { sessionId } : {}) }));
});
const once = (method, session) => new Promise((resolve) => waiters.push({ method, session, resolve }));

const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
const { sessionId: s } = await send('Target.attachToTarget', { targetId, flatten: true });
await send('Page.enable', {}, s);
await send('Runtime.enable', {}, s);

let failed = 0;
for (const job of jobs) {
  const scale = job.scale ?? 1;
  try {
    await send('Emulation.setDeviceMetricsOverride', { width: job.width, height: job.height, deviceScaleFactor: scale, mobile: false }, s);
    const loaded = once('Page.loadEventFired', s);
    await send('Page.navigate', { url: pathToFileURL(job.src).href }, s);
    await loaded;
    await send('Runtime.evaluate', {
      expression: `(async () => { await document.fonts.ready; const t0 = Date.now();
        while (window.renderReady === false && Date.now() - t0 < 20000) await new Promise(r => setTimeout(r, 50));
        await Promise.all([...document.images].map(i => i.complete ? 0 : new Promise(r => { i.onload = i.onerror = r; })));
        await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r))); })()`,
      awaitPromise: true,
    }, s);
    if (job.eval) {   // measurement job: write the expression's JSON value instead of a picture
      const r = await send('Runtime.evaluate', { expression: job.eval, returnByValue: true, awaitPromise: true }, s);
      mkdirSync(dirname(job.out), { recursive: true });
      writeFileSync(job.out, JSON.stringify(r.result.value));
      console.log(`ok   ${job.out}`);
      continue;
    }
    const { data } = await send('Page.captureScreenshot', {
      format: 'png', captureBeyondViewport: false,
      clip: { x: 0, y: 0, width: job.width, height: job.height, scale: 1 },
    }, s);
    mkdirSync(dirname(job.out), { recursive: true });
    writeFileSync(job.out, Buffer.from(data, 'base64'));
    console.log(`ok   ${job.out}`);
  } catch (e) {
    failed++;
    console.error(`FAIL ${job.src}: ${e.message}`);
  }
}
ws.close();
await new Promise((r) => { chrome.once('exit', r); chrome.kill(); });
try { rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); } catch { /* temp profile; harmless */ }
process.exit(failed ? 1 : 0);
