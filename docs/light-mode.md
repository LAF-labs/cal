# Light mode (2026-12-07)

Status: CalDesign tokens and primitives are adaptive; Settings › Display › Appearance (System / Light / Dark) is
persisted and applied app-wide; FeatureTasks and FeatureSettings are adapted and snapshot both schemes.
FeatureToday / FeatureCalendar / FeatureEditor still need the follow-up pass at the end of this file.

## The idea in daylight

Same design language, lit differently: a warm off-white ground, white cards, near-black ink, greys that keep
their order (text → text2 → text3 → headline grey), the category hues kept but deepened so beads, rings and
chips read on white, and the sun split in two — a **deep amber** wherever the accent is a line or words
(today rings, now line, "Move all to today", Undo, the Cal destination dot) and the **sun-yellow fill with an
ink glyph** wherever it is a surface (+, ✓ save, switches, Sun buttons). No row dividers, no new decoration:
light cards get a 0.5 pt black 4.5 % hairline and a 4 % soft lift instead of dark mode's top highlight.

Rules for every feature:
- Use `CalColor` tokens only. They are dynamic (`Color(light:dark:)` built on `UIColor` trait providers), so
  `.preferredColorScheme` / `\.colorScheme` switch everything. `CalColor.mix(_:_:over:)` is dynamic too.
- `sun` = accent stroke/text. `sunFill` = accent surface under `ink`. Never put `ink` on `sun`.
- On a solid **category** fill use `onCategory` (ink in dark, white in light), never `ink`.
- Category colours are graphics in light mode (≥3.9:1 on the ground, ≥3.2:1 as an icon on their own 22 % tint) —
  not 13 pt text. Late/overdue words use `late`; destructive words use `danger`.
- The toast is the same dark pill in both schemes (a high-contrast snackbar over daylight screens; Undo stays
  sun-yellow). `ToastView` forces `\.colorScheme = .dark` inside itself.
- Liquid Glass (`.glassEffect(.regular…)`) follows the scheme by itself; only our tints changed
  (`glassPill`, `glassTint`). The + button keeps its sun-yellow glass and ink glyph.
- (Sign in with Apple was dropped for v1 on 2026-12-14; no Apple button any more.)

## Tokens

### Surfaces

| Token | Dark | Light | Use |
|---|---|---|---|
| `bg (ground)` | `#18181A` | `#F4F2ED` | screen background |
| `bg3 (card)` | `#212124` | `#FFFFFF` | cards |
| `bg2 (raised)` | `#2C2C30` | `#ECEAE4` | circle buttons, sheet chips, selected day, row icon circles |
| `bg4 (on)` | `#3B3B40` | `#E2DFD8` | filter chip on, switch off track |
| `bg6 (behind)` | `#0A0A0B` | `#E8E6E0` | behind everything |

### Text and accents (WCAG contrast; AA for 13 pt meta = 4.5)

| Token | Dark | on ground / card / bg2 | Light | on ground / card / bg2 |
|---|---|---|---|---|
| `text` | `#F4F3EF` | 15.97 / 14.46 / 12.52 | `#19191B` | 15.69 / 17.56 / 14.59 |
| `text2` | `#9D9DA4` | 6.58 / 5.96 / 5.16 | `#55555C` | 6.61 / 7.39 / 6.15 |
| `text3` | `#85858C` | 4.84 / 4.38 / 3.80 | `#5E5E65` | 5.75 / 6.43 / 5.35 |
| `textMuted` | `#7C7C83` | 4.28 / 3.88 / 3.36 | `#66666D` | 5.09 / 5.70 / 4.74 |
| `sun` | `#F5D36C` | 12.17 / 11.02 / 9.55 | `#8A5B00` | 5.25 / 5.87 / 4.88 |
| `late` | `#F3937F` | 7.84 / 7.10 / 6.15 | `#B03F2A` | 5.23 / 5.85 / 4.86 |
| `danger` | `#FF6B61` | 6.36 / 5.76 / 4.99 | `#C42E26` | 4.98 / 5.58 / 4.64 |

Every light grey passes 4.5:1 for 13 pt meta on the ground, on cards and on `bg2`; text3 also passes on `bg4`
(4.83). Dark values are the prototype's, unchanged: dark `text3` on cards is 4.38 and the headline grey
`textMuted` is 28 pt display text (3:1 large-text rule), as before.

### Category colours

