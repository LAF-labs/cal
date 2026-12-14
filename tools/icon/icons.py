#!/usr/bin/env python3
"""Cal app-icon candidates, round 2: six options as SVG -> 1024 PNG (any, dark, tinted) + home-screen mockups.

    python3 -I tools/icon/icons.py            # from the repo root; needs node + Chrome (tools/appstore-shots/render.mjs)

Writes docs/appstore/icon-candidates/v2/:
  <n>-<slug>-any.png / -dark.png / -tinted.png   1024 x 1024, opaque (iOS applies the mask and the glass edge)
  home-<n>-<slug>.png                            light | dark | tinted home-screen crops at @3x, icon at 62 pt
  home-all-<mode>.png                            all six side by side on one wallpaper, next to stand-in icons
  icons.json                                     names + one-line rationale (read by the canvas builder)
Stand-in neighbours are plain colour tiles (white+red, red, green, blue …) that stand for the crowded calendar
colours; they are not other apps' icons.
Design DNA: warm charcoal ground, sun-yellow accent, small "beads" in the category hues, no letters or numbers.
"""
import json, os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "docs/appstore/icon-candidates/v2")
SRC = os.path.join(ROOT, ".build/icon-src")
RENDER = os.path.join(ROOT, "tools/appstore-shots/render.mjs")
FONT = os.path.join(ROOT, "Packages/CalKit/Sources/CalDesign/Resources/Fonts/PretendardVariable.ttf")

# Colours (app tokens: dark sun F5D36C, light sun F2C744; category beads)
SUN, SUN_L = "#F5D36C", "#F2C744"
INK = "#19191B"
CREAM = "#FBF8F0"
BEADS_D = ["#80ABF7", "#F3937F", "#B79DF3", "#7FD19E"]   # blue, coral, lilac, green (dark UI)
BEADS_L = ["#3B73DB", "#CF4E37", "#8660DA", "#1D8551"]


def ground(kind):
    """Background gradient (top -> bottom)."""
    return {
        "charcoal": ("#2A2A2F", "#121214"),
        "charcoal-deep": ("#1E1E22", "#0B0B0D"),
        "sun": ("#F8DD84", "#F1C64B"),
        "cream": ("#FDFBF5", "#EFEBE1"),
        "black": ("#000000", "#000000"),
    }[kind]


