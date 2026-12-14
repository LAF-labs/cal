# App Store Connect — App Privacy, age rating, export compliance, review notes (v1.0)

Everything below was checked against the code on 2026-12-08 (App/, Packages/CalKit/Sources). If a later
build adds a network call, an SDK or a new permission, redo the App Privacy section first.

---

## 1. App Privacy (App Store Connect › App Privacy)

**Answer (owner's call, 2026-12-14): "Yes, we collect data" → one type only: Location › Coarse Location.**

| Question | Answer |
|---|---|
| Data type | **Location › Coarse Location** (approximate location for the weather) |
| Purpose | **App Functionality** only (the day's weather in Today's headline) |
| Linked to the user's identity? | **No** |
| Used for tracking? | **No** |

In words: **coarse location, used only for the weather, not stored and not linked to identity.** Cal asks
for it only from Today's one-time "See weather here" button or Settings › Weather › Allow now (never on
launch); it's rounded to ~1 km and sent only to Apple WeatherKit; Cal never stores it (only the forecast is
cached). Every other data type: not collected. The product page then shows **Data Not Linked to You:
Location**. `App/PrivacyInfo.xcprivacy` declares the same (`NSPrivacyCollectedDataTypeCoarseLocation`,
linked false, tracking false, App Functionality).

The rest of this section explains why nothing else counts as collection.

Apple's definition: data is *collected* when it is transmitted off the device in a way that lets the
developer and/or a third party access it for longer than needed to service the request in real time.
Cal has no server, no analytics, no crash reporter, no ads and no third-party SDKs. What it stores, and why
none of it counts as collection:

