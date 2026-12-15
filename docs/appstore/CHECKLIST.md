# Cal v1.0 — submission checklist (owner)

Everything in the repo is ready for a signed build except what needs your Apple Developer account. Do these
in order; each step names where. Bundle ID `com.laflabs.cal`, iCloud container `iCloud.com.laflabs.cal`,
App Group `group.com.laflabs.cal`,
version 1.0 (1).

## Signing status (2026-12-14, signing session)

Team **yanggyun kim (Individual), Team ID `JA55KTZH34`** — the LAF-labs account (it also holds
`com.laflabs.haru`), set in `project.yml` (project-level `DEVELOPMENT_TEAM` + `CODE_SIGN_STYLE: Automatic` on
every target). Xcode's automatic
signing (`xcodebuild -allowProvisioningUpdates`) registered on that account:

- App ID `com.laflabs.cal` with iCloud (CloudKit), Push Notifications, App Groups, WeatherKit capability. (It also
  has Sign in with Apple ticked from before; the app no longer asks for it since SIWA was dropped on 2026-12-14, so
  it's harmless; untick it in the portal when convenient.)
- iCloud container `iCloud.com.laflabs.cal`;
- App Group `group.com.laflabs.cal`;
- profile "iOS Team Provisioning Profile: com.laflabs.cal" (development; the 3 devices already on the team).
  The App Store profile is made at the first export/upload.

The App ID, iCloud container and App Group registered earlier that day under the previous prefix are still on
the account, unused (iCloud containers can't be deleted; the App ID can be removed in the portal if you like).

Left for you: C.2–C.6 on a real iPhone signed in to iCloud (the
simulator had no iCloud account, so CloudKit wasn't exercised: the app opened its store local-only), D.1–D.2
(deploy the CloudKit schema to Production), F (App Store Connect app record), H (bump build, upload).
Devices: the development profile already holds the 3 iPhones registered on this team; a new iPhone gets
added automatically when you run from Xcode with it plugged in (or Devices › + in the portal).

Verified: signed device Debug build (entitlements via `codesign -d --entitlements`), simulator Debug build,
Release `archive`, and a local App Store export (`aps-environment` → production, CloudKit → Production;
nothing uploaded; done under the previous App ID, the device build repeated on `com.laflabs.cal`). Live WeatherKit
works on `com.laflabs.cal` (B.4). Not verified: CloudKit (see C.3 and D).

From the terminal (no Xcode UI needed), the first build on a new Mac or after a capability change:
`xcodebuild -project Cal.xcodeproj -scheme Cal -destination 'generic/platform=iOS' -allowProvisioningUpdates build`.

Companion files in this folder: `store-listing.md` (EN + KO copy), `app-review-answers.md` (App Privacy,
age rating, export compliance, review notes, known risks), `icon-candidates/` (pick an icon).
The web pages (home, privacy, support) are the static site in `/site` (see E).

## A. Decide first

- [x] **Pick the app icon** — done 2026-12-14: candidate 2 "day ring" (`icon-candidates/v2/2-day-ring-*`), installed in
      `App/Assets.xcassets/AppIcon.appiconset` (any/dark/tinted 1024). To switch later: `tools/icon/use.sh <n>`, then rebuild.
- [x] **Sign in with Apple: keep or drop for v1?** Done 2026-12-14: **dropped** (owner). The entitlement is out of
      `project.yml` / `App/Cal.entitlements`; onboarding has no sign-in step; Settings has no account rows; sync
      stays on the user's own iCloud. "Delete account" became "Delete all data" (same erase, no Apple link).
- [ ] **Contact email** for the web pages and App Store Connect.

## B. Apple Developer portal (developer.apple.com › Certificates, IDs & Profiles)

1. [x] Membership active (Apple Developer Program, individual or organization). Note your **Team ID**
       (Membership details, 10 characters).
2. [x] (done by Xcode, 2026-12-14) Identifiers › **+ › App IDs › App** — Bundle ID explicit `com.laflabs.cal`, description "Cal".
       Capabilities: **iCloud** (include CloudKit support), **Push Notifications**, **App Groups**,
       (Sign in with Apple: not needed, dropped in A.)
3. [x] (done by Xcode, 2026-12-14) Identifiers › **+ › iCloud Containers** — `iCloud.com.laflabs.cal`. Then edit the App ID › iCloud ›
       Configure › tick this container.
   - [x] (done by Xcode, 2026-12-14) Identifiers › **+ › App Groups** — `group.com.laflabs.cal`. Then edit the App ID › App Groups ›
         Configure › tick it. CalData writes a 14-day snapshot (`upcoming.json`) there for future widgets.
4. [x] **WeatherKit on `com.laflabs.cal`** — done 2026-12-14: WeatherKit ticked on the App ID's **App Services**
       tab (Xcode only sets the Capabilities tab; without it the token call gets 401 and Today shows the schedule
       line). With the profile regenerated, a signed simulator build at Seoul (13:55) got a JWT and a daily forecast:
       Today read "오늘은 비 와요. / 최고 7° · 최저 3°" with the Apple Weather mark and "날씨 데이터 출처" link.
       After changing the App ID's capabilities, rebuild once with `-allowProvisioningUpdates`; Xcode keeps using a
       cached profile, so delete the stale `com.laflabs.cal` ones from
       `~/Library/Developer/Xcode/UserData/Provisioning Profiles` first. 500,000 calls a month are included; Cal
       makes at most one forecast call per hour while Today is open.
5. [x] Push Notifications needs no certificate or key: CloudKit's silent pushes are delivered by Apple.
6. [x] Leave profiles to Xcode (automatic signing). Done: development and App Store profiles exist.

## C. Xcode

1. [x] (done 2026-12-14, `JA55KTZH34`, project-level) Put the Team ID in `project.yml` → `settings.base.DEVELOPMENT_TEAM` (all targets), then run `xcodegen`
       in the repo root (or set it in Xcode › Cal target › Signing & Capabilities; `xcodegen` would overwrite
       that, so `project.yml` is the durable place).
2. [ ] Signing & Capabilities shows no red: iCloud (CloudKit, container `iCloud.com.laflabs.cal` ticked,
       Key-value storage), Push Notifications, App Groups (`group.com.laflabs.cal` ticked), Background Modes ›
       Remote notifications, WeatherKit.
   - [ ] **Weather check on a real iPhone** (live WeatherKit verified on a signed simulator build 2026-12-14; the
         location prompt and a real fix still need a device). Open Today: no prompt
         on launch; "내 위치 날씨 보기" sits under the headline. Tap it → the location prompt ("approximate"
         preselected). Allow → the button goes and within a few seconds the headline
         reads e.g. "오늘은 흐려요. / 최고 4° · 최저 −3°", and the Apple Weather mark + "날씨 데이터 출처"
         link sit under the last card (the link opens Apple's legal attribution page). Tap tomorrow in the
         week strip → "내일은 …"; tap it again → Calendar opens on that day. Don't allow → the button goes for good, Settings › 날씨 shows "거부됨" with
         "iPhone 설정에서 켜기", and the headline is the schedule line ("오늘은 ▬ 일정 3개 … 있어요.") and no weather mark shows.
3. [ ] Run the **Debug** build on a real iPhone signed in to iCloud. Create one event, one task, recolor a
       category, and turn on Settings › Calendars and hide one calendar. This makes SwiftData create every
       record type in the CloudKit **Development** environment.
4. [ ] Check sync on a second device (or delete and reinstall: data should come back).
5. [ ] Try Settings › Delete all data on the test device; data should vanish there and on the second device.
6. [ ] Two-device data checks (QA D-6 to D-9, D-16; the code is safe by reasoning, these need real devices).
       Use two iPhones on the same Apple Account, both with Cal and iCloud on:
       a. **First launch close together** (D-6/D-7): erase Cal from both, open it on both within a few
          seconds. After a minute of sync, Settings › Categories shows Work, Personal, Home, Health once
          on each device (never missing, never twice).
       b. **Deleted built-in stays deleted** (D-7): delete Health on device A. Delete and reinstall Cal
          on device B: Health doesn't come back on B, and doesn't reappear on A.
       c. **Offline device during Delete all data** (D-9): put device B in Airplane Mode. On A, add an
          event, then Settings › Delete all data. Wait a minute, then turn B's network on and open Cal:
          B shows no old items, and A stays empty after a few minutes (nothing re-uploaded from B).
       d. **Large account, pending erase** (D-8): with ~500 items, start Delete all data on A with Wi-Fi
          off (it says the iCloud copy is pending). Turn Wi-Fi on and relaunch: A stays empty, also
          after the import finishes; B empties too.
       e. **Calendar choices follow the user** (D-16): file an iCloud Calendar event under a category
          on A. On B (same calendar shown), the event has the same category. (Do Not Disturb is no longer
          shown anywhere in the app since 2026-12-14; the stored flag still syncs.)
       f. **Time zone** (D-4/D-5): add a task due tomorrow and a timed event with a 15-min alert. In
          Settings › General › Date & Time, switch the time zone from Seoul to London: the task stays on
          tomorrow and the alert fires at the original instant (09:45 KST = 00:45 GMT).

## D. CloudKit Console (icloud.developer.apple.com)

1. [ ] Container `iCloud.com.laflabs.cal` › **Development** › Schema: record types `CD_Event`,
       `CD_TaskItem`, `CD_Category`, `CD_ExternalMeta` exist (from C.3; SwiftData entity names, `CalSchemaV2`;
       `CD_Event` and `CD_TaskItem` have the `CD_dayFormat` field).
2. [ ] **Deploy Schema Changes…** to **Production**. Without this, App Store / TestFlight builds (which
       use Production) cannot save to iCloud.
3. [ ] Redo D.2 whenever a later version adds a model or a property (Production schema is additive only:
       never rename or delete a property in a shipped model).

## E. Publish the web pages (GitHub Pages)

`site/` is the whole site, ready as it is: `index.html` (home), `privacy/`, `support/`, EN + KO, one
`style.css`, the icon PNGs and `.nojekyll`. No scripts, no web fonts, no CDNs, no trackers.
URLs (App Store Connect and Settings › Help / Privacy), fixed: the LAF-labs GitHub organization, repo `LAF-labs/cal`:
`https://laf-labs.github.io/cal/` · `…/cal/support/` · `…/cal/privacy/`
(`SettingsLinks.siteRoot` in `Packages/CalKit/Sources/CalEngine/Settings/SettingsModels.swift`).

1. [ ] Fill the placeholders (one command, from the repo root):
       `tools/site/fill.sh you@example.com "Your Legal Name"`
       It replaces, and then checks nothing is left:
       - `CONTACT_EMAIL` — `site/privacy/index.html` (Contact, EN + KO), `site/support/index.html`
         (contact box, EN + KO).
       - `LEGAL_NAME` — the `© 2026` footer of `site/index.html`, `site/privacy/index.html`,
         `site/support/index.html`; `docs/appstore/store-listing.md` (Copyright).
       By hand instead: `grep -rn 'CONTACT_EMAIL\|LEGAL_NAME' site docs/appstore`.
2. [ ] Nothing to rebuild for the URLs: the app already points at `laf-labs.github.io/cal/`.
3. [ ] On github.com, in the **LAF-labs** organization: repo `cal`. If `LAF-labs/cal` already holds the app's
       source and is private, GitHub Pages from a private repo needs a paid organization plan (GitHub Team);
       otherwise make the Pages source public. A different repo name changes the path (`…github.io/<repo>/`):
       then change `/cal/` in `SettingsLinks.siteRoot` and `store-listing.md` too.
4. [ ] Publish only the site, on its own branch `gh-pages` (the app's source never goes to Pages):
       ```
       cd site && git init -b gh-pages && git add -A && git commit -m "Cal site"
       git remote add origin https://github.com/LAF-labs/cal.git && git push -u origin gh-pages
       ```
5. [ ] Repo › **Settings › Pages** › Source **Deploy from a branch** › Branch `gh-pages`, folder `/ (root)` ›
       Save. Wait 1–2 minutes for the first deploy (Actions tab shows it).
6. [ ] Same page: **Enforce HTTPS** ticked (it is by default for `github.io`).
7. [ ] Verify, from a Mac:
       `for p in "" support/ privacy/; do curl -sI "https://laf-labs.github.io/cal/$p" | head -1; done`
       → three `HTTP/2 200`. And the certificate is GitHub's:
       `curl -svo /dev/null https://laf-labs.github.io/cal/ 2>&1 | grep -i "subject:"` → `*.github.io`.
8. [ ] Open all three on an iPhone in light and dark mode, and tap Settings › Help / Privacy in a current build.
9. [ ] Paste the three URLs into App Store Connect (store-listing.md, App Information › Privacy Policy URL).

A custom domain later needs a valid HTTPS certificate for that domain (QA R-1 found the old domain serving
another host's certificate); then change `SettingsLinks.siteRoot` and rebuild.

## F. App Store Connect (appstoreconnect.apple.com)

1. [ ] Apps › **+ › New App**: iOS, name from `store-listing.md`, primary language English (U.S.), bundle ID
       `com.laflabs.cal`, SKU e.g. `cal-ios-1`, full access.
2. [ ] App Information: subtitle, category Productivity / Lifestyle, **Privacy Policy URL**, age rating
       (all None → 4+, `app-review-answers.md` §2), content rights (no third-party content).
       Add **Korean** localization and paste the Korean name/subtitle. Then add the other store localizations
       (en-GB, ja, zh-Hans, zh-Hant, es-MX, es-ES, fr, de, pt-BR, it) from `docs/appstore/listings/<locale>.md`.
3. [ ] Pricing and Availability: Free, all territories you want.
4. [ ] **App Privacy**: owner's call (2026-12-14) is to list **coarse location (weather)**: Location ›
       Coarse Location, used for App Functionality, not linked to the user, not used for tracking
       (`app-review-answers.md` §1, matching `App/PrivacyInfo.xcprivacy`). Enter it, then publish.
   - [x] **Privacy policy** (`site/privacy/index.html`, EN + KO) says Cal uses **coarse location (weather)**:
         asked only from the Today button or Settings › Weather, only while the app is open, rounded to about
         1 km, sent to Apple WeatherKit for the forecast, never stored, not linked to identity (2026-12-14).
5. [ ] 1.0 page, every localization: promotional text, description, keywords, support URL, marketing URL
       (optional), copyright, screenshots (below).
6. [ ] App Review Information: no sign-in required; paste the notes from `app-review-answers.md` §4;
       your contact details.
7. [ ] Version release: "Manually release" is safest for a first launch.

## G. Screenshots

**One command** (after the last UI changes land): `tools/appstore-shots/release.sh` → 12 locales × 6.9"/6.3" in
each locale's own app UI, plus `docs/appstore/metadata/` (fastlane deliver). Then the owner runs
`tools/appstore-shots/upload.sh` (dry run) and `upload.sh --go` / `--privacy`. Fill in the copyright name first.

Apple's spec page (checked 2026-12-14, market-research.md §1.1) now lists one required iPhone class:
**Dynamic Island, medium — 1206 × 2622** (6.3"). Upload both **6.9" 1320 × 2868** and **6.3" 1206 × 2622**
sets and confirm in App Store Connect that every iPhone slot shows as filled. 6.5" (1284 × 2778) is optional.
1–10 per language; no alpha channel; the first two frames must sell the app on their own.

- One command: `tools/appstore-shots/make.sh --capture --sizes "6.9 6.3"` (see `tools/appstore-shots/README.md`).
  `capture.sh` builds, then per size creates one headless simulator (17 Pro Max / 17 Pro / 14 Plus), pins
  9:41 and Fri 12 Mar 2027 09:41 app time on sample data, runs `UITests/AppStoreShots.swift` in English and
  Korean, checks sizes and deletes the simulator. `frames.py` adds each locale's captions
  (`listings/<locale>.md` › Screenshot captions). Upload `docs/appstore/screenshots/framed/<locale>/<size>in/`.
- Each store locale uses captures of the app in its own language and region (`tools/appstore-shots/locales.py`);
  capture them once the app's translations land (`make.sh --capture --locales all`).
- Raw captures: `docs/appstore/screenshots/<locale>/<size>in/` — 01 Today, 02 Calendar, 03 Tasks,
  04 editor with the time wheel, 05 icon sheet (dark), 06 Today (light).

## H. Archive, upload, TestFlight

1. [ ] Bump `CURRENT_PROJECT_VERSION` in `project.yml` for every upload (1, 2, 3…); `MARKETING_VERSION` stays
       `1.0` until release. `xcodegen`.
2. [ ] Xcode › scheme **Cal**, destination **Any iOS Device (arm64)** › Product › **Archive** (Release).
3. [ ] Organizer › Distribute App › **App Store Connect** › Upload (automatic signing). Xcode switches
       `aps-environment` to production and CloudKit to the Production environment for this build.
4. [ ] Wait for processing (email). Encryption question is answered by `ITSAppUsesNonExemptEncryption = NO`.
5. [ ] **TestFlight**: internal testing with your own Apple Account first. On a device: fresh install,
       onboarding, add items, iCloud sync between two devices (Production schema!), calendar permission,
       an alert firing, Delete all data. Then optionally an external group (needs a short Beta App Review).
6. [x] On the 1.0 page, select the build, **Add for Review**, Submit. (Submitted 2026-12-15; content rights: no third-party content; manual release.)

## I. After approval

- [ ] Release manually; check the live product page (both languages, privacy label "Data Not Linked to You: Location").
- [ ] Keep the privacy manifest true: if a later version adds any SDK, network call or required-reason API
      (file timestamps, disk space, boot time, keyboards), update `App/PrivacyInfo.xcprivacy` and App Privacy
      before submitting. Quick re-scan from the repo root:
      `grep -rnE "UserDefaults|AppStorage|creationDate|modificationDate|systemUptime|volumeAvailableCapacity|activeInputModes" App Packages/CalKit/Sources`

## Fonts (Pretendard) — bundled

Pretendard (variable, SIL OFL 1.1, official release v1.3.9) is bundled in `Packages/CalKit/Sources/CalDesign/Resources/Fonts/`
with `OFL.txt` (source and checksums in `FONTS.md` there). 6.7 MB. It covers Latin, all Hangul syllables and
digits, so English and Korean both render in it (it replaced Wix Madefor on 2026-12-14). Nothing to do for submission: fonts are not a required-reason API and don't affect the
privacy answers. Keep the Licenses page credit (Settings › Licenses) and its OFL text.

## 1.0.1 (week strip swipe, no jump to month)

- [x] Version bumped to 1.0.1 (2); build uploaded 2026-12-15.
- [x] What's New text: `docs/appstore/metadata/*/release_notes.txt` (12 locales).
- [x] 2026-12-15: 1.0 removed from review; the same version renamed 1.0.1 with build 2, plus app previews, header/search art and iPhone Duo shots (12 locales); resubmitted (Waiting for Review). 1.0.1 is the first public release, so What's New notes are unused this time.
