# Canvas pipeline (how the "Calendar & Tasks v2 전체 화면" canvas was made)

Canvas: https://claude.ai/artifact/BXnysUr8GEn1qZ97Way3Ru (slug 55480944-aca1-474f-b593-b80f07f6ec5c, Design type, read = public:
every publish_files / upload_asset / edit_version call needs shared_live "public" and artifact_title "Calendar & Tasks v2 전체 화면").
Its files live under project/: canvas.json (index; copy of the last one I sent is in current-project/) + one .dc.html per artboard.
Read the Design type's instructions with describe_type (slug bcd2878f-a88d-4094-a616-8e39d8a5fd8a) before writing; always re-read the
live canvas.json (the owner edits by hand) and keep every entry you don't change.

1. `python3 -I snapserver.py <snaps_out_dir> <folder_holding_app.html> [port]` (default port 8765; also serves the html so fetch is same-origin).
2. Open http://127.0.0.1:8765/app.html in the browser pane, paste snap.js, drive each state, `await snap('name', phoneElement)`.
3. upload_asset app.css (the prototype's CSS + static glass fallbacks) → /_blob/<id>.
4. `python3 -I build_artboards.py <snaps_out_dir> <project_dir> /_blob/<id> '[["today","KO-Today","Today"], ...]'`
5. publish_files patch mode: canvas.json + the new .dc.html files (≤10 files a call).

## Page "실제 앱 (한국어)" (KO-01 … KO-24): the real app, in Korean
Source of truth: the captures in `docs/screens/ko/`. Files (all here):
- `make-app-ko.py` → `app-ko.html` + `sprite-ko.svg`: the prototype patched to the real app (Korean copy from the xcstrings /
  CalFormatter / *Copy.swift, 12-hour "오후 2:30", weeks from Sunday, today = Tue 8 Dec 2026 15:20 (the captures' `-screenshotNow 2026-12-08T15:20`), SampleData.swift's data anchored on
  today, gear inside Today's scroll view, categories page, onboarding pages, 오전/오후 wheel column first). `ko.css` holds the CSS
  differences; it is inlined into app-ko.html and appended to app.css for the canvas (`cat app.css ko.css` → upload → `ko-blobs.json`).
- `drive-ko.js`: after snap.js, `await driveKO()` on http://127.0.0.1:8765/app-ko.html snaps all 24 states in an order that
  reproduces the captures (e.g. 마테오 done for 07–16, 리스본 deleted for 17).
- `build_ko.py <snaps> <project_dir> <css_url> '<[[snap, stem, title, ref_url], …]>'` writes `<stem>.dc.html` and the reference
  capture artboard `<stem>-ref.dc.html`; `--compare <dir>` writes local side-by-side pages (snapshot | capture) for checking.
- snap.js now shifts scrolled wheel/icon-grid children with `top` (the old negative padding was ignored by browsers).

## 2026-12-08 refresh (sheet 2.0 + light page)
- Captures: `docs/screens/ko/` (dark) and `docs/screens/ko-light/` (light), 26 each, all taken with `-useSampleData -uiAppearance
  dark|light -AppleLanguages "(ko)" -AppleLocale ko_KR -screenshotNow 2026-12-08T15:20` on an iPhone 17 Pro sim, status bar 9:41.
  Sample data has no 방해 금지 (App Store 2.3.3), so no DND chip anywhere.
- New states: 11b (아이콘 고르기 sheet, opened from the category panel's 아이콘 row) and 12b (repeat panel, 매주 · 10회).
  make-app-ko.py's "sheet 2.0" block adds the repeat chip/panel and the icon sheet; icon-group names are read from every
  `Packages/CalKit/Sources/*/Resources/Localizable.xcstrings` (+ App/), so moving strings between modules doesn't break it.
- Light: `ko.css` has a `.phone.light` block (tokens from docs/light-mode.md). To snap it, reload app-ko.html, add class `light` to
  every `.phone`, wrap snap so names get an `L-` prefix (`const s0 = snap; snap = (n, p) => s0('L-' + n, p)`), then `driveKO()`.
  build_ko.py gives `L-*` snaps a light page/wrapper (#E8E6E0 / #F4F2ED).
- Canvas: page `app` holds KO-NN (dark), page `light` "라이트 모드" holds KO-L-NN with the same rows/positions (row y = r*2368,
  editable at +260, ref at +1254, 482 px apart; row 1 = 08 09 10 11 11b 12 12b 13). Blob ids (css + every ref PNG, `L` = light)
  are in `ko-blobs.json`.

## 2026-12-14 recapture (dark + light pages)
- Captures: all 26 retaken in both looks into `docs/screens/ko/` (dark) and `docs/screens/ko-light/` (light), 1206×2622,
  iPhone 17 Pro sim (iOS 26.5), status bar 9:41, `-useSampleData -screenshotNow 2026-12-08T15:20 -AppleLanguages (ko)`.
  Driven by `ko-shots/` (a throw-away UI-test project that launches the installed `com.laflabs.cal`; compiles
  CalDesign's AccessibilityIDs.swift): `UDID=… ko-shots/run.sh dark|light <out>`. Gotchas:
  - Xcode 27.2 (installed 12/9) rejects `RepeatGlyphShape: Shape` (EditorHeader.swift:306, ConformanceIsolation) in Swift 6
    mode, so the app was built with `xcodebuild … -derivedDataPath .build/dd-canvas SWIFT_VERSION=5` (no source change).
  - Sheets need the hardware-keyboard mode (no on-screen keyboard over the sheet, placeholder kept): with a text field
    focused, iOS Simulator tool `set_keyboard hide`. XCUITest `typeText` turns the on-screen keyboard back on, so 21 is
    paused (flag files `onboarding.ready` / `typed.flag` in the out dir) while you toggle `set_keyboard show` → `hide`.
  - Delete account now clears the name, so 21 types "Noor" itself.
- Canvas pages (order): `app` "실제 앱 · 다크 (한국어)" (launch), `light` "실제 앱 · 라이트 (한국어)" (KO-L-NN-ref, same
  positions/titles), `proto` "구버전 프로토타입 (영문, 12/6)", `old` "구버전 (편집용, 12/7)". The old prototype boards
  and notes now carry `page: "proto"` explicitly (a pageless board goes to the FIRST page). PNGs uploaded at 804×1748;
  ids in `ko-blobs.json` (`NN` dark, `LNN` light).

## 2026-12-14 page "변경안 (승인 대기)" (id `proposal`, launch page)
- Captures: `ko-shots/Tests/Proposal.swift` (same project as Screens; Base.swift now also reads `SHOT_LANG=en`, `SHOT_ARGS`
  = extra launch args, `SHOT_TAG` = file-name suffix for testToday). App built from the working tree with
  `-derivedDataPath .build/dd-proposal`; sim "Cal Proposal" (iPhone 17 Pro, 26.5, 9:41), keyboard set to hardware mode
  (iOS Simulator `set_keyboard hide` with the title field focused) before testEditor / testToastThenSheet.
- PNGs resized to 804×1748, uploaded; ids in `proposal-blobs.json` ("before" = `ko-blobs.json` dark ids; EN before =
  docs/appstore/screenshots/en-US/6.9in/01-today.png, 12/8, which still shows the Do-not-disturb chip).
- `python3 -I build_proposal.py proposal-spec.json <root> <live canvas.json>` writes the boards (pair / single / text)
  and the merged index (page `proposal` first, launch on it); publish_files patch mode.
- Part 2 (weather): today-weather's `-mockWeather clear,cold,…` (one word per day from today, comma-separated, or `none`) via
  `SHOT_ARGS`; week-strip states via `Proposal/testWeekStrip`. Board kinds `weather` (capture + "지금 앱" / "변경안 문구"
  panel; rain-afternoon and big-drop lines are mock text from docs/weather-copy.md, the app can't show them yet) and `bank`
  (parses docs/weather-copy.md tables into KO/EN `<table>`s, one row per line so the owner can comment per line).
- Boards 16–17 (headline = weather + event count; Settings › Notifications), real captures from the working tree:
  `Proposal/testHeadlineDays` (today, then Dec 9…12 in the week strip; `SHOT_TAG` suffix) and `Proposal/testNotificationsRow`,
  with `SHOT_ARGS="-mockWeather rain,clear,colder,snow,mild,cloudy,warmer [-emptyDays 0,1]"` (`-emptyDays` = Debug-only, drops
  the sample events on those day offsets, for the 0-event headline). Built with a small spec (only the new boards + notes
  `prop-row7/8`) so the live boards 12–15 and the owner's launch page/page order stay as they are.
- Boards 12–15 approved (2026-12-14, «나머지 모두 승인»): the mock boards are relabelled "승인됨 · 앱 적용" and the real-app
  boards `A-12…A-15` (+ `-en`) sit in the last rows (notes `prop-row9/10`). Board kind `row` = any number of labelled phones.
  Captures: `Proposal/testWeatherSettings` (Settings › Display, the unit menu, Fahrenheit, Settings › Weather, Today in °F;
  use `-emptyDays 0` so the high/low line shows), `testWeatherPage`, `testLocationButton` (`-mockLocation notAsked`; the
  fixed source grants on tap), `testNewEventTrack` (`SHOT_NOW` 09:20 overlaps Team sync, 15:20 doesn't), icons via
  `testHeadlineDays` with `-mockWeather clear,thunderstorm,fog,windy,partlyCloudy,…` and `testToday` at 21:00 (night icons).
  `-mockLocation notAsked|denied` is Debug-only (default allowed).

## 2026-12-14 evening recapture (approved changes applied)
- All 26 dark (`docs/screens/ko/`) + 26 light (`docs/screens/ko-light/`) retaken from the Debug app that `tools/ci.sh`
  built (`.build/dd-ci`), after the "변경안" page was approved and applied (Pretendard, editor without the when line
  or hint, flat Today, no DND chip, weather headline, new onboarding). Page `proposal` renamed "승인됨 · 앱 적용".
- `Screens.swift`: onboarding has no name step now (no `typed.flag` wait). 21 = step 1 after its entrance motion,
  22 = step 2. The date chip is tapped again if the month grid didn't open (the first tap can just end title editing).
- Run every capture through `tools/heavy.sh` (BUILD_PLAN rule 9). The sim needs the hardware keyboard on
  (iOS Simulator tool `set_keyboard hide`), and that setting survives reboots of the same sim.
- Only the `-ref` boards were swapped (new /_blob ids in `ko-blobs.json`). The editable KO-NN prototype boards beside
  them are the 12/8 HTML prototype and still show the old fonts and the glow.