def svg(body, g, extra_defs=""):
    top, bottom = ground(g)
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>
<linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>
<radialGradient id="glow"><stop offset="0" stop-color="{SUN}" stop-opacity="0.20"/><stop offset="1" stop-color="{SUN}" stop-opacity="0"/></radialGradient>
<radialGradient id="glowW"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.10"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></radialGradient>
{extra_defs}
</defs>
<rect width="1024" height="1024" fill="url(#g)"/>
{body}
</svg>"""


def circle(x, y, r, fill):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}"/>'


# ---------------------------------------------------------------------------------------------- options
# Each returns {appearance: svg}. Tinted = greyscale on black: white takes the full tint, greys less.

def opt_sun_beads():
    def face(a):
        beads = BEADS_D if a != "tinted" else ["#9A9A9A"] * 4
        sun = SUN if a != "tinted" else "#FFFFFF"
        body = (('' if a == "tinted" else '<circle cx="512" cy="430" r="400" fill="url(#glow)"/>')
                + circle(512, 430, 214, sun)
                + "".join(circle(x, 802, 52, c) for x, c in zip([302, 442, 582, 722], beads)))
        return svg(body, {"any": "charcoal", "dark": "charcoal-deep", "tinted": "black"}[a])
    return {a: face(a) for a in ("any", "dark", "tinted")}


def opt_day_ring():
    # A thick ring open at the top right (the day going round), one bead resting at the arc's leading end.
    import math
    cx, cy, R, w = 500, 530, 262, 112
    gap_start, gap_end = -100, -22           # degrees, 0 = 3 o'clock, negative = up (screen coords)
    def pt(deg):
        t = math.radians(deg)
        return cx + R * math.cos(t), cy + R * math.sin(t)
    x1, y1 = pt(gap_end)                    # arc runs clockwise from gap_end round to gap_start
    x2, y2 = pt(gap_start)
    bx, by = pt((gap_start + gap_end) / 2)
    def face(a):
        if a == "any":
            g, ink, bead = "sun", INK, INK
        elif a == "dark":
            g, ink, bead = "charcoal-deep", SUN, SUN
        else:
            g, ink, bead = "black", "#FFFFFF", "#FFFFFF"
        body = (f'<path d="M {x1:.1f} {y1:.1f} A {R} {R} 0 1 1 {x2:.1f} {y2:.1f}" fill="none" stroke="{ink}" '
                f'stroke-width="{w}" stroke-linecap="round"/>' + circle(round(bx, 1), round(by, 1), 64, bead))
        return svg(body, g)
    return {a: face(a) for a in ("any", "dark", "tinted")}


def opt_sun_page():
    # A calendar page (two binder tabs) in sun-yellow; today marked with a ring, as in the app.
    def face(a):
        if a == "tinted":
            page, ink, tab, beads, g = "#FFFFFF", "#000000", "#BDBDBD", ["#000000"] * 3, "black"
        else:
            page, ink, tab, beads = SUN, INK, CREAM, [INK] * 3
            g = "charcoal" if a == "any" else "charcoal-deep"
        dots = []
        for row, y in enumerate((520, 680)):
            for col, x in enumerate((352, 512, 672)):
                if (row, col) == (0, 1):
                    dots.append(f'<circle cx="{x}" cy="{y}" r="58" fill="none" stroke="{ink}" stroke-width="30"/>')
                else:
                    dots.append(circle(x, y, 40, beads[0]))
        body = (f'<rect x="212" y="268" width="600" height="560" rx="118" fill="{page}"/>'
                f'<rect x="352" y="196" width="64" height="150" rx="32" fill="{tab}"/>'
                f'<rect x="608" y="196" width="64" height="150" rx="32" fill="{tab}"/>' + "".join(dots))
        return svg(body, g)
    return {a: face(a) for a in ("any", "dark", "tinted")}


def opt_sun_path():
    # Seven beads on an arc — a week; the middle one is today's sun.
    import math
    cx, cy, R = 512, 905, 420
    angles = [198, 220, 243, 270, 297, 320, 342]
    sizes = [34, 42, 50, 124, 50, 42, 34]
    def face(a):
        cols = (["#5A5A60", BEADS_D[0], BEADS_D[1], SUN, BEADS_D[2], BEADS_D[3], "#5A5A60"] if a != "tinted"
                else ["#5A5A5A", "#9A9A9A", "#9A9A9A", "#FFFFFF", "#9A9A9A", "#9A9A9A", "#5A5A5A"])
        out = []
        for ang, r, c in zip(angles, sizes, cols):
            t = math.radians(ang)
            x, y = cx + R * math.cos(t), cy + R * math.sin(t)
            if r > 100 and a != "tinted":
                out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="330" fill="url(#glow)"/>')
            out.append(circle(round(x, 1), round(y, 1), r, c))
        line = '#3A3A40' if a != "tinted" else '#3A3A3A'
        body = "".join(out)
        return svg(body, {"any": "charcoal", "dark": "charcoal-deep", "tinted": "black"}[a])
    return {a: face(a) for a in ("any", "dark", "tinted")}


def opt_sunrise():
    # Half a sun rising over a horizon of beads: a calm start to the day. Light cream face.
    def face(a):
        if a == "any":
            g, sun, line, beads = "cream", SUN_L, INK, BEADS_L
        elif a == "dark":
            g, sun, line, beads = "charcoal-deep", SUN, "#F4F1EA", BEADS_D
        else:
            g, sun, line, beads = "black", "#FFFFFF", "#C8C8C8", ["#8A8A8A"] * 4
        body = (f'<clipPath id="above"><rect x="0" y="0" width="1024" height="598"/></clipPath>'
                f'<circle cx="512" cy="598" r="250" fill="{sun}" clip-path="url(#above)"/>'
                f'<rect x="176" y="626" width="672" height="40" rx="20" fill="{line}"/>'
                + "".join(circle(x, 772, 40, c) for x, c in zip([347, 457, 567, 677], beads)))
        return svg(body, g)
    return {a: face(a) for a in ("any", "dark", "tinted")}


def opt_sun_check():
    # Today's sun with a tick: the day and the to-do list in one mark.
    def face(a):
        if a == "tinted":
            g, sun, tick = "black", "#FFFFFF", "#000000"
        else:
            g, sun, tick = ("charcoal" if a == "any" else "charcoal-deep"), SUN, INK
        glow = '' if a == "tinted" else '<circle cx="512" cy="512" r="470" fill="url(#glow)"/>'
        body = (glow + circle(512, 512, 290, sun)
                + f'<path d="M 382 522 L 474 612 L 650 420" fill="none" stroke="{tick}" stroke-width="70" '
                  'stroke-linecap="round" stroke-linejoin="round"/>')
        return svg(body, g)
    return {a: face(a) for a in ("any", "dark", "tinted")}


OPTIONS = [
    ("sun-beads", "해와 구슬", "Sun & beads", opt_sun_beads,
     "앱 첫 화면의 해(오늘)와 색 구슬(일정)을 그대로 옮긴 안 — 가장 'Cal'다운 인상, 어두운 바탕이라 흰·빨강 캘린더 사이에서 또렷함."),
    ("day-ring", "하루 고리", "Day ring", opt_day_ring,
     "한 바퀴 도는 하루와 끝에 놓인 구슬 — 글자 없이도 읽히고, 노란 바탕은 캘린더 아이콘 중 거의 없는 색이라 홈 화면에서 가장 눈에 띔."),
    ("sun-page", "해 달력", "Sun page", opt_sun_page,
     "고리 달린 달력 종이에 '오늘' 동그라미 — 어디서나 '캘린더'로 바로 읽히지만, 달력 종이 모양은 경쟁 앱·애플 캘린더와 겹쳐 차별성이 가장 약하고 심사(5.2.5) 위험이 있음."),
    ("sun-path", "해의 길", "Sun path", opt_sun_path,
     "호를 그리는 일곱 구슬(한 주) 가운데 해(오늘) — 한 주의 흐름을 보여 주는 서정적인 안, 작은 크기에서는 구슬이 다소 작아짐."),
    ("sunrise", "해돋이", "Sunrise", opt_sunrise,
     "지평선 위로 떠오르는 해 — '차분하게 시작하는 하루'라는 메시지, 밝은 크림 바탕이라 라이트 홈 화면에서 부드럽게 어울림."),
    ("sun-check", "해 체크", "Sun check", opt_sun_check,
     "해 안에 체크 표시 — 일정과 할 일을 한 기호로, 아주 작은 크기에서도 선명함. 다만 체크 표시는 할 일 앱에 흔한 모양."),
]

# ---------------------------------------------------------------------------------------------- mockups

STANDINS = {
    # mode -> list of (label, background css, glyph svg) — plain colour tiles standing for the crowded calendar colours.
    "light": [
        ("Calendar", "linear-gradient(#FFFFFF,#F2F2F2)", '<rect x="18" y="14" width="28" height="9" rx="2" fill="#E5483B"/><rect x="18" y="28" width="28" height="22" rx="3" fill="#2B2B2B"/>'),
        ("Planner", "linear-gradient(#F0564A,#D93A30)", '<rect x="16" y="16" width="32" height="32" rx="6" fill="#FFFFFF"/><rect x="16" y="16" width="32" height="10" rx="4" fill="#B92B23"/>'),
        ("Shared", "linear-gradient(#3FCB72,#22A957)", '<circle cx="32" cy="27" r="12" fill="#FFFFFF"/><rect x="29" y="34" width="6" height="16" rx="3" fill="#FFFFFF"/>'),
        ("Schedule", "linear-gradient(#FFFFFF,#F1F3F8)", '<rect x="16" y="16" width="32" height="32" rx="6" fill="none" stroke="#3D7CF0" stroke-width="5"/><rect x="24" y="26" width="16" height="12" rx="2" fill="#3D7CF0"/>'),
        ("To-do", "linear-gradient(#E9473B,#CC3329)", '<path d="M20 33 l8 8 l16 -18" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>'),
        ("Tasks", "linear-gradient(#4E8DF5,#2F6CE0)", '<circle cx="32" cy="32" r="15" fill="none" stroke="#FFFFFF" stroke-width="5"/><path d="M25 32 l5 5 l9 -10" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>'),
        ("Notes", "linear-gradient(#FFFFFF,#F4F1E8)", '<rect x="18" y="16" width="28" height="32" rx="4" fill="none" stroke="#E0B12A" stroke-width="4"/><rect x="24" y="26" width="16" height="3" rx="1.5" fill="#B9B4A8"/><rect x="24" y="34" width="12" height="3" rx="1.5" fill="#B9B4A8"/>'),
    ],
}
# Coloured glyphs on dark tiles, the way iOS dark icons usually look.
STANDINS["dark"] = [
    ("Calendar", "linear-gradient(#2A2A2C,#161618)", '<rect x="18" y="14" width="28" height="9" rx="2" fill="#FF5A4E"/><rect x="18" y="28" width="28" height="22" rx="3" fill="#EDEDED"/>'),
    ("Planner", "linear-gradient(#2A2A2C,#161618)", '<rect x="16" y="16" width="32" height="32" rx="6" fill="#F0564A"/><rect x="16" y="16" width="32" height="10" rx="4" fill="#FFB3AC"/>'),
    ("Shared", "linear-gradient(#2A2A2C,#161618)", '<circle cx="32" cy="27" r="12" fill="#3FCB72"/><rect x="29" y="34" width="6" height="16" rx="3" fill="#3FCB72"/>'),
    ("Schedule", "linear-gradient(#2A2A2C,#161618)", '<rect x="16" y="16" width="32" height="32" rx="6" fill="none" stroke="#5B92F5" stroke-width="5"/><rect x="24" y="26" width="16" height="12" rx="2" fill="#5B92F5"/>'),
    ("To-do", "linear-gradient(#2A2A2C,#161618)", '<path d="M20 33 l8 8 l16 -18" fill="none" stroke="#F0564A" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>'),
    ("Tasks", "linear-gradient(#2A2A2C,#161618)", '<circle cx="32" cy="32" r="15" fill="none" stroke="#5B92F5" stroke-width="5"/><path d="M25 32 l5 5 l9 -10" fill="none" stroke="#5B92F5" stroke-width="4" stroke-linecap="round"/>'),
    ("Notes", "linear-gradient(#2A2A2C,#161618)", '<rect x="18" y="16" width="28" height="32" rx="4" fill="none" stroke="#F2C94C" stroke-width="4"/><rect x="24" y="26" width="16" height="3" rx="1.5" fill="#8E8E93"/><rect x="24" y="34" width="12" height="3" rx="1.5" fill="#8E8E93"/>'),
]
STANDINS["tinted"] = STANDINS["dark"]

WALL = {
    "light": "linear-gradient(160deg,#EFE6D6 0%,#D9DEE8 55%,#C7D2E2 100%)",
    "dark": "linear-gradient(160deg,#25252E 0%,#121218 60%,#0A0A0D 100%)",
    "tinted": "linear-gradient(160deg,#2B2418 0%,#14110C 60%,#0A0907 100%)",
}
TINT = "#F2BC6B"     # amber, as the user would pick in Customize › Tinted
LABEL = {"light": "#1D1D1F", "dark": "#F5F5F7", "tinted": "#F5F5F7"}
MODE_KO = {"light": "라이트", "dark": "다크", "tinted": "틴트"}
ICON_PT = 62


def tile(img_or_svg, mode, label, is_svg=False, bg="none"):
    """One home-screen icon (62 pt squircle + glass edge + label)."""
    if is_svg:
        inner = f'<svg viewBox="0 0 64 64" width="{ICON_PT}" height="{ICON_PT}" style="display:block">{img_or_svg}</svg>'
    else:
        inner = f'<img src="{img_or_svg}" width="{ICON_PT}" height="{ICON_PT}" style="display:block">'
    tint = ""
    if mode == "tinted":
        # iOS tinted mode ≈ luminance × tint colour.
        tint = f'<div style="position:absolute;inset:0;background:{TINT};mix-blend-mode:multiply"></div>'
        inner = f'<div style="filter:grayscale(1) contrast(1.05)">{inner}</div>'
    return f"""<div class="app"><div class="icon" style="background:{bg}">{inner}{tint}<div class="edge"></div></div><div class="lbl" style="color:{LABEL[mode]}">{label}</div></div>"""


def sti(row, mode):
    label, bg, glyph = row
    return tile(glyph, mode, label, True, bg)


def page(body, w, h, extra_css=""):
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
@font-face{{font-family:Pretendard;src:url('file://{FONT}');font-weight:100 900}}
html,body{{margin:0;width:{w}px;height:{h}px;overflow:hidden;font-family:Pretendard,-apple-system,sans-serif}}
.app{{width:76px;display:flex;flex-direction:column;align-items:center;gap:6px}}
.icon{{position:relative;width:{ICON_PT}px;height:{ICON_PT}px;border-radius:15px;overflow:hidden;
  box-shadow:0 1.5px 5px rgba(0,0,0,.22);isolation:isolate}}
.edge{{position:absolute;inset:0;border-radius:15px;pointer-events:none;
  box-shadow:inset 0 1px 0 rgba(255,255,255,.55),inset 0 -1px 0 rgba(255,255,255,.12),inset 0 0 0 .5px rgba(255,255,255,.18)}}
.lbl{{font-size:12px;line-height:14px;font-weight:500;letter-spacing:-.1px;white-space:nowrap}}
.wall{{position:relative;box-sizing:border-box;display:grid;grid-template-columns:repeat(4,76px);justify-content:space-between;
  row-gap:22px;padding:30px 22px}}
.tag{{position:absolute;left:22px;bottom:12px;font-size:12px;font-weight:600;opacity:.7}}
{extra_css}
</style></head><body>{body}</body></html>"""


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SRC, exist_ok=True)
    jobs, meta = [], []
    for n, (slug, ko, en, fn, why) in enumerate(OPTIONS, 1):
        faces = fn()
        for a, s in faces.items():
            p = os.path.join(SRC, f"{n}-{slug}-{a}.svg")
            open(p, "w").write(s)
            jobs.append({"src": p, "out": os.path.join(OUT, f"{n}-{slug}-{a}.png"), "width": 1024, "height": 1024})
        meta.append({"n": n, "slug": slug, "ko": ko, "en": en, "why": why})

    def face_path(n, slug, mode):
        return os.path.join(SRC, f"{n}-{slug}-{ {'light': 'any', 'dark': 'dark', 'tinted': 'tinted'}[mode] }.svg")

    # Per option: three panels (light, dark, tinted), each a 4 x 2 home-screen crop; ours second in row one.
    PW, PH = 380, 256
    for n, (slug, ko, en, fn, why) in enumerate(OPTIONS, 1):
        panels = []
        for mode in ("light", "dark", "tinted"):
            st = STANDINS[mode]
            apps = [sti(st[0], mode), tile(face_path(n, slug, mode), mode, "Cal"),
                    sti(st[1], mode), sti(st[2], mode)]
            apps2 = [sti(st[i], mode) for i in (3, 4, 5, 6)]
            # stand-in tile backgrounds
            html_apps = "".join(apps + apps2)
            panels.append(f'<div class="wall" style="width:{PW}px;height:{PH}px;background:{WALL[mode]}">{html_apps}'
                          f'<div class="tag" style="color:{LABEL[mode]}">{MODE_KO[mode]}</div></div>')
        body = f'<div style="display:flex;gap:0">{"".join(panels)}</div>'
        src = os.path.join(SRC, f"home-{n}-{slug}.html")
        open(src, "w").write(page(body, PW * 3, PH))
        jobs.append({"src": src, "out": os.path.join(OUT, f"home-{n}-{slug}.png"), "width": PW * 3, "height": PH, "scale": 3})

    # All six on each wallpaper, with stand-ins around them (one row of ours, one of stand-ins).
    for mode in ("light", "dark", "tinted"):
        st = STANDINS[mode]
        ours = "".join(tile(face_path(n, slug, mode), mode, f"{n}") for n, (slug, *_r) in enumerate(OPTIONS, 1))
        theirs = "".join(sti(st[i], mode) for i in range(6))
        W = 6 * 76 + 5 * 26 + 44
        body = (f'<div class="wall" style="width:{W}px;height:270px;grid-template-columns:repeat(6,76px);background:{WALL[mode]}">'
                f'{ours}{theirs}<div class="tag" style="color:{LABEL[mode]}">{MODE_KO[mode]}</div></div>')
        src = os.path.join(SRC, f"home-all-{mode}.html")
        open(src, "w").write(page(body, W, 270))
        jobs.append({"src": src, "out": os.path.join(OUT, f"home-all-{mode}.png"), "width": W, "height": 270, "scale": 3})

    jf = os.path.join(SRC, "jobs.json")
    json.dump(jobs, open(jf, "w"))
    json.dump(meta, open(os.path.join(OUT, "icons.json"), "w"), ensure_ascii=False, indent=1)
    subprocess.run(["node", RENDER, jf], check=True)


if __name__ == "__main__":
    main()
