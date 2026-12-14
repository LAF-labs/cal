# App icon candidates

## Round 2 (2026-12-14) — `v2/`, waiting for the owner's pick on the canvas page "앱 아이콘 후보"

Rendered by `python3 -I tools/icon/icons.py` (SVG → PNG with headless Chrome via `tools/appstore-shots/render.mjs`;
no packages). Six options, each 1024 × 1024 opaque PNG in `-any` (light + App Store), `-dark`, `-tinted`
(greyscale on black), plus `home-<n>-*.png` (light / dark / tinted home-screen crops at @3x, icon at 62 pt)
and `home-all-<mode>.png` (all six next to plain colour tiles that stand for the crowded calendar colours —
not other apps' icons). One-line rationale per option: `v2/icons.json`.

| # | Name | Idea |
|---|---|---|
| 1 | 해와 구슬 · Sun & beads | Round 1's wired icon, refined: big sun (today) over four category beads, charcoal. **Recommended.** |
| 2 | 하루 고리 · Day ring | A ring open at the top right with one bead in the gap; ink on sun-yellow. Best PPO challenger. |
| 3 | 해 달력 · Sun page | Yellow calendar page, binder tabs, today ringed. Most literal; page shape is crowded (5.2.5 risk). |
| 4 | 해의 길 · Sun path | Seven beads on an arc (a week), the middle one the sun. Beads get small below ~40 pt. |
| 5 | 해돋이 · Sunrise | Half sun over a horizon line and four beads; cream light face. |
| 6 | 해 체크 · Sun check | Sun disc with a tick. Clearest at tiny sizes; ticks are common among to-do apps. |

Why yellow/charcoal: of 28 leading calendar/to-do icons (market-research.md §3) none uses a yellow field or
yellow on charcoal; white+red, red, blue and green are crowded. After the pick: rebuild the chosen shapes in Icon
Composer (`.icon`, layered for Liquid Glass, clear + tinted modes), then wire it into the asset catalog (app code —
another session's folder). `tools/icon/render.swift --wire <n>` only knows round 1.

## Round 1 (2026-12-08) — files in this folder

Rendered by `tools/icon/render.swift` (CoreGraphics, no dependencies). Each candidate has three 1024 × 1024
faces: `-any` (light Home Screen + App Store; opaque, no alpha), `-dark`, `-tinted` (greyscale on black; iOS
applies the user's tint). `contact-sheet.png` shows each at 60 pt (180 px @3x) and 60 px on light, dark and
tinted (amber) wallpapers.

| # | Name | Idea | any / dark / tinted |
|---|---|---|---|
| 1 | **Sun & beads** (wired in) | A big sun bead — today — over a row of four category beads (blue, coral, lilac, green): the day's plans. | charcoal / charcoal / white sun + grey beads |
| 2 | **Month of beads** | A 4 × 4 month of quiet dots; four carry category colors, today is a sun bead with a ring. Most "calendar" of the three. | cream / charcoal / greys |
| 3 | **C and bead** | A thick open C (Cal, the ring of a day) with one bead resting in the opening. Boldest at small sizes. | ink on sun-yellow / sun on charcoal / white |

Notes for choosing:
- 1 and 3 read best at 60 px; 2's dots get busy below ~40 pt (Spotlight, Settings).
- 3 is the most distinctive on a Home Screen full of white and blue icons; 1 is the most "Cal" in mood
  (dark warm ground, sun accent, beads).
- Switch with `swift tools/icon/render.swift --wire <n>` from the repo root. It rewrites
  `App/Assets.xcassets/AppIcon.appiconset` (three 1024 images: any, dark, tinted) and re-renders this folder.
- iOS 26 adds its own Liquid Glass edge highlight to icons from an asset catalog. For layered glass effects,
  the chosen design can later be rebuilt in Icon Composer (`.icon`) from the same shapes.
