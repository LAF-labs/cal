#!/usr/bin/env python3
"""Marketing frames for the App Store: caption + a real capture in a device frame, one PNG per screen.

    python3 -I tools/appstore-shots/frames.py [--locales "en-US ko"] [--sizes "6.9 6.5"] [--out DIR]

Captions come from docs/appstore/listings/<locale>.md (`## Screenshot captions`, 6 rows: # | Screen | Headline |
Line 2). Raw captures come from docs/appstore/screenshots/<app-locale>/<size>in/ (tools/appstore-shots/capture.sh).
Each store locale uses its own captures (the app in that language and region, tools/appstore-shots/locales.py).
Until a locale is captured it falls back to the same language's other region, then en-US, and says so.
Output: docs/appstore/screenshots/framed/<locale>/<size>in/NN-<screen>.png at the exact App Store pixel size,
opaque (no alpha). Rendering: tools/appstore-shots/render.mjs (headless Chrome, no packages).
"""
import argparse, html, json, os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import listings
import locales

ROOT = listings.ROOT
SHOTS = os.path.join(ROOT, "docs/appstore/screenshots")
SRC = os.path.join(ROOT, ".build/frames-src")
RENDER = os.path.join(ROOT, "tools/appstore-shots/render.mjs")
FONT = os.path.join(ROOT, "Packages/CalKit/Sources/CalDesign/Resources/Fonts/PretendardVariable.ttf")

# CSS size and device scale of each App Store size (pixels = css × 3).
SIZES = {"6.9": (440, 956), "6.3": (402, 874), "6.5": (428, 926)}
SCREEN_FILE = {"today": "01-today", "calendar": "02-calendar", "tasks": "03-tasks",
               "editor": "04-editor-time", "icons": "05-icons", "light": "06-today-light"}
LIGHT_SCREENS = {"light"}
# Font stacks: Pretendard (the app's font) for Latin + Hangul; system CJK faces for Japanese and Chinese.
FONTS = {
    "ja": "'Hiragino Sans', 'Hiragino Kaku Gothic ProN', Pretendard, sans-serif",
    "zh-Hans": "'PingFang SC', Pretendard, sans-serif",
    "zh-Hant": "'PingFang TC', Pretendard, sans-serif",
}
LANG = {"zh-Hans": "zh-CN", "zh-Hant": "zh-TW"}
BEADS = ["#80ABF7", "#F3937F", "#B79DF3", "#7FD19E"]
BEADS_LIGHT = ["#3B73DB", "#CF4E37", "#8660DA", "#1D8551"]