| Category | Dark | vs ground / card · ink glyph on it | Light | vs ground / card · icon on 22 % tint · white glyph on it |
|---|---|---|---|---|
| blue | `#80ABF7` | 7.67 / 6.95 · 7.60 | `#3B73DB` | 4.03 / 4.51 · 3.39 · 4.51 |
| coral | `#F3937F` | 7.84 / 7.10 · 7.77 | `#CF4E37` | 3.91 / 4.38 · 3.25 · 4.38 |
| green | `#7FD19E` | 9.72 / 8.81 · 9.63 | `#1D8551` | 4.15 / 4.64 · 3.47 · 4.64 |
| lilac | `#B79DF3` | 7.71 / 6.98 · 7.63 | `#8660DA` | 3.99 / 4.47 · 3.38 · 4.47 |
| teal | `#6FCFD0` | 9.72 / 8.80 · 9.62 | `#108389` | 4.05 / 4.54 · 3.40 · 4.54 |
| pink | `#F29BC4` | 8.66 / 7.85 · 8.58 | `#C44283` | 4.21 / 4.71 · 3.46 · 4.71 |
| amber | `#F2BC6B` | 10.28 / 9.31 · 10.18 | `#A46C08` | 3.97 / 4.44 · 3.37 · 4.44 |
| slate | `#A3A9B8` | 7.54 / 6.82 · 7.46 | `#687186` | 4.37 / 4.89 · 3.70 · 4.89 |

Dark uses ink glyphs on the pastels; light uses white glyphs on the deeper colours (`onCategory`).
Done caps (`CategoryCap(.done)`) keep ink on the 50 % tint in both (≥8.4:1 in light). The `now` cap uses
`onCategory` once the solid part covers the icon, ink before that.

### Accent and other tokens

| Token | Dark | Light | Notes |
|---|---|---|---|
| `sun` | `#F5D36C` | `#8A5B00` | accent as line/text: today rings, now line, links, Undo (5.25:1 on ground) |
| `sunFill` | `#F5D36C` | `#F5C844` | accent as surface under `ink` (ink on it 11.06:1); +, ✓, switches, Sun buttons |
| `sunGlow` | sun 12 % | `#F5C844` 22 % | Today's corner glow (`ScreenBackground(glow:)`) |
| `ink` | `#19191B` | `#19191B` | glyphs on `sunFill` and on light tints |
| `onCategory` | `#19191B` | `#FFFFFF` | glyphs on a solid category colour (ring check, swipe ✓, now cap) |
| `late` | `#F3937F` | `#B03F2A` | overdue / late words |
| `danger` | `#FF6B61` | `#C42E26` | destructive words and fills (white text on light fill 5.58:1) |
| `bg5` | white 6 % | black 5 % | hairline fills |
| `glassPill` | white 10.5 % | black 6 % | selected tab pill in the glass island |
| `glassTint` | white 6 % | white 30 % | corner glass button tint |
| `cardEdge` | white 5 % (top gradient) | black 4.5 % (0.5 pt hairline) | card edge |
| `cardShadow` | clear | black 4 %, r 10, y 2 | light card lift |
| `pressed` | white 4 % | black 4 % | row press highlight |
| Chip `.prop` on | white 18 % | black 10 % | inside `Chip` |

`AppearanceTests` (CalDesignTests) resolves the tokens per scheme and re-checks the contrast promises above.

## Appearance preference

- `CalCore.Appearance` (`system` / `light` / `dark`, `.colorScheme: ColorScheme?`), `Prefs.appearance`
  (default `.system`). `Prefs` now decodes missing keys with defaults, so prefs saved by older builds still load.
- Per device, like haptics: saved in UserDefaults with the rest of `Prefs`, **not** synced to iCloud KVS.
- Settings › **Display / 화면** › **Appearance / 화면 모드**: System / Light / Dark (시스템 설정 / 라이트 / 다크).
- App: `.preferredColorScheme(prefs.appearance.colorScheme)` plus `WindowAppearance`, which sets the window's
  `overrideUserInterfaceStyle` (needed because `preferredColorScheme(nil)` doesn't hand the window back to the
  system after it was forced). `UIUserInterfaceStyle = Dark` removed from `App/Info.plist`; `LaunchBackground` and
  `AccentColor` assets now have light + dark values.
- `UIUserInterfaceStyle: Dark` removed from `project.yml` too; `xcodegen generate` re-run (Info.plist and
  project.pbxproj came out unchanged apart from that key being gone).

## Done in this pass

- CalDesign: all tokens adaptive; `Card`/`cardBackground`, `Chip`, `CircleButton(.go)` (sunFill), `CategoryCap`,
  `TaskRing` (onCategory check), `CalSwitchStyle` (sunFill), `ScreenBackground` glow, `BottomFade`, glass island
  pill, corner glass tint, `AddButton`, toast (dark pill by design), headline greys via tokens.
- FeatureTasks: late words → `late`; swipe ✓ circle glyph → `onCategory`; swipe "Tomorrow" → `sunFill`;
  removed the forced dark scheme on the date sheet; light preview. Snapshots render `<name>.png` (dark) and
  `<name>-light.png`.