| Data | Where it lives | Developer can access? | Collected? |
|---|---|---|---|
| Events, tasks, categories | SwiftData on device; synced through the user's **private** CloudKit database (`iCloud.com.laflabs.cal`) | No — the private database belongs to the user's Apple Account; the developer can't read it | No |
| Preferences, the name typed at onboarding | UserDefaults on device + the user's iCloud key-value store | No | No |
| Other calendars (EventKit) | Read and written on device through EventKit; changes sync through whichever account owns that calendar | No | No |
| Sign in with Apple | Stable user identifier kept in the device Keychain (this device only); first name, if shared, used only for the greeting. Email is not requested (`requestedScopes = [.fullName]`) | No — nothing is sent anywhere | No |
| Alerts | Local notifications scheduled on device | — | No |
| Location (Today's weather, added 2026-12-14) | When-In-Use, approximate by default (`NSLocationDefaultAccuracyReduced`), asked only from the Today button or Settings › Weather. One fix while Today is open, rounded to 0.01° (~1 km) and sent only to Apple's **WeatherKit** to get the daily forecast. The coordinates are never stored; only the forecast (no location) is cached in UserDefaults | No — no developer server; WeatherKit is an Apple framework | Declared as **Coarse Location** (conservative; see below) |
| Crash logs | Only Apple's own opt-in diagnostics (shared with developers by the user's choice, through Apple) — not something the app collects | — | Not declared (Apple's guidance) |

**Location and WeatherKit — strictly not "collected", declared anyway** (researched 2026-12-14; the owner
chose to declare it):
- Apple's App Privacy page defines *collect* as transmitting data off the device so that **you and/or your
  third-party partners** can access it longer than needed to service the request in real time
  (https://developer.apple.com/app-store/app-privacy-details/). Cal has no server, and "third-party
  partners" there means SDKs and vendors whose code the app adds; Cal adds none.
- The same page's additional guidance: "You are not responsible for disclosing data collected by Apple."
  WeatherKit is an Apple framework; the disclosure duty applies only to data *you* collect from Apple
  frameworks (Cal collects nothing back).
- WeatherKit's own statement (https://developer.apple.com/weatherkit/get-started/): location is used
  "only to provide weather forecasts" and is "never tracked between requests".
- So "Data Not Collected" would be defensible, but the owner chose to over-disclose (2026-12-14):
  Location › **Coarse Location**, purpose **App Functionality**, **not linked** to the user, **not used
  for tracking**; the same entry is in `PrivacyInfo.xcprivacy` (`NSPrivacyCollectedDataTypeCoarseLocation`,
  linked false, tracking false, purpose `NSPrivacyCollectedDataTypePurposeAppFunctionality`).
- The privacy policy page (`site/privacy/`, EN + KO) says this: approximate location, only for the weather,
  rounded to ~1 km, sent only to WeatherKit, never stored, not linked to identity (done 2026-12-14).

**Tracking**: none. `NSPrivacyTracking = false`, no tracking domains, no IDFA, no App Tracking
Transparency prompt.

**Privacy manifest** (`App/PrivacyInfo.xcprivacy`): one collected data type (Coarse Location, not linked,
not tracking, App Functionality); one required-reason API:
`NSPrivacyAccessedAPICategoryUserDefaults` with reason **CA92.1** (read/write data only accessible to the
app itself). The scan found no file-timestamp, system-boot-time, disk-space or active-keyboard APIs.
`FileManager.ubiquityIdentityToken`, Keychain (`SecItem*`), `NSUbiquitousKeyValueStore`, EventKit,
UserNotifications and AuthenticationServices are not required-reason APIs. CoreLocation and WeatherKit
(2026-12-14) are not required-reason APIs either; the forecast cache uses UserDefaults (CA92.1, already
declared).

**Privacy Policy URL**: `https://laf-labs.github.io/cal/privacy/` (`site/privacy/index.html` on GitHub Pages).

---

## 2. Age rating (App Store Connect › App Information › Age Rating)

Answer **None / No** to every question. Expected result: **4+**.

| Question group | Answer | Why |
|---|---|---|
| Violence (cartoon, realistic, prolonged, graphic) | None | Calendar and tasks only |
| Sexual content or nudity, profanity or crude humour | None | — |
| Horror / fear themes, mature or suggestive themes | None | — |
| Alcohol, tobacco, drugs; simulated gambling; contests | None | — |
| Medical or treatment information | None | The "health" category is a color label, not health content |
| Unrestricted web access | No | Settings opens two of the developer's own pages (help, privacy) in Safari; there is no in-app browser |
| User-generated content shared with others / messaging or chat | No | Nothing the user types leaves their own devices and iCloud |
| Advertising | No | — |
| Parental controls / age assurance | No / Not applicable | — |
| Made for Kids | No | General audience; not directed at children |

---

## 3. Export compliance

`ITSAppUsesNonExemptEncryption = NO` is in `Info.plist`, so App Store Connect won't ask per build.

If asked anyway: **"Does your app use encryption?" → Yes, only exempt encryption** (or "None of the
algorithms mentioned above"). Cal uses only encryption built into Apple's operating system: HTTPS/TLS
inside CloudKit, the Keychain and data protection. It implements no cryptography of its own and calls
no crypto APIs. That qualifies for the exemption in Category 5 Part 2 (mass-market / OS-provided
encryption); no CCATS, no year-end self-classification report and no French declaration are needed.

---

## 4. App Review notes (App Store Connect › App Review Information › Notes)

Sign-in required: **No** (leave the demo account fields empty).

Paste:

```
Cal is a calendar and to-do app. No account or sign-in is needed to review it.

FIRST LAUNCH
1. Type any name (or tap Skip) and tap Continue.
2. "Sign in, if you like." — Sign in with Apple is optional. Tap "Not now" to continue without it.
   (If you do sign in, Cal keeps only Apple's user identifier and first name on the device for the
   greeting. We have no server, and no account is created anywhere.)
3. Tap "Start planning". No permission is requested during onboarding.

TRY IT
- Tap + to add an event or a task. The same sheet edits it: tap the title to type, tap the time or
  date to change it.
- Tasks tab: swipe a task left to move it to tomorrow, swipe right to complete it.
- Calendar tab: tap a day to see its agenda; tap the month title to jump to another month or year.

PERMISSIONS (each is requested only when used)
- Calendars (EventKit, full access): Settings (gear on Today) › Calendars › turn on. Events from the
  device's other calendars then appear in Today and Calendar; events in writable calendars can be
  edited, and new events can be saved to a chosen calendar.
- Notifications: requested the first time you save an event or task with an alert, or when you turn
  on Settings › Notifications (one switch, on by default, for all of Cal's notifications). Alerts and
  the daily 7:30 morning summary (part of that switch, no setting of its own) are local
  notifications, scheduled only once notifications are allowed; turning the switch off removes them.
- Location (When In Use, approximate): never requested on launch. Requested only when you tap
  "See weather here" under Today's headline (shown once, until the prompt is answered) or "Allow now"
  in Settings › Weather, only to show the day's weather at the top of Today (Apple WeatherKit). The
  location is sent only to WeatherKit and is never stored. If you decline, Today shows a short schedule
  line instead and never asks again; everything else works. Settings › Weather can turn the weather off.
  Weather data: Apple Weather mark and the legal attribution link are at the bottom of Today.

ICLOUD
Data is stored on the device and synced through the user's own private iCloud (CloudKit private
database) when the device is signed in to iCloud. Without iCloud everything works locally; Settings ›
iCloud sync shows the status. The developer cannot access this data.

DELETE ACCOUNT
Settings › Delete account (hold the button for 2 seconds) erases all events, tasks, categories and the
name from the device and from the user's iCloud (right away, or the next time iCloud is reachable),
forgets the Sign in with Apple link, and returns to the welcome screen. Events in the user's other
calendars (EventKit) are not touched — they belong to those calendars.

No ads, no analytics, no tracking, no in-app purchases, no third-party SDKs.
```

**WeatherKit attribution** (required by Apple for any app that shows WeatherKit data): Today shows the
Apple Weather mark (WeatherKit's `combinedMarkLightURL` / `combinedMarkDarkURL`, text " Weather" until the
image loads) and a "Weather data sources / 날씨 데이터 출처" link to `legalPageURL`, under the last card,
whenever the headline shows weather. Apple gives no minimum size; they ask to display it clearly.

Contact information: the owner's name, phone and email (required by App Store Connect, not shown publicly).

---

## 5. Known review risks (read before submitting)

1. **Sign in with Apple without a server.** Guideline 5.1.1(v) asks apps that offer account creation
   to offer deletion, and Apple's SIWA guidance asks apps to revoke the user's token with the REST API
   on deletion. Cal has no server, so it cannot revoke; it deletes the local link and all data, and the
   review note above says plainly that no account is created anywhere. If review pushes back, the two
   ways out are (a) drop Sign in with Apple for v1 — it links nothing today — or (b) add a tiny
   revocation endpoint (needs a server, which the product rules out). Option (a) is the low-risk one.

   *Assessment (QA R-6, 2026-12-08): revocation can't be done safely without a server.*
   - `POST https://appleid.apple.com/auth/revoke` needs a `client_secret`: a JWT signed with the
     team's Sign in with Apple private key (.p8). Shipping that key inside the app would let anyone
     sign requests as the team, so it isn't an option. It also needs a refresh or access token, which
     only the code-exchange call (`/auth/token`, same secret) returns. Cal never exchanges the
     `authorizationCode`, so it holds no token to revoke.
   - What v1 does instead, all on device:
     - Delete account forgets the Apple user id and erases the data (local and iCloud).
     - At launch and on every activation, Cal checks the credential state with
       `ASAuthorizationAppleIDProvider.getCredentialState` and on `credentialRevokedNotification`;
       a revoked or missing link is forgotten.
     - New (R-6 fix): a fresh install drops any Apple link left in the Keychain by a previous
       install (`KeychainAccountStorage`, install marker in UserDefaults), so a reinstall no longer
       shows "Signed in with Apple" for a deleted app.
   - The user can also stop using Apple ID with Cal in iOS Settings › Apple Account › Sign in with
     Apple, which revokes it on Apple's side. Point there in the review note if asked.
   - Recommendation unchanged: keep SIWA only if the owner wants it for v1 (decided 2026-12-07);
     otherwise option (a).
2. **Guideline 4.2 (minimum functionality)** — not expected to bite: Cal is a full calendar + tasks app.
3. **Location prompt (2026-12-14).** Never shown by itself: only after the user taps "See weather here"
   on Today (with the note "Uses only your approximate location, never saved.") or "Allow now" in
   Settings › Weather. The purpose string repeats why. Declining is handled (schedule line instead, no
   second ask; Settings › Weather links to iOS Settings). Not expected to bite (guideline 5.1.1).
4. **Fonts** — Pretendard is bundled under SIL OFL 1.1 (redistribution in apps allowed); Settings ›
   Licenses credits it and shows the license text. No issue expected.
