// Paste into the browser pane's JS console on http://127.0.0.1:8765/app.html (served by snapserver.py).
// snap(name, phoneEl) strips the live liquid-glass layers and POSTs a static copy of one phone to the server,
// which writes <out>/<name>.html. Drive the prototype into each state first (click chips, scroll, etc.).
window.wait = ms => new Promise(r => setTimeout(r, ms));
window.snap = async (name, ph) => {
  const c = ph.cloneNode(true);
  c.querySelectorAll('span[class*="gc-"]').forEach(e => e.remove());
  c.querySelectorAll('*').forEach(e => {
    const cl = e.getAttribute('class');
    if (cl && /gc-/.test(cl)) e.setAttribute('class', cl.split(/\s+/).filter(x => !/^gc-/.test(x)).join(' '));
    ['inert','tabindex','contenteditable','spellcheck','data-built','data-stamp','data-shape','aria-hidden'].forEach(a => e.removeAttribute(a));
    if (e.matches('.island,.add,.corner,.bar,.sheet,.tab,.tab-title,.mpk,.toast')) e.removeAttribute('style');
  });
  [...c.classList].forEach(x => { if (/^gc-/.test(x)) c.classList.remove(x); });
  c.removeAttribute('style'); c.removeAttribute('data-demo'); c.removeAttribute('data-glass-scheme');
  const st = ph.querySelector('.view').scrollTop, cv = c.querySelector('.view');
  if (st) cv.setAttribute('style', 'top:-' + st + 'px;overflow:hidden');
  ph.querySelectorAll('.whl .col,.ip').forEach((col, i) => {
    const cc = c.querySelectorAll('.whl .col,.ip')[i];
    // shift the children (padding can't go negative once scrolled past it)
    if (col.scrollTop) { cc.setAttribute('style', 'overflow:hidden'); [...cc.children].forEach(ch => ch.setAttribute('style', 'position:relative;top:-' + col.scrollTop + 'px')); }
  });
  const r = await fetch('/' + name, {method: 'POST', body: c.outerHTML});
  return name + ':' + (await r.text());
};
