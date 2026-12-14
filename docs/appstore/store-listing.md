# App Store Connect — store listing (v1.0)

> **2026-12-14: the per-locale copy now lives in `listings/<locale>.md`** (en-US master, en-GB, ko, ja, zh-Hans,
> zh-Hant, es-MX, es-ES, fr, de, pt-BR, it; checked by `tools/appstore-shots/check_listings.py`). This file keeps
> the store-wide fields (category, price, URLs, copyright, name fallbacks); its EN/KO copy below is the older draft.

Paste into App Store Connect › App Information and › 1.0 Prepare for Submission. English (U.S.) is the
primary language; add **Korean** as a second localization. Limits checked: name/subtitle in characters,
keywords in UTF-8 bytes (Korean is 3 bytes per syllable).

| Field | Limit | English | Korean |
|---|---|---|---|
| Name | 30 chars | `Cal — Calendar & Tasks` (22) | `Cal — 캘린더와 할 일` (14) |
| Subtitle | 30 chars | `Your day, in one calm view` (26) | `오늘 하루를 한눈에, 차분하게` (16) |
| Keywords | 100 bytes | 96 bytes (below) | 87 bytes (below) |

The name must be unique on the store. If `Cal — Calendar & Tasks` is taken, fall back in this order:
`Cal: Calendar & Tasks`, `Cal — Day Planner`, `Cal by LAF`. The Home Screen name stays "Cal"
(`CFBundleDisplayName`) whatever the store name is.

Category: **Productivity** (primary), **Lifestyle** (secondary). Price: Free. No in-app purchases.

---

## English (U.S.)

**Promotional text** (170 chars max; can change without a new build)

> A calm calendar and to-do list in one. See your day as a sentence, plan with a tap, and keep everything in your own iCloud. No ads, no tracking, no account needed.

**Description**

```
Cal puts your events and tasks in one quiet place, so you can see your day at a glance and get on with it.

YOUR DAY, IN A SENTENCE
Today opens with one short sentence — "You have 3 events and 2 tasks today." — and a timeline you can read in a second. Small colored beads show your categories, so a busy afternoon looks busy.

ONE SHEET FOR EVERYTHING
Tap + to add an event or a task. The same sheet is where you edit: type the title in place, tap the time to change it, pick a category. Cal suggests an icon from the title as you type.

A MONTH THAT MAKES SENSE
The calendar shows each day's plans as beads, with the agenda for the selected day right underneath. Jump to any month or year in two taps.

TASKS THAT KEEP UP
Swipe a task to tomorrow, or all the way to done. Late tasks wait at the top of Today until you move them. Keep "someday" tasks without a date.

YOUR OTHER CALENDARS, TOO
Turn on calendar access to show events from your other calendars — iCloud, Google, Exchange and the rest that live on your iPhone — next to your own plans, and edit them in place. It's optional, and Cal only asks when you choose it.

GENTLE REMINDERS
Alerts for events and tasks, and a short morning summary of your day. Cal asks for notifications only when you add your first alert.

PRIVATE BY DESIGN
• No account needed. Sign in with Apple is optional.
• Your plans live on your iPhone and sync through your own private iCloud.
• No ads, no analytics, no tracking. Weather uses your approximate location only if you allow it, and it isn't stored.
• Delete everything from Settings at any time.

Light and dark appearance. English and Korean.
```

**Keywords** (96 bytes — words already in the name/subtitle are left out on purpose)

```
planner,todo,to-do,agenda,schedule,reminder,day,week,month,organizer,minimal,simple,icloud,event
```

**What's New in This Version**

```
Hello! This is the first version of Cal.
```

**Support URL**: `https://laf-labs.github.io/cal/support/` · **Marketing URL** (optional):
`https://laf-labs.github.io/cal/` · **Privacy Policy URL**: `https://laf-labs.github.io/cal/privacy/`
(the `site/` folder on GitHub Pages; the same links Settings opens, `SettingsLinks` in CalEngine).

**Copyright**: `2026 LEGAL_NAME`

---

## Korean (한국어)

**프로모션 텍스트**

> 캘린더와 할 일을 한곳에서, 차분하게. 하루를 한 문장으로 보고, 탭 한 번으로 계획하세요. 모든 데이터는 내 iCloud에만. 광고도, 추적도, 가입도 없어요.

