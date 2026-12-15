#!/usr/bin/env python3
"""Cut, frame and encode the App Previews recorded by preview.sh.

    python3 -I tools/appstore-shots/preview_edit.py [--locales "en-US ko"|all] [--stills]

In: .build/preview-raw/<locale>/<clip>.mov + .t0/.t1 (one recording per beat, UITests/AppPreviewFlow.swift). Each
beat becomes a segment shown like the store screenshots: the listing's caption on the warm background (frames.py's
frame_html) and the live recording in the rounded screen card under it. Segments are joined with short cross-fades
and end on the app icon. Out (fastlane reads the set type IPHONE_67 = 6.9" from the name): docs/appstore/previews/<asc-locale>/IPHONE_67_preview.mp4 — 886 × 1920, 30 fps,
H.264 High, stereo AAC (silent), 15–30 s (only the .mp4 goes there: fastlane uploads that folder). Poster
frame = Today at 00:00:03:60 (upload.sh --previews); .build/preview-work/<locale>/poster.png shows it.
"""
import argparse, json, os, struct, subprocess, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import listings
import frames

ROOT = listings.ROOT
RAW = os.path.join(ROOT, ".build/preview-raw")
WORK = os.path.join(ROOT, ".build/preview-work")
OUT = os.path.join(ROOT, "docs/appstore/previews")
RENDER = os.path.join(ROOT, "tools/appstore-shots/render.mjs")
ICON = os.path.join(ROOT, "docs/appstore/icon-candidates/v2/export/2-day-ring/AppStore-1024.png")
ASC = {"fr": "fr-FR", "de": "de-DE"}          # store locale -> App Store Connect folder (export_metadata.py)
W, H, CSS_W, CSS_H = 886, 1920, 443, 960       # 886 × 1920 = 443 × 960 css at 2×
FPS, FADE = 30, 0.35

# (beat, from mark, offset, to mark, offset, caption screen)
LEAD = 0.25      # preview.sh acks a clip 0.25 s after recordVideo starts; the clip runs to t1 - t0 + LEAD
# (clip, trim at start, trim at end, caption screen)
SEGMENTS = [
    ("1-onboarding", 0.35, 0.0, "today"),   # the welcome screen's animation
    ("2-today", 0.3, 0.0, "today"),         # Skip → Today, a scroll down and back
    ("3-editor", 0.9, 0.0, "editor"),       # +, type, the icon picks itself, time wheel
    ("4-calendar", 0.3, 0.0, "calendar"),   # two days tapped
    ("5-tasks", 0.3, 0.5, "tasks"),         # one to tomorrow, one checked off
    ("6-light", 0.3, 0.0, "light"),
]
END_CARD = 1.5