- FeatureSettings: Appearance row; Sun switch/Sun button → `sunFill`; row press → `pressed`; hold-to-delete
  text on the red fill → white in light; drag shadow lighter in light; Apple button black on light; light preview.
  Snapshots render both schemes (`.build/snapshots/settings/*-light.png`).

## Follow-up checklist — FeatureToday / FeatureCalendar / FeatureEditor (not edited here)

Grep of the current sources (2026-12-07; those folders were being edited by the design-feedback sessions):

**Forced dark scheme (remove)**
- [ ] `FeatureEditor/EditorSheet.swift:76` `.preferredColorScheme(.dark)` on the item sheet — real code, forces the sheet dark.
- [ ] `FeatureEditor/IconSheet.swift:178` `.preferredColorScheme(.dark)` on the icon sheet — real code.
- [ ] Previews only (fine to keep, add light twins): `FeatureToday/TodayView.swift:248,258`, `FeatureCalendar/CalendarView.swift:322,331`.

**Hard-coded dark colours**
- [ ] `FeatureToday/ScheduleCard.swift:113-116` timeline rail `Color(hex: 0x4A4A50)` / `0x303034` → e.g. `CalColor.bg4` above now / `CalColor.bg2` below (or new tokens).
- [ ] `FeatureCalendar/CalendarBar.swift:52` selected pill `Color.white.opacity(0.12)` → `CalColor.glassPill`-style adaptive.
- [ ] `FeatureCalendar/CalendarBar.swift:141` glass tint `Color(red: 40,40,44).opacity(0.72)` → adaptive (light: white ~0.6, or plain `.regular`).
- [ ] `FeatureCalendar/CalendarBar.swift:143` shadow black 45 % → lighter in light (≈ 12–15 %).
- [ ] `FeatureCalendar/CalendarSupport.swift:121` flat-glass fallback `Color(red: 40,40,44).opacity(0.94)` → adaptive (light: `CalColor.bg3` 0.94).
- [ ] `FeatureCalendar/MonthGrid.swift:107` white 6 % top highlight → `CalColor.cardEdge` (or drop in light).
- [ ] `FeatureEditor/EditorHeader.swift:64` white 6 % edge gradient → `CalColor.cardEdge`.
- [ ] `FeatureEditor/EditorStyle.swift:11` `on = white 18 %`, `:13` `day = white 20 %`, `:15` `well = black 32 %` → adaptive (light: black 10 % / black 12 % / black 5 %).
- [ ] `FeatureEditor/EditorStyle.swift:116` switch knob shadow black 30 % → ~12 % in light.

**Sun used as a fill (→ `sunFill`)** — `sun` is deep amber in light now
- [ ] `FeatureEditor/EditorStyle.swift:112` switch track `CalColor.sun` → `sunFill`.
- [ ] `FeatureEditor/EditorHeader.swift:136` area: confirm what fills behind the ink glyph — if it's sun, use `sunFill`.
- [ ] `FeatureToday/ScheduleCard.swift:278-284` now line/dot fill `sun` — fine as a line (amber); check the pulse reads on white.
- [ ] `FeatureCalendar/CalendarBar.swift:127` today dot `sun` — fine (graphic, amber in light).
- Strokes/text that stay `sun` (OK): `WeekStrip.swift:65`, `MonthGrid.swift:154`, `TasksCard.swift:68`, `TodayHeadline.swift:51` (sun icon in the greeting — amber in light; consider `sunFill` with a thin `sun` outline if it looks brown), `Panels.swift:38,123,206`, `TimePanel.swift:103`, `EditorHeader.swift:173` tint.

**Ink on a category colour (→ `onCategory`)**
- [ ] `FeatureEditor/EditorHeader.swift:136` `CalColor.ink` icon on `Circle().fill(color)` (category) → `onCategory`.
- [ ] `FeatureEditor/IconSheet.swift:94,132` `on ? CalColor.ink : color` on a category fill → `onCategory`.

**Category colour used as text (→ `late`, or text tokens)**
- [ ] `FeatureToday/TasksCard.swift:100` and `FeatureCalendar/DayAgendaView.swift:223` late time in `CalColor.coral` → `CalColor.late`.
- [ ] `FeatureEditor/TimePanel.swift:110` coral text on its 18 % tint → `CalColor.late` (tint can stay coral).

**Fine as is (masks / hit areas)**
- `FeatureToday/TodayView.swift:67-68`, `FeatureEditor/TimePanel.swift:204-205` (gradient masks), `FeatureCalendar/CalendarView.swift:74` (hit area).

After the pass: render each feature's snapshots in both schemes (pattern: `TasksSnapshotTests.render` /
`SettingsSnapshotTests.render` loop over `[.dark, .light]` and append `-light`).
