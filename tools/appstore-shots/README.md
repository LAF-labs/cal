# App Store screenshots, store copy and canvas pages

Everything here runs from the repo root with the system `python3`, `node` and Google Chrome (headless, via the
DevTools protocol in `render.mjs`; no npm packages, no PIL).

| File | What it does |
|---|---|
| `capture.sh` | Raw captures of the real app (sample data, 9:41, `-screenshotNow`), one headless sim per size, deleted after. `--sizes "6.9 6.3 6.5"` → 1320×2868 / 1206×2622 / 1284×2778, `--locales "en-US de …"\|all`: the app in each store locale's language and region (`locales.py`; `--langs "en ko"` still works). Output `docs/appstore/screenshots/<locale>/<size>in/`. |
| `locales.py` | Store locale → `-AppleLanguages` / `-AppleLocale` (region sets week start, date and time formats) and the editor labels the UI test taps, read from the String Catalogs. One table for capture and frames. |
| `frames.py` | Marketing frames: caption (from the listing file) + the capture as a rounded screen card. Output `docs/appstore/screenshots/framed/<locale>/<size>in/NN-<screen>.png`, exact size, no alpha. |
| `make.sh` | One command: check listings → (optional `--capture`) → frames. `--locales all` frames every listing. |
| `release.sh` | **The whole product page**: check → capture every store locale → frames (`--strict`: no English fallback) → `export_metadata.py --stage-shots`. Default sizes `"6.9 6.3"`. Uploads nothing. |
| `export_metadata.py` | Listings → fastlane `deliver` files: `docs/appstore/metadata/<asc-locale>/*.txt`, copyright/categories, review notes, `docs/appstore/deliver/{app_rating_config,app_privacy_details}.json`; `--stage-shots` copies framed PNGs to `docs/appstore/screenshots/upload/<asc-locale>/`. `--privacy coarse-location` for the over-disclosure option; `--not-first-version` adds What's New. |
| `upload.sh` | For the owner, signed in: dry run (HTML preview), `--go` uploads metadata + screenshots + age rating, `--privacy` uploads App Privacy. Never run by an agent. |
| `listings.py` / `check_listings.py` | Parse / check `docs/appstore/listings/<locale>.md` (name, subtitle ≤ 30, promo ≤ 170, keywords ≤ 100 bytes, no keyword repeating the name/subtitle, 6 captions). |
| `render.mjs` | HTML/SVG → PNG (or a JS measurement with `"eval"`) for a list of jobs, one Chrome. |
| `canvas_pages.py` | Writes the canvas pages "앱 아이콘 후보", "스토어 문구", "스토어 스크린샷 시안". |
| `canvas-blobs.json` | `/_blob` urls of the images uploaded to the canvas. |

Icons live in `tools/icon/icons.py` (same renderer); `tools/icon/export.py` writes every candidate export-ready (Xcode `AppIcon.appiconset`, App Store 1024, all classic sizes) to `docs/appstore/icon-candidates/v2/export/`; `tools/icon/use.sh <n>` drops the pick into the app. App Preview plan: `docs/appstore/app-preview-plan.md`.

## Common runs

```
tools/appstore-shots/make.sh                                    # en-US + ko, 6.9", existing captures
tools/appstore-shots/make.sh --sizes "6.9 6.3"                  # + the 6.3" set Apple now lists as required
tools/appstore-shots/make.sh --capture --sizes "6.9 6.3"        # recapture first (build + one sim per size)
tools/appstore-shots/make.sh --locales all --sizes "6.9 6.3"    # every store locale (after the owner approves)
tools/appstore-shots/make.sh --capture --locales "de ja" --sizes "6.9 6.3"   # capture + frame chosen locales
```

Captions: `## Screenshot captions` table in each listing file; ` / ` in a headline is a manual line break. Long
lines shrink to fit two lines. Each store locale is framed over **its own** captures (the app in that language and
region). A locale not captured yet falls back to the same language's other region, then en-US, and `frames.py`
lists it. Once the app's translations land (docs/l10n/): `make.sh --capture --locales all --sizes "6.9 6.3"`.
A new store locale needs a row in `locales.py` and a listing file. The UI test finds the editor's "Time",
"Category and icon"/"Category" and "Icon" buttons by their translated labels, which `locales.py` reads from the
catalogs (an untranslated key falls back to English, as the app does).

No drawn iPhone: Apple's marketing rules allow only its official bezels (untilted, copy beside them), so frames
show the UI as a rounded screen card. To use the official bezel instead, put Apple's PNG (Apple Design Resources)
behind `.dev img` in `frames.py`.

## Canvas pages (Calendar & Tasks v2 전체 화면, slug 55480944-…)

1. `upload_asset` the PNGs (≤ 25 a call; framed shots at half size: `sips -Z 1434`), record urls in `canvas-blobs.json`.
2. `read_file` the live `project/canvas.json` (others edit it) → `<live>`.
3. `python3 -I tools/appstore-shots/canvas_pages.py .build/canvas-root <live>`.
4. Optional height fit: render each board with an `eval` job that returns the content bottom, write
   `.build/canvas-root/heights.json` (`{"ST-ja": 2130, …}`), rerun step 3.
5. `publish_files` patch mode, ≤ 15 files a call, `project/canvas.json` last; `shared_live: "public"`, `artifact_title`.
