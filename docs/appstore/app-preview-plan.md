# App Preview video

**Status 2026-12-15: uploaded for all 12 store locales on version 1.0.1** (6.9" slot, IPHONE_67; poster frame
00:00:03:18 = 3.6 s, Today). Source files: `docs/appstore/previews/<asc-locale>/IPHONE_67_preview.mp4` (git-ignored).
Uploaded from the signed-in App Store Connect page (its /iris/v1 API: appPreviewSets → appPreviews → upload operations
→ uploaded + md5), because fastlane here has only an expired Apple ID session. The same release also got the Universal
header art (option A, en-US; other locales use it as fallback, "use header in search results" on) and iPhone Duo
outer-display screenshots for all 12 locales (`docs/appstore/screenshots/<locale>/duoin/`).

```
tools/heavy.sh tools/appstore-shots/preview.sh --locales all       # record (one sim, ~2.5 min a locale)
python3 -I tools/appstore-shots/preview_edit.py --locales all       # cut, frame, encode
tools/appstore-shots/upload.sh --previews --app_version X.Y.Z      # owner, signed in (fastlane needs the password)
```

Differences from the plan below: the welcome screen opens the video for 2.6 s (no second step); the event is
typed in each locale's own words (`preview.sh` TITLE table: one the icon guesser knows, since it only has
EN + KO keywords); the time wheel opens, but the time isn't changed; the end card is the icon + "Cal".
Each beat is framed like the screenshots (the listing's caption above, the recording in a rounded screen card).
Apple's spec page says a locale without its own preview falls back to the "next best available language",
not to none, but each locale still gets its own.

---

# Plan (original)

**Recommendation: make one 20–25 s preview, after the new onboarding and Today headline land.** It autoplays
(muted) at the top of the product page and in search results, ahead of the screenshots. A calm app sells on
how it *moves*: beads filling a day, an icon picking itself while you type, a task swiping to tomorrow. Stills
can't show that. Cost is low because the same UI test that takes the screenshots can drive it.

## Apple's rules (App Store Connect › App Previews)

- 15–30 s, portrait, **886 × 1920** for the 6.9"/6.5" iPhone slots; H.264 or ProRes 422 HQ, 30 fps, ≤ 500 MB;
  stereo AAC audio track (silence is fine).
- Footage must be **captured from the app itself** (screen recording). Text overlays and simple transitions are
  allowed. No device frames, no hands, no people using the phone, no pricing, no other apps.
- Up to 3 previews per locale. A locale without its own preview shows none (it doesn't fall back to English),
  so record each locale's own UI, the same as the screenshots.
- The poster frame (the still shown before playback) is chosen in App Store Connect. Use the Today frame.

## Storyboard (≈ 24 s, no voice, soft music optional)

| Time | Shot | What moves | Overlay (from the listing's captions) |
|---|---|---|---|
| 0–4 s | New onboarding (animated) → Today | The sun and beads animation, then Today fades in | 1: "Your whole day, at a glance" |
| 4–8 s | Today | Gentle scroll: weather + event count headline, timeline beads | — |
| 8–13 s | + → new event | Type "Dinner with Mina", the icon picks itself, time chip → 7 pm | 4: "Add a plan in seconds" |
| 13–17 s | Calendar | Month with beads, tap a day, the agenda slides in | 2: "Plans and to-dos, together" |
| 17–21 s | Tasks | Swipe a task to tomorrow, check one off | 3: "To-dos that keep up" |
| 21–24 s | End card | Light ↔ dark crossfade on Today, then the app icon + "Cal" | 6: "Private by design" |

## How it would be produced

1. A UI test `AppPreviewFlow` (beside `AppStoreShots`) plays the storyboard with fixed pauses, run per store
   locale with the same launch table (`tools/appstore-shots/locales.py`: language, region, labels).
2. `xcrun simctl io <udid> recordVideo --codec h264 --force raw.mov` records while the test runs (one headless
   simulator, deleted after, as `capture.sh` does).
3. `ffmpeg` (installed) trims, scales to 886 × 1920, adds the caption overlays from the listing file and a
   silent or licensed audio track, and writes `docs/appstore/previews/<asc-locale>/IPHONE_67_preview.mp4`.
4. `upload.sh` would pass `--app_previews_path` (fastlane deliver uploads previews with the screenshots).

Blocked on: the new onboarding (owner approval pending) and the new Today headline. The storyboard uses both.
