# Cal: App Store market research (snapshot 2026-12-14)

Scope: the listing rules that bind us, what converts for calendar/planner/to-do apps in 12 markets, icon conventions, and keywords for 11 locales.
Evidence tags: **[A]** Apple primary source · **[CH]** Apple Productivity chart RSS feed, pulled 2026-12-13 (source 14) · **[AC]** Apple's App Store search autocomplete, queried 2026-12-14 (source 15) · **[CT]** a competitor's title or subtitle on apps.apple.com · **[ASO]** an ASO vendor blog · **[INF]** inferred, not verified.

---

## 1. App Store rules that bind the listing

### 1.1 Screenshots [A: 1]
- **The rule changed.** Apple's current page lists one iPhone requirement: "At least one screenshot for iPhone with **Dynamic Island (medium display)**." Many 2026 guides still say 6.9" is the required size. They are out of date.
- Sizes Apple accepts:

| Apple section | Devices | Portrait (landscape is the reverse) | Fallback if missing |
|---|---|---|---|
| Dynamic Island, large ("6.9"") | 18/17/16 Pro Max, Air, 16/15 Plus | **1320×2868**, 1290×2796, 1260×2736 | scaled from Face ID large |
| Face ID, large ("6.5"") | 14 Plus, 11–13 Pro Max, XR, XS Max | 1284×2778, 1242×2688 | scaled from Dynamic Island large. **Required** if there is no Dynamic Island large set |
| **Dynamic Island, medium ("6.1/6.3"")** | 18 Pro, 17, 17 Pro, 16, 15, 14 Pro | **1206×2622**, 1179×2556 | scaled from Face ID large |
| Face ID medium, Home-button sizes | older | 1170×2532, 1242×2208, 750×1334 … | scaled down the chain |

- "If your app's user interface is consistent across multiple device sizes and localizations, you only need to provide screenshots for the highest required resolution. App Store Connect automatically scales them down."
- **Ambiguity:** on Apple's page the medium class scales from *Face ID large*, not from *Dynamic Island large*. A 6.9" set on its own may therefore not clearly satisfy the medium requirement. Apple's forum has open questions about this (source 3). **Safe plan: upload 1320×2868 (6.9") *and* 1206×2622 (6.3") sets.** App Store Connect shows which slots are filled, so check it before submitting.
- Count: 1–10 per device size per localization. Formats: `.jpeg`, `.jpg`, `.png`. "Images can't include alpha channels or transparencies." Export flattened PNGs or JPEGs with no alpha.
- iPhone Duo (new): "Starting in April 2027, screenshots will be required for any app using the iOS 27.1 SDK or later" (1398×2034 outer, 2007×2853 inner). Supplying them adds a "made for iPhone Duo" badge. This doesn't affect v1 unless we build with the 27.1 SDK.
- **App previews** [A: 2]: optional, up to 3 per device size per language. 15–30 s, ≤500 MB, H.264 `.mov/.m4v/.mp4`, ≤30 fps. Every iPhone class takes 886×1920. Default poster frame is at 5 s. Guideline 2.3.4: "previews may only use video screen captures of the app itself."

### 1.2 Text limits [A: 4, 5]
| Field | Limit | Indexed for search? |
|---|---|---|
| App name | 2–30 chars | Yes, strongest |
| Subtitle | 30 chars | Yes |
| Keywords | **100 bytes** (ASC help) / "100 characters" (search page). CJK is 3 bytes per char in UTF-8, so plan for about 33 CJK chars | Yes, hidden |
| Promotional text | 170 chars, editable without review | **No**: "promotional text doesn't affect your app's search ranking" |
| Description | 4000 chars, plain text | Not for keywords (Apple lists title, subtitle, keywords, category) |
| What's New | 4000 chars (not on v1.0) | No |

### 1.3 How keywords are indexed [A: 6; ASO: 16, 17]
- Text relevance comes from the **title, subtitle, keywords and primary category**. User behaviour also counts: downloads, ratings and reviews.
- Apple's rules: separate terms with commas and no spaces (`Property,House,Real Estate`). Spaces inside phrases are fine. Don't repeat words already in the name, subtitle or category. Plurals count as duplicates. Avoid "app" and "game", filler words ("the", "to") and special characters. Don't use competitor names or trademarks. The ASC help adds: each keyword must be >2 characters, the company name is already searchable, and "Names of other apps or companies aren't allowed."
- Within one localization, words from the name, subtitle and keywords are combined into phrases. Words are **not combined across localizations** (Appfigures, AppTweak).
- **Cross-localization:** a storefront also indexes its "additional" localizations. That gives extra keyword fields (ASO sources; Apple's table lists them as "additional supported languages" but doesn't use the word "indexed"). Apple's current table [A: 7]:

| Storefront | Default | Additional (= extra keyword slots) |
|---|---|---|
| **US** | English (US) | Arabic, zh-Hans, zh-Hant, French, **Korean**, pt-BR, Russian, **es-MX**, Vietnamese |
| UK | English (UK) | none (AppTweak 2023 listed en-AU; Apple now lists none) |
| Japan | Japanese | **English (US)** (Appfigures says en-GB; Apple's page says en-US) |
| Korea | Korean | English (UK) |
| China mainland | zh-Hans | English (UK) |
| Taiwan / Hong Kong | zh-Hant | English (UK) |
| Germany / France / Italy | de / fr / it | English (UK) |
| Spain | es-ES | Catalan, English (UK) |
| Mexico + most of LatAm (AR, CL, CO, PE …) | **es-MX** | English (UK) |
| Brazil | pt-BR | English (UK) |

  Consequences for Cal:
  - **en-GB keywords are a second field in 11 of our 12 markets.** Fill them with generic English terms ("calendar, planner, todo").
  - Our **ko** keywords are also indexed in the **US**.
  - es-MX covers all of Spanish-speaking LatAm.
  - Japan's English slot is en-US, so the US keyword field does double duty there.

### 1.4 Review guidelines that bite [A: 8]
- **2.3**: metadata, including screenshots, must "accurately reflect the app's core experience." **2.3.1(a)**: don't promote features the app lacks. Promoting "a false price" can lead to removal.
- **2.3.3**: "Screenshots should show the app in use, and not merely the title art, login page, or splash screen." Text and image overlays are allowed.
- **2.3.7**: no trademarked terms, popular app names, **pricing information** or irrelevant phrases in metadata. "Metadata such as app names, subtitles, screenshots, and previews should not include **prices**." Subtitles must not "reference other apps, or make **unverifiable product claims**." So: no "Free" or "無料" in the name, subtitle or screenshots, and no "#1" or "No.1".
  - "Free" may appear in the description. Also, "no ads" is not a price.
  - JP and KR competitors do use "No.1" with footnotes. We can't substantiate that and shouldn't copy it.
- **2.3.8**: assets must suit a 4+ rating. "For Kids"/"For Children" is reserved for the Kids category. Icons must be consistent across sizes and variants.
- **2.3.10**: no names or imagery of other platforms (no Android, no "also on Google Calendar" art).
  - "Syncs with Google Calendar" in body copy is gray. EventKit sync is accurate, but naming Google is a trademark and "other app" risk. Say "works with the calendars already on your iPhone" instead.
- **5.2.5**: don't look "confusingly similar to an existing Apple product." A white tile with a red weekday and a big date number reads like Apple Calendar, so avoid it.

### 1.5 Device frames and Apple marks [A: 9]
- If we show a device, use the **Apple-provided product bezels** (Apple Design Resources) of the **latest generation**, "as is": no tilt, crop, shadow, reflection, or elements breaking out of the screen. Copy and badges go **beside** the device, not on top of it. Minimum 200 px tall on screen. Show the real app UI, a full status bar and fictional data. No 3D renders or home-made iPhone illustrations.
- Write "iPhone" with a lowercase i. Never translate "App Store". Never write "iPhone app name". Use "Cal for iPhone".
- Full-bleed UI with no bezel avoids all of the device rules. This is the safer default for v1.

### 1.6 App icon [A: 10; forum: 11]
- iOS/iPadOS canvas is 1024×1024, masked to a rounded square. Keep key content centred. Colour spaces: sRGB, Gray Gamma 2.2, Display P3.
- Users can choose **default, dark, clear and tinted** appearances. "Keep your icon's core visual features the same" across variants. The system generates any variants you don't supply. Alternate icons need their own dark, clear and tinted variants.
- **Liquid Glass layers:** a background layer plus one or more foreground layers. The system adds specular highlights, refraction and translucency to "large, simple shapes", but not to text or thin lines. Build the icon in **Icon Composer** (Apple recommends the `.icon` format). A flat bitmap gets auto-segmented into two layers.
- HIG don'ts: no text unless it's the brand ("doesn't support accessibility or localization"), no photos, no replicas of UI or screenshots, no Apple hardware, no baked-in shadows, blurs or bevels.
- **Store icon:** must be opaque, with no alpha. Upload validation rejects transparency. Developer-forum threads report this clashes with Icon Composer exports in Xcode 26 (forum, not official docs).

### 1.7 Product Page Optimization / Custom Product Pages [A: 12, 13]
- **PPO**: A/B test the **icon, screenshots and previews**. Up to 3 treatments against the original, one test at a time, up to 90 days. Alternate icons must be in the shipped binary. New treatment metadata needs review.
- **CPP**: up to **70** extra pages, each with its own screenshots, previews and promotional text (not the icon). CPPs can be **assigned keywords** so a page appears in search for those terms. That's useful later, for example a "to-do" page against a "calendar" page.

### 1.8 China mainland gate [A: 18]
- MIIT "requires that some apps possess a valid ICP Filing Number." The number and metadata must match the MIIT filing. Forum reports say even offline apps have been blocked or removed without one (unverified; Apple doesn't define "some apps").
- **Decide before launch:** either do the filing, or leave China mainland out of v1 distribution.

---

## 2. What converts, per market

Chart positions are from Apple's Productivity **Top Free** / **Top Grossing** RSS, pulled 2026-12-13 [CH]. Screenshot notes come from first screenshots I looked at for 28 competitor listings.

| Market | Calendar/planner/to-do leaders in Productivity (Top Free rank) | First-screenshot style seen | Copy tone seen |
|---|---|---|---|
| **US** | Google Calendar #23, Notion #52, Saturn #81, TimeTree #98, Google Tasks #99. Grossing: Todoist, TickTick, Cozi | One short benefit headline on top + device. Laurels and awards (Apple Design Award, Editors' Choice, Forbes). Clean, lots of white, some pastel | Benefit-led and punchy: "Give your calendar Superpowers", "Never forget anything" |
| **UK** | Google Cal #26, TimeTree #33, Readdle Calendars #77, Structured #86, Todoist #97 | Same as US. UK spelling ("Organised", "Organiser") in titles | British spelling matters. Tone as US |
| **JP** | **TimeTree #8**, Google #9, LINEカレンダー #15, シンプルカレンダー #18, Lifebear #48, TickTick #91. Grossing: Jorte, Lifebear | **Densest market.** Huge "No.1" with crowns, download counts ("2000万ダウンロード突破", "ユーザー数7500万突破"), pill badges, saturated red, blue and green. Several claims per frame | Casual and exclamatory in subtitles: 「シンプルが1番使いやすい！」「カレンダーを家族やカップルとシェア！」. Friendly plain style, not stiff keigo. Body copy uses です/ます |
| **KR** | **Naver Calendar #7**, Google #13, AnySchedule #22, minical #25, TimeTree #27, todo mate #36, Planit #56, Simple Calendar #78 | Two camps. (a) Clean Korean headline + device (Naver, minical). (b) "No.1" + download badge ("다운로드 400만 돌파", "No.1 오늘의 할 일 앱") with a paragraph of copy. Dark-mode screenshots show up (AnySchedule) | Short noun phrases: 「함께 쓰는 캘린더」「간단하고 사용하기 편한 캘린더」. 해요체 in body copy |
| **CN** | Days Matter 倒数日 #6, 番茄ToDo #37, 小日常 #67, **滴答清单 #87**. Grossing: 滴答清单 #26, 指尖时光, 择日黄历通 (almanac) | Bold Chinese headline (「极致全能的效率助手」「月视图日历」), **App Store editorial laurels** (编辑推荐/每日精选), bright orange or blue backgrounds. Almanac apps use red and gold traditional styling | Efficiency and self-discipline framing (效率, 自律, 专注, 告别拖延) |
| **TW / HK** | TW: Google 日曆 #16, Days Matter #22, TimeTree #27, MyRoutine #38, minical #64, 簡單日曆 #76. HK: Google #18, TimeTree #58, 簡單日曆 #89. HK grossing: Fantastical #89 | Big Traditional-Chinese headline + download badges ("400萬下載突破", "1500萬下載") | Calendar = **行事曆** (Google uses 日曆). Plan = 行程. Shared = 共用. Simple = 簡單/簡潔好用 |
| **DE** | Google "Kalender: Terminplaner" #22, TimeTree #35, FamilyWall #62, Structured #71, Todoist #89. Grossing: Readdle, TickTick, **Fantastical #86**, FAMANICE | Factual feature lists (Readdle: "Planer · Erinnerungen · Aufgabenliste · Kalender"). Structured: award laurels + Forbes quote | Mixed: Structured uses **du** ("Dein Plan für jeden Tag"). Google and Readdle avoid direct address ("Gut organisiert durch den Tag", "Nie etwas vergessen") |
| **FR** | Google Agenda #19, Notion #34, TimeTree #39, Structured #56, Readdle Calendars #91. Grossing: Week Calendar | Same layouts as DE | **vous** ("Votre planning au quotidien", "Organisez-vous"). Readdle uses the infinitive ("Ne rien oublier") |
| **ES** | Google #16, Shifter (shift calendar) #45, TimeTree #61, Readdle #71, Structured #76 | Western style | **tú** is the norm in subtitles ("haz más y mejor") |
| **MX / LatAm** | Google #21, TimeTree #81, Tiimo #89 (thin calendar presence) | Western, warm illustration (Tiimo) | **tú** ("Tu planificador de tareas", "Organiza y programa fácilmente") |
| **BR** | Google Agenda #13, "Minha Agenda pra profissionais" #78, Tiimo #89. Grossing is led by **salon/booking agendas** | Mixed | Imperative and informal **você** ("Organize-se", "Planeje-se") |
| **IT** | Google #11, Readdle #69, FamilyWall #83, TimeTree #89, Structured #98 | Western | Informal **tu** imperative ("organizzati", "Pianifica con facilità") |

Takeaways:
- **Google Calendar is top-30 everywhere except JP and KR.** In JP, TimeTree leads. In KR, Naver Calendar leads.
- **Sharing and family** (TimeTree, LINE, FamilyWall, FAMANICE, ienon) is the biggest non-Google theme. Cal must not imply shared or family calendars unless iCloud/EventKit sharing actually works in-app (**check**).
- Award laurels and download counts are the main social proof. Cal has neither at launch. Use a privacy fact ("No ads · No tracking") as the proof slot instead.

**Privacy as a selling point:**
- **DE:** strong evidence. Bitkom (Jan 2024): 77% of German internet users feel their online data is unsafe. 65% trust German providers, 32% US providers and 3% Chinese ones [19].
- **FR:** plausibly similar [INF].
- **Elsewhere:** in JP, KR, CN and TW, no competitor's first screenshots lead with privacy [INF from sample]. Use it as a secondary line there.

### 2.1 Local calendar expectations (and what Cal must not promise)
Week start and clock come from Unicode CLDR [20]. Competitor evidence comes from their apps.apple.com descriptions.

| Market | CLDR week start / clock | Features competitors advertise | Cal status |
|---|---|---|---|
| US | Sun / 12h | widgets, sharing | ok (check Sunday start in en-US) |
| UK | **Mon** / 24h | — | **check** Monday start + 24h |
| JP | Sun / 24h | **六曜 (rokuyō)** (Simple Calendar, Jorte, Lifebear, LINE all list it), **祝日** holidays, **和暦** era years (Jorte, Lifebear, LINE), 週番号. Autocomplete includes "かれんだー 無料六曜" | **lacks** rokuyō and era years. Holidays only via a subscribed iOS holiday calendar (**check**) |
| KR | Sun / **12h** | **음력** lunar dates (every KR leader lists it; Naver: lunar anniversaries), **공휴일** highlighting, **D-day** counters (todo mate, minical, AnySchedule) | **lacks** lunar. D-day **check**. Sun + 12h matches KO ✔ |
| CN | **Mon** / 24h | 农历, 节气, 法定节假日 (指尖时光), 黄历/万年历 (a separate almanac niche) | **lacks** lunar and solar terms |
| TW/HK | Sun / 12h | **農曆**, 節氣/節日, 國定假日 (Simple Calendar, minical, Jorte). A minical TW review asks for lunar under the solar date | **lacks** |
| DE | **Mon** / 24h, ISO weeks (minDays 4) | **KW** week numbers expected [INF; only TimeTree DE mentions KW], Feiertage | **lacks** week numbers. Monday start **check** |
| FR/ES/IT | **Mon** / 24h | numéros de semaine (Week Calendar FR reviews) | **lacks** week numbers. **check** Mon/24h |
| MX | **Sun** / **12h** (contrary to the brief's assumption) | — | check |
| BR | **Sun** / 24h (contrary to the brief's assumption) | feriados | check |

Rule: no screenshot or caption may show or imply lunar dates, rokuyō, era years, week numbers or shared/family calendars until they ship.

---

## 3. Icon conventions

Sampled 28 leader icons from the charts above:

| App | Icon |
|---|---|
| Apple Calendar | white tile, red weekday, black date [INF: on-device knowledge] |
| Fantastical | white calendar page with red top band and coloured event dots |
| Google Calendar | white/blue tile, blue "31" |
| Naver Calendar | white, blue-violet "31" page |
| Readdle Calendars | white with blue spiral header and multicolour blocks |
| Simple Calendar (Komorebi) | white, red header, dot grid |
| minical | white, outline calendar glyph |
| TimeTree | green leaf on white |
| Todoist | red stacked chevrons |
| Structured | salmon/pink with a check |
| TickTick / 滴答清单 | white with a blue ring and a **yellow** check |
| Jorte | blue with a notebook |
| Lifebear | navy with a bear |
| 指尖时光 | orange with a check |
| 择日黄历通 | red with gold "萬年曆" |
| Saturn | dark with a planet |
| AnySchedule | charcoal with coloured bars |
| todo mate | black blob on white |
| Tiimo | violet character |

- **Crowded:**
  - White tile + red or blue header + a date number or dot grid. That's the default "calendar page" metaphor, and also Apple Calendar's look, so a 5.2.5 risk.
  - Solid red (Todoist, almanacs).
  - Solid blue (Google, Jorte, Lifebear, Simples Agenda).
  - The checkmark (Structured, TickTick, 指尖时光).
- **Open space:** no sampled leader uses a **sun-yellow field** or **yellow-on-charcoal**. Only Saturn and AnySchedule are dark, and neither is yellow. A charcoal tile with one warm-yellow bead or sun form, and no calendar page or check, would stand out in every grid sampled.
- **Grid distinctiveness:**
  - One bold silhouette beats detail. HIG: Liquid Glass only lights up "large, simple shapes".
  - Tinted and clear modes strip colour, so the **shape** must carry recognition.
  - Avoid fine dot grids and thin strokes. They vanish at 60 pt and in clear mode.
- **Colour notes:**
  - **CN:** yellow was the imperial colour, reserved for the emperor ("could be worn only by the emperor and his household") and linked to royalty, happiness and wisdom [21, 22]. Bright yellow is positive. The 黄 = "adult content" slang is a word-level association, not a colour-on-icon problem [INF]. Red = luck and celebration [22], but red is already crowded.
  - **JP:** no strong negative yellow association found (unverified). Warm yellow/amber reads friendly.
  - **DE/FR:** yellow is historically linked with envy (DE) and infidelity (FR) [22]. That's a weak effect for an icon [INF].
  - **Dark mode:** Apple's dark variant leans on coloured backgrounds for contrast. A charcoal default is close to its own dark variant, so make the yellow element carry the icon in both [A: 10].

---

## 4. Keywords per locale

Tags: [AC] = appeared in Apple's own autocomplete for that storefront · [CT] = in a competitor's title or subtitle there · [INF] = inferred.
Don't use: competitor names (google, todoist, notion, timetree …), price words (free/無料/무료/免费/gratis/kostenlos/gratuit/grátis), or features Cal lacks (lunar, rokuyō, week numbers, shifts, habit, pomodoro).

**en-US** (US; also indexed in Japan)
- calendar [AC], calendar planner [AC], calendar widget [AC], planner [AC], daily planner [AC], schedule [CT], schedule planner [AC], to do list [AC], to do widget [AC], to-do list & task manager [AC], todo [CT], task manager [AC], tasks [AC], reminders [CT], organizer [CT], agenda [CT-gb], day planner [INF], weekly planner [INF], shared calendar [AC: check before use], widget [AC].
- Competitors:
  - Google Calendar: Get Organized / "Easily plan & schedule"
  - Fantastical Calendar / "Reminders & Todo List"
  - Structured: Daily Planner Todo / "Visual Calendar & Organizer"
  - Todoist: To Do List & Calendar / "Task manager & Reminders"
  - Calendars: Schedule Planner / "To Do List・Reminders・Organizer"

**en-GB** (UK primary, plus the extra slot in KR/CN/TW/HK/DE/FR/ES/MX/BR/IT)
- calendar, planner, diary [AC: "diary planner", "diary calendar"], to do list, organiser [CT], agenda, schedule, tasks, reminders, widget.
- Use British spelling.

**ja**
- カレンダー [AC], カレンダーアプリ [AC], カレンダー ウィジェット [AC], かれんだー (hiragana variant) [AC], スケジュール [AC], スケジュール帳 [AC], スケジュール管理 [AC], スケジュールアプリ [AC], 予定表 [AC], 予定 [AC], 予定管理 [AC], 手帳 [AC], 手帳アプリ [AC], タスク管理 [AC], タスクリスト [AC], todoリスト / ToDoリスト [AC], やることリスト [CT], リマインダー [CT], シンプル [CT], ウィジェット [AC], メモ [AC: "カレンダーメモ"].
- Avoid: 六曜 [AC, lacking], 共有 [AC, check], 無料 [AC, price].
- Competitors:
  - TimeTree タイムツリー - カレンダーや予定表の共有 / 「カレンダーを家族やカップルとシェア！スケジュール・予定を共有」
  - シンプルカレンダー - スケジュール帳、予定表かれんだー管理 / 「シンプルが1番使いやすい！簡単＆高品質なSカレンダー」
  - Lifebear カレンダーと手帳で予定表スケジュール管理 / 「自分だけの手帳を作ろう！カレンダー・ToDo・日記がひとつに」
  - ジョルテ カレンダー＆システム手帳でスケジュール管理 / 「仕事のtodoリストやタスク管理、家族との予定共有も簡単」
  - LINEカレンダー / 「家族や仕事、友だちとの予定を簡単に管理・共有できるカレンダー」

**ko** (also indexed in the US)
- 캘린더 [AC], 캘린더 앱 [AC], 캘린더위젯 [AC], 달력 [AC], 달력어플 [AC], 달력 위젯 [AC], 일정 [AC], 일정관리 [AC], 일정 캘린더 [AC], 일정표 [AC], 스케줄 [AC], 스케줄러 [AC], 스케줄 플래너 [AC], 플래너 [AC], 할일 [AC], 할일 체크리스트 [AC], 투두리스트 [AC], 투두 [AC], 메모 [AC], 다이어리 [AC], 위젯 [AC].
- Avoid: 음력 [CT, lacking], 디데이 [CT, check], 일정공유 [AC, check].
- Competitors:
  - 네이버 캘린더 - Naver Calendar
  - minical - 일정 관리 캘린더 앱 (달력) / 「위젯 지원 및 공유 가능한 간단한 일정 플래너」
  - 투두메이트: 할 일 목록, 루틴 플래너 / 「투두, 캘린더, 디데이, 다이어리, 습관, 위젯」
  - 플래닛 - 할 일, 일정, 캘린더 / 「가장 쉬운 캘린더 앱」
  - TimeTree 캘린더 공유 앱 / 「가족, 커플, 팀과 함께 쓰는 공유 캘린더 스케줄러」

**zh-Hans** (CN; also indexed in the US)
- 日历 [AC], 日历清单 [AC], 日历记事本 [AC], 日程 [AC], 日程安排 [AC], 日程表 [AC], 日程管理 [AC], 日程提醒 [AC], 日程本 [AC], 待办 [AC], 待办事项 [AC], 待办清单 [AC], 待办小组件 [AC], 清单 [AC], 计划 [AC], 计划表 [AC], 提醒事项 [AC], 时间管理 [AC], 备忘录 [AC], 效率 [CT], 小组件 [AC].
- Avoid: 万年历, 黄历, 农历, 节气 (lacking), 番茄钟 (not a Cal feature).
- Competitors:
  - 滴答清单: 任务打卡日历番茄钟和时间管理提醒事项 / 「合理安排待办倒数日程，培养专注习惯」
  - 倒数日 · Days Matter / 「全新锁屏小组件 不再忘记重要的日子」
  - 指尖时光-日程计划&日历记事&目标打卡 / 「专注日程、事项、目标管理」
  - 番茄ToDo-极简高效自律番茄钟 / 「培养专注习惯，告别拖延」

**zh-Hant** (TW + HK; also indexed in the US)
- 行事曆 [AC], 行事曆小工具 [AC], 行事曆提醒 [AC], 日曆 [AC], 日曆清單 [AC], 月曆 [AC], 待辦 [AC], 待辦事項 [AC], 待辦清單 [AC], 行程 [AC], 行程表 [AC], 行程規劃 [AC], 行程安排 [AC], 記事本 [AC], 備忘錄 [AC], 提醒事項 [AC], 日程管理 [CT], 時間管理 [CT], 簡單 [CT], 小工具 [AC].
- Avoid: 農曆/農民曆, 假期 (lacking), 共用 (check).
- Vocabulary: Hans 日历/日程/待办/清单/小组件 vs Hant 行事曆·日曆/行程/待辦/清單/小工具.
- Competitors:
  - 共用行事曆：TimeTree / 「家人情侶間的時間管理」
  - minical - 簡單易用的日曆和日程管理(共用行事曆)
  - 簡單日曆 - 每日待辦事項行程表和時間管理日曆
  - Jorte 行事曆 / 「記事簿、日記&工作表」
  - Google 日曆：讓行程規劃更井然有序

**es-MX** (MX + LatAm; also indexed in the US)
- calendario [AC], agenda [AC], agenda digital [AC], planificador [AC], planificador diario [AC], planificador semanal [AC], organizador [AC], organizador de tareas [AC], organizador de día [AC], tareas [AC], tareas pendientes [AC], tareas diarias [AC], tareas y recordatorios [AC], recordatorios [CT], lista de tareas [AC-es], pendientes [INF], widget [INF].
- Competitors:
  - Calendario de Google: Organiza / "Organiza y programa fácilmente"
  - TickTick: Listas de tareas / "calendario,agenda,recordatorio"
  - Tiimo: Organizador de tareas / "Mi planificador diario"
  - TimeTree:Calendario compartido

**es-ES**
- calendario [AC], agenda [AC], agenda personal [AC], agenda trabajo [AC], planificador [AC], planificador diario [AC], planificador semanal [AC], planificador mensual [AC], lista de tareas [AC], tareas [AC], tareas pendientes [AC], tareas diarias [AC], organizador [AC], organizador semanal [AC], calendario trabajo [AC], recordatorios [CT], agenda del día [CT].
- Competitors:
  - Calendars: Agenda y Calendario / "Planificador y organizador"
  - Structured – Agenda del día / "Calendarios, Listas y Tareas"
  - Todoist: To do list–Calendario / "Gestor de tareas–recordatorios"

**fr**
- calendrier [AC], agenda [AC], agenda professionnel [AC], planning [AC], planning travail [AC], planificateur [CT], to do list [AC], liste de tâches [CT], tâches [CT], rappels [CT], calendrier travail [AC], organisation [INF], pense-bête [INF], widget [AC].
- Avoid: partagé [AC, check].
- Competitors:
  - Google Agenda : Organisez-vous / « La planification, simplifiée »
  - Structured - Planning & Agenda / « Calendrier Visuel & Rappel »
  - Calendars – agenda et rappels / « Calendrier et planificateur »
  - Week Calendar - Planificateur / « Tâches et rappels de l'agenda »

**de**
- Kalender [AC], Terminkalender [AC], Terminplaner [AC/CT], Termine [CT], Planer [AC], Tagesplaner [AC], Wochenplaner [INF], Aufgaben [AC], Aufgabenliste [AC], Aufgaben Planer [AC], To-Do-Liste [AC/CT], Erinnerung [AC/CT], Organizer [INF], Widget [AC], Datenschutz [INF].
- Avoid: Familienkalender, teilen [AC, check]; KW (lacking).
- Competitors:
  - Google Kalender: Terminplaner / „Gut organisiert durch den Tag"
  - Structured - Tagesplaner& Todo / „Visueller Zeitplan & Kalender"
  - Kalender & Planer - Calendars / „To-do・Termine・Tagesplaner・Plan"
  - TickTick: To-Do Liste,Kalender / „Planer, Erinnerung, Gewohnheit"

**pt-BR** (also indexed in the US)
- agenda [AC], calendário [AC], calendario (unaccented, also searched) [AC], planner [AC], planner diario [AC], planner semanal [AC], planner mensal [AC], tarefas [AC], tarefas diarias [AC], lista de tarefas [AC], tarefas e lembretes [AC], lembretes [CT], organizador [AC], organizador de rotina [AC], organizador de tarefas [AC], rotina [AC], agenda facil [AC].
- Note: "agenda" in BR skews to salon/booking apps.
- Competitors:
  - Google Agenda: Organize-se / "Planeje-se com mais facilidade"
  - TickTick:To-do list,calendário / "Planejador, Lembrete & Hábito"
  - Tiimo: Planejamento & Tarefas

**it**
- calendario [AC], agenda [AC], agenda calendario [AC], agenda settimanale [AC], agenda lavoro [AC], agenda appuntamenti [AC], planner [AC], planner settimanale [AC], planner giornaliero [AC], promemoria [AC/CT], lista cose da fare [AC], to do list [CT], attività [CT], calendario lavoro [AC], organizzati [CT], widget [INF].
- Avoid: condiviso [AC, check].
- Competitors:
  - Google Calendar: organizzati / "Pianifica con facilità"
  - Calendars: agenda e promemoria / "Calendario e turni di lavoro"
  - Structured - Agenda Calendario / "Promemoria e liste semplice"
  - Todoist: To do list–Calendario / "Gestione attività e promemoria"

Note: autocomplete reflects real query prefixes but gives no volumes. Validate the top terms in an ASO tool (AppTweak/Appfigures) before finalising the 100-byte fields.

---

## 5. Implications for Cal

1. **Screenshots:** ship both a **1320×2868** and a **1206×2622** set, as flat PNGs with no alpha. That's 5–6 frames per locale, all portrait. Verify every iPhone slot shows as filled in App Store Connect.
2. **No price claims:** no "Free", "無料", "No.1" or "#1" anywhere in the name, subtitle or screenshots (2.3.7). Put "free, no ads, no tracking" in the description and promotional text only. Use "No ads · No tracking" as our social-proof badge, since we have no awards or download counts.
3. **Frame 1: one benefit headline + the month view with coloured beads.** Frame 2: today, with tasks and events together (calendar + to-do in one place). These two do the selling because users rarely scroll past the first three [ASO 23, 24].
4. **Devices:** either full-bleed UI without a bezel (simplest, no rule risk) or Apple's official current bezel, untilted, with copy beside it. No home-made iPhone art.
5. **Show dark mode in one early frame.** The leaders' screenshots are mostly light, so a warm charcoal frame stands out (AppTweak advice). Keep the yellow accent visible.
6. **Icon:** charcoal field + one large sun-yellow bead or sun form. No calendar page, date number, red header or checkmark: those are crowded, and the page look carries a 5.2.5 risk with Apple Calendar. Build it in Icon Composer with one bold foreground layer, and test the clear and tinted modes at 60 pt. Plan a PPO icon test after launch (yellow field vs charcoal field).
7. **JP:** denser frames are acceptable. Two or three short claim chips per frame (シンプル / ウィジェット / iCloud同期), in a friendly tone with です/ます in the body. Use 手帳/スケジュール帳 vocabulary. Don't fake rankings. Don't show 六曜 or 和暦.
8. **KR:** short noun-phrase headlines like the Naver style (e.g. 「하루를 한눈에, 일정과 할 일」). Sunday start + 12h already match CLDR. Never show 음력. If D-day isn't a feature, keep it out of keywords.
9. **CN (only if the ICP question is resolved):** efficiency framing (高效/专注) in simplified-Chinese vocabulary (日历, 日程, 待办, 清单). Expect users to want 农历 and 节假日, so don't show a bare month grid that invites the comparison. Use App Store-style laurels only if they're earned.
10. **TW/HK:** a separate zh-Hant localization, not converted Hans. Use 行事曆, 行程, 待辦, 小工具. Lead with 簡潔/簡單.
11. **DE/FR:** lead with privacy as a factual line ("Keine Werbung. Kein Tracking. Deine Daten bleiben in deiner iCloud." / « Sans pub. Sans pistage. ») and use factual feature captions.
    - Address: **du** in DE (Structured does) or neutral infinitives (safest). **vous** in FR.
    - Don't show week numbers. Make sure the screenshot grids start on **Monday**, since the CLDR default for DE/FR/ES/IT/UK is Mon. If Cal can't do Monday start yet, fix that before launch or avoid week grids in those locales.
12. **ES/MX/BR/IT:** informal **tú/você/tu** imperatives ("Organiza tu día", "Organize seu dia", "Organizza la tua giornata").
    - MX and BR default to **Sunday** start. MX prefers 12h, BR 24h.
    - es-MX metadata serves all of Spanish-speaking LatAm. Do es-ES separately (agenda/planificador vocabulary is similar, but tú-conjugations and "tareas pendientes" vs "pendientes" differ).
13. **Keyword plumbing:**
    - Put the core noun in the **name or subtitle** ("Cal — Calendar & To-Do"-style, one localised pair per locale), then spend the 100 bytes on non-overlapping terms. No plurals, no "app", no category word.
    - Fill **en-GB** keywords (a different set from en-US), because it's indexed in 11 storefronts.
    - **ko** keywords are also indexed in the US.
    - CJK fields hold about 33 chars.
14. **Localization order** by return [INF]: en-US, en-GB (cheap, wide index), ko (already in-app), ja (big calendar market), de, fr, es-MX, pt-BR, zh-Hant, it, es-ES, zh-Hans (gated by ICP). Store metadata can be localized before in-app UI. Say "English & Korean interface" in the description so it doesn't mislead (2.3).
15. **Later:** custom product pages with assigned keywords. For example, one page for "to do list / タスク管理 / 할일" searches showing tasks first, and one for "calendar widget" searches.

---

## 6. Sources
1. Apple, Screenshot specifications: https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications
2. Apple, App preview specifications: https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications
3. Apple Developer Forums, media-manager proportions question (listed in search, not read in full): https://developer.apple.com/forums/thread/821179
4. Apple, App information (name 30, subtitle 30): https://developer.apple.com/help/app-store-connect/reference/app-information
5. Apple, Platform version information (promo 170, description 4000, keywords 100 bytes, what's new 4000): https://developer.apple.com/help/app-store-connect/reference/platform-version-information
6. Apple, App Store search and keyword guidance: https://developer.apple.com/app-store/search/
7. Apple, App Store localizations (storefront default and additional languages): https://developer.apple.com/help/app-store-connect/reference/app-store-localizations
8. Apple, App Review Guidelines (2.3.x, 5.2.5): https://developer.apple.com/app-store/review/guidelines/
9. Apple, Marketing guidelines (product bezels, trademarks): https://developer.apple.com/app-store/marketing/guidelines/
10. Apple HIG, App icons (appearances, layers, Icon Composer, don'ts), read via JSON: https://developer.apple.com/tutorials/data/design/human-interface-guidelines/app-icons.json (page: https://developer.apple.com/design/human-interface-guidelines/app-icons)
11. Apple Developer Forums, Icon Composer icon alpha-channel upload error (from search results; fetch was rate-limited): https://developer.apple.com/forums/thread/795411
12. Apple, Product page optimization: https://developer.apple.com/app-store/product-page-optimization/
13. Apple, Custom product pages (70 pages, keyword assignment): https://developer.apple.com/app-store/custom-product-pages/
14. Apple iTunes RSS, Productivity top free / top grossing per country (genre 6007), e.g.: https://itunes.apple.com/us/rss/topfreeapplications/limit=100/genre=6007/json
15. Apple App Store search hints (autocomplete) endpoint, undocumented, queried per storefront: https://search.itunes.apple.com/WebObjects/MZSearchHints.woa/wa/hints?clientApplication=Software&term=calendar
16. AppTweak, Cross-localization on the App Store (2023 table; keywords not combined across locales): https://www.apptweak.com/en/aso-blog/how-to-benefit-from-cross-localization-on-the-app-store
17. Appfigures, Extend your keyword list with secondary localizations: https://appfigures.com/resources/guides/extend-keyword-list
18. Apple, App and compliance information (China ICP filing): https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information
19. Bitkom, Datenschutz: größtes Vertrauen in deutsche Anbieter (Jan 2024): https://www.bitkom.org/Presse/Presseinformation/Datenschutz-groesstes-Vertrauen-in-deutsche-Anbieter
20. Unicode CLDR weekData / timeData (week start, hour cycle): https://github.com/unicode-org/cldr-json/tree/main/cldr-json/cldr-core/supplemental
21. Wikipedia, Yellow (imperial yellow in China): https://en.wikipedia.org/wiki/Yellow
22. Wikipedia, Color symbolism (yellow in CN/DE/FR, red in CN): https://en.wikipedia.org/wiki/Color_symbolism
23. AppTweak, How to optimize your app screenshots (Apr 2025): https://www.apptweak.com/en/aso-blog/how-to-optimize-your-app-screenshots
24. AppTweak, How to localize your app in Japanese (Nov 2022; dense screenshots, social proof, kana variants): https://www.apptweak.com/ko/aso-blog/how-to-localize-your-app-in-japanese
25. Competitor product pages read on apps.apple.com (titles, subtitles, descriptions, first screenshots via the iTunes Lookup API), e.g. https://apps.apple.com/jp/app/id952578473 (TimeTree JP), https://apps.apple.com/kr/app/id592346243 (Naver Calendar), https://apps.apple.com/cn/app/id626144601 (滴答清单), https://apps.apple.com/de/app/id1499198946 (Structured DE), https://apps.apple.com/tw/app/id1558953048 (minical TW), https://itunes.apple.com/lookup?id=952578473&country=jp