def frame_html(locale, cap, shot, w, h, hero):
    light = cap["screen"] in LIGHT_SCREENS
    fg, sub = ("#1D1D1F", "#5E5E66") if light else ("#F5F5F7", "#A9A9B0")
    bg = ("radial-gradient(120% 55% at 50% 0%, rgba(242,199,68,.30) 0%, rgba(242,199,68,0) 70%), linear-gradient(#FBF9F4,#EFEBE2)"
          if light else
          "radial-gradient(120% 50% at 50% 0%, rgba(245,211,108,.20) 0%, rgba(245,211,108,0) 70%), linear-gradient(#17171A,#0C0C0E)")
    # No drawn iPhone: Apple's marketing rules allow only its own official bezels, so the capture is shown as a
    # rounded screen card with a hairline edge (full-bleed UI).
    edge = "rgba(0,0,0,.10)" if light else "rgba(255,255,255,.14)"
    beads = "".join(f'<i style="background:{c}"></i>' for c in (BEADS_LIGHT if light else BEADS))
    s = w / 440                                  # everything is designed at 440 css px wide
    head_size = (33 if hero else 30) * s
    font = FONTS.get(locale, "Pretendard, -apple-system, sans-serif")
    # Device: fit the full capture under the caption block.
    top = (228 if hero else 214) * s
    bez = 0
    avail_h = h - top - 26 * s
    scr_h = avail_h - 2 * bez
    scr_w = scr_h * w / h          # the capture has the frame's own aspect
    # " / " in a caption is a manual line break; hyphens never break a word ("to-dos").
    nowrap = lambda t: re.sub(r"(\S*-\S*)", r'<span style="white-space:nowrap">\1</span>', t)
    head = "<br>".join(nowrap(html.escape(p)) for p in cap["head"].split(" / "))
    return f"""<!doctype html><html lang="{LANG.get(locale, locale)}"><head><meta charset="utf-8"><style>
@font-face{{font-family:Pretendard;src:url('file://{FONT}');font-weight:100 900}}
html,body{{margin:0;width:{w}px;height:{h}px;overflow:hidden}}
body{{background:{bg};font-family:{font};-webkit-font-smoothing:antialiased}}
.cap{{position:absolute;left:{28*s}px;right:{28*s}px;top:{(62 if hero else 56)*s}px;text-align:center}}
.beads{{display:flex;justify-content:center;gap:{6*s}px;margin-bottom:{16*s}px}}
.beads i{{display:block;width:{9*s}px;height:{9*s}px;border-radius:50%}}
h1{{margin:0;color:{fg};font-size:{head_size}px;line-height:1.16;font-weight:760;letter-spacing:-.01em;word-break:keep-all;
  overflow-wrap:anywhere;text-wrap:balance}}
p{{margin:{10*s}px 0 0;color:{sub};font-size:{15.5*s}px;line-height:1.35;font-weight:500;word-break:keep-all;text-wrap:balance}}
.dev{{position:absolute;left:50%;top:{top}px;transform:translateX(-50%);border-radius:{scr_w*0.142}px;
  box-shadow:0 {16*s}px {44*s}px rgba(0,0,0,{.16 if light else .5}),0 0 0 {1*s}px {edge}}}
.dev img{{display:block;width:{scr_w}px;height:{scr_h}px;border-radius:{scr_w*0.142}px}}
</style></head><body>
<div class="cap"><div class="beads">{beads}</div><h1 id="h">{head}</h1><p id="p">{html.escape(cap["sub"])}</p></div>
<div class="dev"><img src="file://{shot}"></div>
<script>
// Shrink the headline until it fits in two lines and line 2 in two lines; the renderer waits for renderReady.
window.renderReady = false;
document.fonts.ready.then(() => {{
  const fit = (el, lines, min) => {{
    let size = parseFloat(getComputedStyle(el).fontSize);
    const lh = () => parseFloat(getComputedStyle(el).lineHeight);
    while (el.getBoundingClientRect().height > lh() * lines + 1 && size > min) {{ size -= 0.5; el.style.fontSize = size + 'px'; }}
  }};
  fit(document.getElementById('h'), 2, {20*s});
  fit(document.getElementById('p'), 2, {12*s});
  // Device right under the caption, as large as the rest of the frame allows (whole capture visible).
  const top = document.querySelector('.cap').getBoundingClientRect().bottom + {30*s};
  const scrH = {h} - top - {24*s};
  const scrW = scrH * {w} / {h};
  const dev = document.querySelector('.dev'), img = dev.querySelector('img');
  dev.style.top = top + 'px';
  img.style.width = scrW + 'px'; img.style.height = scrH + 'px';
  img.style.borderRadius = dev.style.borderRadius = (scrW * 0.142) + 'px';
  window.renderReady = true;
}});
</script>
</body></html>"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--locales", default="en-US ko")
    ap.add_argument("--sizes", default="6.9")
    ap.add_argument("--out", default=os.path.join(SHOTS, "framed"))
    ap.add_argument("--strict", action="store_true", help="fail if a locale has no captures of its own (release)")
    a = ap.parse_args()
    locs = listings.locales() if a.locales == "all" else a.locales.split()
    os.makedirs(SRC, exist_ok=True)
    jobs, missing, fallbacks = [], [], []
    for loc in locs:
        d = listings.load(loc)
        for size in a.sizes.split():
            w, h = SIZES[size]
            shots, used = locales.capture_dir(SHOTS, loc, size)
            if used != loc:
                fallbacks.append(f"{loc} {size}\" -> {used} captures")
            for cap in d["captions"]:
                shot = os.path.join(shots, SCREEN_FILE[cap["screen"]] + ".png")
                if not os.path.exists(shot):
                    missing.append(shot)
                    continue
                name = f"{cap['n']:02d}-{cap['screen']}"
                src = os.path.join(SRC, f"{loc}-{size}-{name}.html")
                open(src, "w", encoding="utf-8").write(frame_html(loc, cap, shot, w, h, hero=cap["n"] <= 2))
                jobs.append({"src": src, "out": os.path.join(a.out, loc, f"{size}in", name + ".png"),
                             "width": w, "height": h, "scale": 3})
    if fallbacks:
        print("not captured in their own language yet (capture.sh --locales …):\n  " + "\n  ".join(fallbacks))
        if a.strict:
            sys.exit(1)
    if missing:
        print("missing captures (run tools/appstore-shots/capture.sh):\n  " + "\n  ".join(sorted(set(missing))))
    if not jobs:
        sys.exit(1)
    jf = os.path.join(SRC, "jobs.json")
    json.dump(jobs, open(jf, "w"))
    subprocess.run(["node", RENDER, jf], check=True)
    # App Store wants no alpha channel; Chrome's PNGs are opaque RGB, but check.
    bad = []
    for j in jobs:
        info = subprocess.run(["sips", "-g", "hasAlpha", "-g", "pixelWidth", "-g", "pixelHeight", j["out"]],
                              capture_output=True, text=True).stdout
        want_w, want_h = j["width"] * 3, j["height"] * 3
        if f"pixelWidth: {want_w}" not in info or f"pixelHeight: {want_h}" not in info or "hasAlpha: yes" in info:
            bad.append(j["out"])
    print(f"{len(jobs) - len(bad)}/{len(jobs)} frames ok" + (f"; check {bad}" if bad else ""))
    sys.exit(1 if bad or missing else 0)


if __name__ == "__main__":
    main()
