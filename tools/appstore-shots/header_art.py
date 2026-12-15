#!/usr/bin/env python3
"""Product-page header & search-results art ("헤더 및 검색 결과", iOS 27+ App Store). No words, so one asset serves
every locale.

    python3 -I tools/appstore-shots/header_art.py

Apple (App Store Connect › Creative assets specifications, checked 2026-12-15): one Universal asset covers both
placements — 16:9, 5244 × 2950 PNG, no alpha, key art inside the safe area 1402 × 962 at (1921, 660); the rest is
atmosphere that may be cropped. Separate assets: header 21:9 3840 × 1646 (safe 1646 × 661 at 1097, 493),
search results 3:2 1920 × 1280 – 3840 × 2560 (safe ≤ 2168 × 1030 at 836, 765).

Writes docs/appstore/header/<option>/universal.png (the one to upload) and review views in .build/header-art/
(safe area drawn; 21:9 and 3:2 cuts centred on it).
Options: a-ring-beads (the day ring from the icon in a field of beads), b-month (a month of beads, today ringed).
"""
import json, math, os, random, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RENDER = os.path.join(ROOT, "tools/appstore-shots/render.mjs")
FONT = os.path.join(ROOT, "Packages/CalKit/Sources/CalDesign/Resources/Fonts/PretendardVariable.ttf")
OUT = os.path.join(ROOT, "docs/appstore/header")
WORK = os.path.join(ROOT, ".build/header-art")
SUN = "#F5D36C"
BEADS = ["#80ABF7", "#F3937F", "#B79DF3", "#7FD19E"]
W, H = 5244, 2950
SAFE = (1921, 660, 1402, 962)
CX, CY = SAFE[0] + SAFE[2] / 2, SAFE[1] + SAFE[3] / 2          # 2622, 1141
# Other templates: (name, w, h, safe x, y, w, h)
TEMPLATES = [("header", 3840, 1646, 1097, 493, 1646, 661), ("search", 3840, 2560, 836, 765, 2168, 1030)]

BG = ("radial-gradient(38% 52% at {cx}px {cy}px, rgba(245,211,108,.20) 0%, rgba(245,211,108,0) 100%),"
      "radial-gradient(90% 90% at 50% 40%, #1F1F23 0%, #121214 60%, #0B0B0D 100%)")


def ring_svg(cx, cy, R, w, color=SUN):
    """The app icon's day ring (tools/icon/icons.py opt_day_ring), at any size."""
    def pt(deg):
        t = math.radians(deg)
        return cx + R * math.cos(t), cy + R * math.sin(t)
    x1, y1 = pt(-22); x2, y2 = pt(-100); bx, by = pt(-61)
    return (f'<path d="M {x1:.1f} {y1:.1f} A {R} {R} 0 1 1 {x2:.1f} {y2:.1f}" fill="none" stroke="{color}" '
            f'stroke-width="{w}" stroke-linecap="round"/><circle cx="{bx:.1f}" cy="{by:.1f}" r="{w * 64 / 112:.1f}" fill="{color}"/>')