def png1(path, rgb):
    """A 1 × 1 opaque PNG (placeholder screen under the video)."""
    raw = b"\x00" + bytes(rgb)
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def end_card_html(locale, name):
    font = frames.FONTS.get(locale, "Pretendard, -apple-system, sans-serif")
    beads = "".join(f'<i style="background:{c}"></i>' for c in frames.BEADS)
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
@font-face{{font-family:Pretendard;src:url('file://{frames.FONT}');font-weight:100 900}}
html,body{{margin:0;width:{CSS_W}px;height:{CSS_H}px;overflow:hidden}}
body{{background:radial-gradient(120% 50% at 50% 38%, rgba(245,211,108,.22) 0%, rgba(245,211,108,0) 70%),
  linear-gradient(#17171A,#0C0C0E);font-family:{font};-webkit-font-smoothing:antialiased;
  display:flex;flex-direction:column;align-items:center;justify-content:center}}
img{{width:132px;height:132px;border-radius:30px;box-shadow:0 18px 48px rgba(0,0,0,.55),0 0 0 1px rgba(255,255,255,.10)}}
h1{{margin:30px 0 0;color:#F5F5F7;font-size:44px;font-weight:760;letter-spacing:-.01em}}
.beads{{display:flex;gap:7px;margin-top:18px}} .beads i{{width:10px;height:10px;border-radius:50%}}
</style></head><body><img src="file://{ICON}"><h1>{name}</h1><div class="beads">{beads}</div></body></html>"""


def mask_html(w, h, r):
    return f"""<!doctype html><html><body style="margin:0;background:#000;width:{w}px;height:{h}px">
<div style="width:{w}px;height:{h}px;border-radius:{r}px;background:#fff"></div></body></html>"""


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        sys.exit(f"failed: {' '.join(cmd[:6])} …\n{r.stderr[-3000:]}")
    return r.stdout


def render(jobs):
    jf = os.path.join(WORK, "jobs.json")
    json.dump(jobs, open(jf, "w"))
    run(["node", RENDER, jf])


def build(loc, stills):
    raw = os.path.join(RAW, loc)
    work = os.path.join(WORK, loc)
    os.makedirs(work, exist_ok=True)
    d = listings.load(loc)
    caps = {c["screen"]: c for c in d["captions"]}
    dark_px, light_px = os.path.join(work, "dark.png"), os.path.join(work, "light.png")
    png1(dark_px, (12, 12, 14)); png1(light_px, (246, 244, 239))

    # Backgrounds (caption + empty screen card) and the card's rectangle, per caption screen.
    jobs, screens = [], sorted({s[3] for s in SEGMENTS})
    for scr in screens:
        src = os.path.join(work, f"bg-{scr}.html")
        html = frames.frame_html(loc, caps[scr], light_px if scr == "light" else dark_px, CSS_W, CSS_H, hero=True)
        open(src, "w", encoding="utf-8").write(html)
        jobs.append({"src": src, "out": os.path.join(work, f"bg-{scr}.png"), "width": CSS_W, "height": CSS_H, "scale": 2})
        jobs.append({"src": src, "out": os.path.join(work, f"rect-{scr}.json"), "width": CSS_W, "height": CSS_H,
                     "scale": 2, "eval": "(()=>{const r=document.querySelector('.dev img').getBoundingClientRect();"
                                         "return [r.x,r.y,r.width,r.height]})()"})
    end_src = os.path.join(work, "end.html")
    open(end_src, "w", encoding="utf-8").write(end_card_html(loc, "Cal"))   # the brand, not the localized store name
    jobs.append({"src": end_src, "out": os.path.join(work, "end.png"), "width": CSS_W, "height": CSS_H, "scale": 2})
    render(jobs)

    rects = {}
    for scr in screens:
        x, y, w, h = json.load(open(os.path.join(work, f"rect-{scr}.json")))
        rx, ry, rw, rh = (round(v * 2) for v in (x, y, w, h))
        rw -= rw % 2; rh -= rh % 2
        rects[scr] = (rx, ry, rw, rh)
    masks = []
    for (rx, ry, rw, rh) in set(rects.values()):
        src = os.path.join(work, f"mask-{rw}x{rh}.html")
        open(src, "w").write(mask_html(rw / 2, rh / 2, rw / 2 * 0.142))
        masks.append({"src": src, "out": os.path.join(work, f"mask-{rw}x{rh}.png"), "width": rw / 2, "height": rh / 2, "scale": 2})
    render(masks)

    # One clip per beat: background + the recording in the card.
    clips, durs = [], []
    for i, (beat, trim0, trim1, scr) in enumerate(SEGMENTS):
        # simctl records variable frame rate (a frame only when the screen changes): constant 30 fps, the last
        # frame held to the clip's real length.
        t = lambda k: float(open(os.path.join(raw, f"{beat}.{k}")).read())
        length = t("t1") - t("t0") + LEAD
        cfr = os.path.join(work, f"cfr-{beat}.mp4")
        run(["ffmpeg", "-y", "-loglevel", "error", "-i", os.path.join(raw, f"{beat}.mov"),
             "-vf", f"fps={FPS},tpad=stop_mode=clone:stop_duration=5", "-t", f"{length:.3f}",
             "-c:v", "libx264", "-preset", "veryfast", "-crf", "10", "-an", cfr])
        a, b = trim0, length - trim1
        rx, ry, rw, rh = rects[scr]
        clip = os.path.join(work, f"seg-{beat}.mp4")
        run(["ffmpeg", "-y", "-loglevel", "error",
             "-loop", "1", "-framerate", str(FPS), "-i", os.path.join(work, f"bg-{scr}.png"),
             "-ss", f"{a:.3f}", "-t", f"{b - a:.3f}", "-i", cfr,
             "-loop", "1", "-framerate", str(FPS), "-i", os.path.join(work, f"mask-{rw}x{rh}.png"),
             "-filter_complex",
             f"[1:v]fps={FPS},scale={rw}:{rh}:flags=lanczos,format=rgba[v];[2:v]format=gray,scale={rw}:{rh}[m];"
             f"[v][m]alphamerge[vm];[0:v]format=rgba[bg];[bg][vm]overlay={rx}:{ry}:shortest=1,format=yuv420p[o]",
             "-map", "[o]", "-t", f"{b - a:.3f}", "-c:v", "libx264", "-preset", "medium", "-crf", "14", clip])
        clips.append(clip); durs.append(b - a)
    end = os.path.join(work, "seg-end.mp4")
    run(["ffmpeg", "-y", "-loglevel", "error", "-loop", "1", "-framerate", str(FPS), "-i", os.path.join(work, "end.png"),
         "-t", f"{END_CARD + FADE:.2f}", "-vf", "format=yuv420p", "-c:v", "libx264", "-crf", "14", end])
    clips.append(end); durs.append(END_CARD + FADE)

    # Join with cross-fades; silent stereo AAC; App Store encoding.
    inputs = sum((["-i", c] for c in clips), [])
    chain, last, t = [], "0:v", durs[0]
    for k in range(1, len(clips)):
        out = f"x{k}"
        chain.append(f"[{last}][{k}:v]xfade=transition=fade:duration={FADE}:offset={t - FADE:.3f}[{out}]")
        last, t = out, t + durs[k] - FADE
    total = t
    dest = os.path.join(OUT, ASC.get(loc, loc))
    os.makedirs(dest, exist_ok=True)
    mp4 = os.path.join(dest, "IPHONE_67_preview.mp4")
    run(["ffmpeg", "-y", "-loglevel", "error", *inputs,
         "-f", "lavfi", "-t", f"{total:.3f}", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
         "-filter_complex", ";".join(chain) + f";[{last}]fps={FPS},format=yuv420p[v]",
         "-map", "[v]", "-map", f"{len(clips)}:a", "-t", f"{total:.3f}",
         "-c:v", "libx264", "-profile:v", "high", "-level", "4.0", "-preset", "slow", "-b:v", "10M",
         "-maxrate", "12M", "-bufsize", "20M", "-pix_fmt", "yuv420p", "-r", str(FPS),
         "-c:a", "aac", "-b:a", "256k", "-ac", "2", "-movflags", "+faststart", mp4])
    # Poster: Today, a second after its beat starts.
    poster_t = 3.6   # Today, settled, before its scroll (upload.sh --previews: 00:00:03:60)
    run(["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{poster_t:.2f}", "-i", mp4, "-frames:v", "1", os.path.join(work, "poster.png")])
    if stills:
        sd = os.path.join(WORK, "stills", loc); os.makedirs(sd, exist_ok=True)
        t = 0
        for k, dur in enumerate(durs):
            run(["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{t + dur * 0.6:.2f}", "-i", mp4, "-frames:v", "1",
                 os.path.join(sd, f"{k}.png")])
            t += dur - FADE
    return mp4, total, [round(x, 2) for x in durs] + [f"poster {poster_t:.2f}"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--locales", default="en-US ko")
    ap.add_argument("--stills", action="store_true")
    a = ap.parse_args()
    locs = listings.locales() if a.locales == "all" else a.locales.split()
    os.makedirs(WORK, exist_ok=True)
    bad = 0
    for loc in locs:
        mp4, total, durs = build(loc, a.stills)
        ok = 15 <= total <= 30
        bad += not ok
        print(f"{loc}: {total:.1f} s {'ok' if ok else 'OUT OF 15–30 s'} {durs} -> {os.path.relpath(mp4, ROOT)}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