**설명**

```
Cal은 일정과 할 일을 조용한 한 화면에 모아, 하루를 한눈에 보고 바로 시작할 수 있게 해 줘요.

하루를 한 문장으로
오늘 화면은 하루를 짧은 한 문장으로 알려 줘요. 일정이 몇 개, 남은 할 일이 몇 개인지. 아래 타임라인은 1초면 읽혀요. 카테고리 색 구슬이 있어서 바쁜 오후는 바빠 보여요.

모든 걸 한 장의 시트에서
+를 눌러 일정이나 할 일을 추가하세요. 수정도 같은 시트에서 해요. 제목은 그 자리에서 입력하고, 시간은 눌러서 바꾸고, 카테고리를 고르면 끝. 제목을 입력하면 어울리는 아이콘을 골라 줘요.

한눈에 들어오는 한 달
캘린더에서는 날마다의 계획이 구슬로 보이고, 선택한 날의 일정이 바로 아래에 나와요. 원하는 달이나 해로 두 번 만에 이동할 수 있어요.

밀리지 않는 할 일
할 일을 밀어서 내일로 미루거나, 끝까지 밀어 완료하세요. 지난 할 일은 옮길 때까지 오늘 화면 위쪽에서 기다려요. 날짜 없는 '언젠가' 할 일도 둘 수 있어요.

다른 캘린더도 함께
캘린더 접근을 켜면 iPhone에 있는 iCloud, Google, Exchange 등 다른 캘린더의 일정을 내 계획 옆에 보여 주고, 그 자리에서 수정할 수 있어요. 선택 사항이며, 직접 켤 때만 물어봐요.

부드러운 알림
일정과 할 일 알림, 그리고 매일 아침 하루 요약. 알림 권한은 첫 알림을 추가할 때만 물어봐요.

처음부터 개인정보 보호
• 가입이 필요 없어요. Apple로 로그인은 선택이에요.
• 계획은 iPhone에 저장되고, 내 iCloud 개인 저장공간으로만 동기화돼요.
• 광고, 분석, 추적이 없어요. 날씨는 허용할 때만 대략적인 위치를 쓰고, 저장하지 않아요.
• 설정에서 언제든 모두 삭제할 수 있어요.

라이트·다크 모드, 한국어와 영어 지원.
```

**키워드** (87바이트 — 이름·부제에 있는 단어는 뺐어요)

```
일정,플래너,할일,투두,다이어리,스케줄,알림,달력,일정관리,주간
```

**이번 버전의 새로운 기능**

```
안녕하세요! Cal의 첫 버전이에요.
```

---

## Screenshot captions (proposal — no marketing frames yet)

Raw shots: `docs/appstore/screenshots/<en-US|ko>/<6.9in|6.5in>/`, made by
`tools/appstore-shots/capture.sh`. These lines are for the frames we add later, one per shot.
Keep each to ≤ 2 short lines at frame size.

| # | Shot | English | 한국어 |
|---|------|---------|--------|
| 1 | Today (dark) | Your day, at a glance | 오늘 할 일과 일정을 한눈에 |
| 2 | Calendar | Every month, color-coded | 색으로 구분되는 한 달 |
| 3 | Tasks | Tasks that know their day | 날짜가 있는 할 일, 언젠가 할 일까지 |
| 4 | Editor + time wheel | Set the time in one swipe | 한 번 쓸어서 시간 설정 |
| 5 | Icon sheet | An icon for everything | 일정마다 어울리는 아이콘 |
| 6 | Today (light) | Light or dark, always calm | 라이트도 다크도, 언제나 차분하게 |

Alternates: 1 EN "Plans and tasks, together" / KO "일정과 할 일을 한곳에";
3 EN "Today, tomorrow, someday" / KO "오늘, 내일, 언젠가".

---

## Before pasting

- Re-check every claim against the build you upload (e.g. "edit them in place" needs a writable
  EventKit calendar; "Jump to any month or year" = the month picker; "morning summary" = the
  daily 7:30 notification, part of Settings › Notifications; "asks only when you add your first alert" also
  covers turning that switch on, which the user does). Remove a line rather than ship a claim the build doesn't keep.
- Screenshots: run `tools/appstore-shots/capture.sh` (see `CHECKLIST.md` § Screenshots); captions above.