def page(body, cx=CX, cy=CY):
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
@font-face{{font-family:Pretendard;src:url('file://{FONT}');font-weight:100 900}}
html,body{{margin:0;width:{W}px;height:{H}px;overflow:hidden}}
body{{background:{BG.format(cx=cx, cy=cy)};font-family:Pretendard}}
svg{{position:absolute;left:0;top:0}}
</style></head><body><svg width="{W}" height="{H}" viewBox="0 0 {W} {H}">{body}</svg></body></html>"""


def pill(x, y, length, h, color, opacity):
    return (f'<rect x="{x:.1f}" y="{y - h / 2:.1f}" width="{length:.1f}" height="{h}" rx="{h / 2}" '
            f'fill="{color}" opacity="{opacity:.2f}"/>')


def option_a():
    """Day ring in the safe area; around it, rows of beads like a week of days, fading toward the ring."""
    rnd = random.Random(12)
    parts = []
    h, gap_y = 34, 120
    for row in range(-1, H // gap_y + 2):
        y = row * gap_y + 40
        x = -rnd.uniform(0, 300)
        while x < W:
            n = rnd.choice([1, 1, 2, 2, 3])
            cell = 0
            for _ in range(n):
                kind = rnd.random()
                length = h if kind < .35 else h * rnd.choice([2, 2.6, 3.4])
                d = math.hypot((x - CX) / 1.25, y - CY)
                # Quiet around the ring, fuller toward the edges; never inside the safe area's core.
                op = max(0.0, min(0.62, (d - 640) / 1500)) * rnd.uniform(.6, 1)
                if op > 0.03:
                    parts.append(pill(x + cell, y, length, h, rnd.choice(BEADS), op))
                cell += length + 14
            x += max(300, cell + 70)
    ring = ring_svg(CX - 8, CY + 22, 300, 128)
    return "".join(parts) + ring


def option_b():
    """A month of days: numbers with their beads (as in Calendar), today ringed in sun-gold at the centre."""
    rnd = random.Random(3)
    parts = []
    cw, ch = 560, 410
    rows = math.ceil(H / ch) + 2
    ox, oy = CX - cw * 3, CY - ch * (rows // 2)       # 7 columns; today's cell at the safe-area centre
    for r in range(rows):
        for c in range(7):
            x, y = ox + c * cw, oy + r * ch
            n = 12 + (r - rows // 2) * 7 + (c - 3)
            if not 1 <= n <= 31:
                continue
            dist = math.hypot((x - CX) / 1.3, y - CY)
            fade = max(0.0, 1 - dist / 2300)
            is_today = n == 12
            if is_today:
                parts.append(f'<circle cx="{x}" cy="{y}" r="132" fill="#1B1B1E" stroke="{SUN}" stroke-width="18"/>')
                op, size, weight = 1, 132, 700
            else:
                op, size, weight = 0.14 + 0.6 * fade, 120, 600
            parts.append(f'<text x="{x}" y="{y + size * 0.36:.0f}" text-anchor="middle" font-size="{size}" font-weight="{weight}" '
                         f'fill="#F5F5F7" opacity="{op:.2f}" style="font-variant-numeric:tabular-nums">{n}</text>')
            # Beads under the number: the day's events (as in Calendar).
            lens = [30, 64, 90] if is_today else [rnd.choice([30, 30, 64, 90]) for _ in range(rnd.choice([0, 1, 2, 2, 3]))]
            total = sum(lens) + 14 * (len(lens) - 1)
            bx = x - total / 2
            for L in lens:
                parts.append(pill(bx, y + 140, L, 30, rnd.choice(BEADS), 1 if is_today else 0.3 + 0.6 * fade))
                bx += L + 14
    return "".join(parts)


def main():
    os.makedirs(WORK, exist_ok=True)
    jobs, outs = [], []
    for name, fn in (("a-ring-beads", option_a), ("b-month", option_b)):
        src = os.path.join(WORK, f"{name}.html")
        open(src, "w").write(page(fn()))
        d = os.path.join(OUT, name); os.makedirs(d, exist_ok=True)
        out = os.path.join(d, "universal.png")
        jobs.append({"src": src, "out": out, "width": W, "height": H, "scale": 1})
        outs.append((name, out))
    jf = os.path.join(WORK, "jobs.json"); json.dump(jobs, open(jf, "w"))
    subprocess.run(["node", RENDER, jf], check=True)
    for name, uni in outs:
        # Review copies (not for upload): the full asset with its safe area, and how a 21:9 header and a 3:2
        # search card might cut it (centred on the safe area; the store decides the exact crop per device).
        views = [("universal", f"drawbox=x={SAFE[0]}:y={SAFE[1]}:w={SAFE[2]}:h={SAFE[3]}:color=white@0.7:t=6"),
                 ("header-21x9", f"crop={W}:{round(W * 9 / 21)}:0:{round(CY - W * 9 / 42)}"),
                 ("search-3x2", f"crop={round(H * 1.5)}:{H}:{round(CX - H * 0.75)}:0")]
        for t, vf in views:
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", uni, "-vf", vf + ",scale=1600:-2",
                            os.path.join(WORK, f"{name}-{t}.png")], check=True)
        info = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", "-g", "hasAlpha", uni],
                              capture_output=True, text=True).stdout.split()
        print(name, info[-5], info[-3], "alpha", info[-1])


if __name__ == "__main__":
    main()
