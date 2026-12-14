# Today headline — weather and events copy

Status 2026-12-14: **in the app.** The owner approved the phrase bank (threads 162b8d42, e24acad9: «모두
제안문구로 진행») and the shape: weather plus the number of events, no tasks, no weather-icon tap
(«할일을 삭제하고, 날씨 + 일정 수를 보여주자. 일정이 있으면 날씨를 짧게 한줄 내로 처리하고, 없으면 좀 더
길어도 돼. 일정이 세 개 이상이면 좀 다르게 표시하고»).

- Strings: `Today.xcstrings` (`weather.full.*`, `weather.short.*`, `headline.events.*`, `headline.schedule.*`).
  KO and EN are final; the other 8 languages hold the English text until l10n translates them.
- Selection and keys: `CalEngine/Today/WeatherCopy.swift` (one place: `WeatherMoment.resolve`, `WeatherCopy.full`
  / `.short`). Assembly: `TodayCopy.weatherFull` / `weatherShort` / `eventsLine` / `scheduleLine`, `TodayHeadline`.
- This file is generated in part from the same table that filled the catalog; change both together.

Voice: short but not curt, warm, practical, a little personal. Korean in 해요체; English in natural en-US.

## The rule: what the headline says

| Events that day | With a forecast | Without one (no permission, offline, past day, beyond the forecast) |
|---|---|---|
| **0** | The fuller weather line (may run two lines), then the high and low, muted. | A warm free-day line. |
| **1–2** | One short weather line (fits one line at 375 pt), then the count, calm. | The count. |
| **3+** | One short weather line, then the count in a busy-day voice. | The count in a busy-day voice. |

How it reads, today and another day:

| Events | Today | Tomorrow / later |
|---|---|---|
| 0, rain in the afternoon | ☂ **오후에 비 소식이 있어요.** 우산 챙기세요. / 최고 7° · 최저 3°<br>☂ **Rain this afternoon** — bring an umbrella. / High 45° · Low 37° | ☂ **내일 오후에 비 소식이 있어요.** / 최고 7° · 최저 3°<br>☂ **Rain expected tomorrow afternoon.** / High 45° · Low 37° |
| 0, clear | ☀ **구름 한 점 없는 하루예요.** / 최고 9° · 최저 1°<br>☀ **Not a cloud in sight today.** / High 48° · Low 34° | ☀ **28일은 맑아요.** · ☀ **Sunny on Wednesday.** |
| 1–2, rain | ☂ **오후에 비 소식이 있어요.** / ▬▬ 일정 2개 있어요.<br>☂ **Rain this afternoon.** / ▬▬ 2 events on the calendar. | ☂ **모레는 비가 와요.** / ▬ 일정 1개 있어요.<br>☂ **Rain on Sunday.** / ▬ 1 event on the calendar. |
| 1–2, 8° colder | ☁ **어제보다 8도 낮아요.** / ▬ 일정 1개 있어요.<br>☁ **14° colder than yesterday.** / ▬ 1 event on the calendar. | ☁ **내일은 8도 낮아져요.** · **14° colder tomorrow.** |
| 3+, clear | ☀ **오늘은 맑아요.** / ▬▬▬ 일정 4개, 바쁜 하루예요.<br>☀ **Sunny today.** / ▬▬▬ 4 events — a full day. | ☀ **내일은 맑아요.** / ▬▬▬ 일정 4개, 바쁜 하루가 되겠어요.<br>☀ **Sunny tomorrow.** / ▬▬▬ 4 events — a full day ahead. |
| 3+, snow | ❄ **오늘은 눈이 와요.** / ▬▬▬ 일정 3개, 바쁜 하루예요. | ❄ **28일은 눈이 와요.** / … 바쁜 하루가 되겠어요. |
| no forecast | 오늘은 비어 있어요. 여유롭게 보내세요. · 오늘은 ▬ 일정 2개 있어요. · 오늘은 ▬ 일정 4개, 바쁜 하루예요. | 내일은 아직 비어 있어요. · 어제는 ▬ 일정 2개 있었어요. |

The weather icon in front follows the day's main condition (`DayForecast.icon(night:)`, canvas board 14,
approved 2026-12-14): clear `sun.max.fill` (sun) · clear night `moon.stars.fill` (lilac) · partly cloudy
`cloud.sun.fill` / night `cloud.moon.fill` · cloudy `cloud.fill` (text2) · rain `cloud.rain.fill` (blue) ·
heavy rain ≥ 10 mm `cloud.heavyrain.fill` · thunderstorm `cloud.bolt.rain.fill` (amber) · snow `snowflake`
(lilac) · fog `cloud.fog.fill` (slate) · wind `wind` (teal) · cold `thermometer.snowflake` (blue) · hot
`thermometer.sun.fill` (coral). Night icons only for today after dark (18–5 h). The weather mark and legal link
sit at the bottom of Today whenever the headline shows weather.

**Units and permission (boards 12–13, approved 2026-12-14).** Degrees follow Settings › Display › Temperature
(System = the iPhone region's setting, Celsius, Fahrenheit); only the number and ° show. Location is never
asked on launch: while unanswered, Today shows a one-time "내 위치 날씨 보기 / See weather here" button under
the headline with "대략적인 위치만 쓰고, 저장하지 않아요."; Settings › Weather has Show weather (off: no
forecast, no button, the schedule line), the permission state, "지금 허용" (not asked) or "iPhone 설정에서
켜기" (denied). Denied: no button, the schedule line, never asked again.

## How the weather line is chosen

1. **The day**: today, tomorrow, or a later day picked in the week strip. Today also looks at the hour:
   12–18 h may use an afternoon line, 18–5 h a night line, and rain windows that are over don't count.
2. **What matters most**, first match wins (`WeatherMoment.resolve`):
   1. first snow of the season (snow, none since 1 September — 1 March in the south — and the app has
      watched the season since before 1 November)
   2. snow (chance ≥ 40 %)
   3. rain (chance ≥ 40 %): heavy (≥ 10 mm), might (40–60 %), else its timing from the hourly forecast —
      morning 6–12, afternoon 12–18, evening 18–24, two or more parts = all day; today only the parts still
      ahead (none left = "no more rain"); later days have no timing
   4. a big change: the high 7 °C or more below / above the day before (`{n}` in the user's unit)
   5. bitter cold (low ≤ −10 °C), cold (high ≤ 3 °C or low ≤ −6 °C), a warm night (today evening, low ≥ 25 °C),
      heat wave (high ≥ 33 °C), hot (high ≥ 30 °C)
   6. mild and lovely (clear, high 18–26 °C)
   7. the sky: clear or cloudy (at night today: clear night, cloudy night)
3. **The cell**: the moment and the day (`today`, `afternoon` for clear, `tomorrow`, `later`); a missing
   `afternoon` cell uses `today`, a missing `tomorrow` cell uses `later`.
4. **A variant** from the cell by a stable hash of the date and the cell: the same all day, no flicker.

Placeholders: `{day}` = 오늘 · 내일 · 모레 · 28일 · 2월 1일 + 은(는) (KO) / today · tomorrow · on Saturday · on Feb 1
(EN, always last). `{n}` = degrees of change. `{events}` = the event beads and "일정 2개" / "2 events".

## Data

One WeatherKit request: daily from yesterday for ten days (yesterday's high → big change) and hourly for
three days (rain timing). Saved with the forecast, on the device, no location: the last past day with snow
and the first day the app kept a forecast (first snow). Rainfall comes from the daily precipitation amount.

## Phrase bank

### Clear

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **오늘은 하루 종일 맑아요.** · **Clear skies all day.**<br>**햇살 좋은 날이에요.** 잠깐이라도 걸어 보세요. · **Clear skies all day** — a good one to get outside.<br>**구름 한 점 없는 하루예요.** · **Not a cloud in sight today.** | 오늘은 맑아요. · Sunny today. |
| today, 12–18 h | **해 질 때까지 맑아요.** · **Sunny right through sunset.**<br>**오후에도 햇살이 좋아요.** · **Plenty of sun this afternoon.** | — |
| tomorrow | **내일은 맑아요.** · **Sunny tomorrow.**<br>**내일은 날이 좋아요.** · **Tomorrow looks bright.** | — |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 맑아요.** · **Sunny {day}.**<br>**{day}은(는) 날씨가 좋을 것 같아요.** · **Looking nice {day}.** | {day}은(는) 맑아요. · Sunny {day}. |

### Clear night (today, 18–5 h)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **맑은 밤이에요.** 별이 잘 보일지도 몰라요. · **A clear night** — maybe a few stars. | 맑은 밤이에요. · Clear tonight. |

### Mild and lovely (clear, high 18–26 °C)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **걷기 딱 좋은 날씨예요.** · **Perfect weather for a walk.**<br>**창문 열어 두기 좋은 날이에요.** · **A windows-open kind of day.** | 걷기 좋은 날씨예요. · Lovely out today. |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 걷기 좋은 날씨예요.** · **Lovely walking weather {day}.** | {day}은(는) 날씨가 좋아요. · Lovely {day}. |

### Cloudy

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **오늘은 흐려요.** · **Cloudy today.**<br>**하루 종일 구름이 많아요.** · **Gray skies all day.**<br>**오늘은 해 보기가 어렵겠어요.** · **Not much sun today.** | 오늘은 흐려요. · Cloudy today. |
| tomorrow | **내일은 흐려요.** · **Cloudy tomorrow.**<br>**내일은 구름이 많겠어요.** · **Mostly cloudy tomorrow.** | — |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 흐릴 것 같아요.** · **Looks cloudy {day}.** | {day}은(는) 흐려요. · Cloudy {day}. |

### Cloudy night (today, 18–5 h)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **구름 낀 밤이에요.** · **A cloudy night.** | 구름 낀 밤이에요. · Cloudy tonight. |

### Rain in the morning

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **아침에 비가 와요.** 우산 챙기세요. · **Rain this morning** — grab an umbrella. | 아침에 비 소식이 있어요. · Rain this morning. |
| tomorrow | **내일 아침에 비 소식이 있어요.** · **Rain expected tomorrow morning.** | 내일 아침에 비가 와요. · Rain tomorrow morning. |

### Rain in the afternoon

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **오후에 비 소식이 있어요.** 우산 챙기세요. · **Rain this afternoon** — bring an umbrella. | 오후에 비 소식이 있어요. · Rain this afternoon. |
| tomorrow | **내일 오후에 비 소식이 있어요.** · **Rain expected tomorrow afternoon.** | 내일 오후에 비가 와요. · Rain tomorrow afternoon. |

### Rain in the evening

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **저녁에 비가 와요.** 퇴근길 우산 잊지 마세요. · **Rain moves in this evening** — take an umbrella home. | 저녁에 비 소식이 있어요. · Rain this evening. |
| tomorrow | **내일 저녁에 비 소식이 있어요.** · **Rain expected tomorrow evening.** | 내일 저녁에 비가 와요. · Rain tomorrow evening. |

### Rain tonight (today, after 18 h)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **밤에 비가 와요.** · **Rain tonight.** | 밤에 비 소식이 있어요. · Rain tonight. |

### Rain in two or more parts of the day

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **하루 종일 비가 와요.** · **Rain on and off all day.**<br>**비 오는 하루예요.** 따뜻한 차 한 잔 어때요? · **A rainy one** — good day for something warm to drink. | 하루 종일 비가 와요. · Rain all day. |
| tomorrow | **내일은 하루 종일 비가 와요.** · **Rain all day tomorrow.** | 내일은 종일 비가 와요. · Rain all day tomorrow. |

### Heavy rain (≥ 10 mm)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **비가 많이 와요.** 길 조심하세요. · **Heavy rain today** — take it slow out there. | 비가 많이 와요. · Heavy rain today. |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 비가 많이 와요.** · **Heavy rain {day}.** | {day}은(는) 비가 많이 와요. · Heavy rain {day}. |

### Might rain (40–60 %)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **비가 올 수도 있어요.** 작은 우산 하나 챙기세요. · **Might rain** — a small umbrella wouldn’t hurt. | 비가 올 수도 있어요. · Might rain today. |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 비가 올 수도 있어요.** · **Might rain {day}.** | {day}은(는) 비가 올 수도 있어요. · Might rain {day}. |

### Rain windows already over (today)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **남은 하루는 비 소식이 없어요.** · **No more rain today.** | 비 소식은 이제 없어요. · No more rain today. |

### Rain, no timing (later days, or no hourly data)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **오늘은 비가 와요.** 우산 챙기세요. · **Rain today** — bring an umbrella. | 오늘은 비가 와요. · Rain today. |
| tomorrow | **내일은 비가 와요.** 우산 잊지 마세요. · **Rain tomorrow** — don’t forget an umbrella. | — |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 비가 올 것 같아요.** · **Looks like rain {day}.**<br>**{day}은(는) 우산이 필요하겠어요.** · **You’ll want an umbrella {day}.** | {day}은(는) 비가 와요. · Rain {day}. |

### First snow of the season

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **첫눈이 와요!** · **First snow of the season!** | 첫눈이 와요! · First snow today! |
| later (and tomorrow, if no tomorrow line) | **{day} 첫눈 소식이 있어요.** · **The first snow could fall {day}.** | {day} 첫눈 소식이 있어요. · First snow {day}. |

### Snow

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **오늘은 눈이 와요.** 미끄러우니 천천히 다니세요. · **Snow today** — watch your step.<br>**눈 오는 하루예요.** 길이 미끄러워요. · **Snowy day** — the roads may be slick. | 오늘은 눈이 와요. · Snow today. |
| tomorrow | **내일은 눈이 와요.** · **Snow tomorrow.**<br>**내일 아침엔 눈이 쌓일 수도 있어요.** · **Snow could stick by tomorrow morning.** | — |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 눈이 올 것 같아요.** · **Snow is likely {day}.** | {day}은(는) 눈이 와요. · Snow {day}. |

### Big drop from the day before (high −7 °C or more)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **어제보다 {n}도 낮아요.** 겉옷 챙기세요. · **{n}° colder than yesterday** — grab a jacket. | 어제보다 {n}도 낮아요. · {n}° colder than yesterday. |
| tomorrow | **내일은 오늘보다 {n}도 낮아요.** 겉옷 하나 더 챙기세요. · **Tomorrow’s {n}° colder than today** — bring a layer. | 내일은 {n}도 낮아져요. · {n}° colder tomorrow. |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 전날보다 {n}도 떨어져요.** · **Temperatures drop {n}° {day}.** | {day}은(는) {n}도 떨어져요. · {n}° colder {day}. |

### Big rise from the day before (high +7 °C or more)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **어제보다 {n}도 따뜻해요.** · **{n}° warmer than yesterday.** | 어제보다 {n}도 따뜻해요. · {n}° warmer than yesterday. |
| tomorrow | **내일은 오늘보다 {n}도 따뜻해요.** · **Tomorrow’s {n}° warmer than today.** | 내일은 {n}도 따뜻해져요. · {n}° warmer tomorrow. |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 전날보다 {n}도 올라가요.** · **Temperatures climb {n}° {day}.** | {day}은(는) {n}도 올라가요. · {n}° warmer {day}. |

### Bitter cold (low ≤ −10 °C)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **한파예요.** 오늘은 단단히 껴입으세요. · **Bitter cold today** — layer up. | 한파예요, 단단히 입으세요. · Bitter cold today. |
| tomorrow | **내일은 한파가 와요.** 단단히 준비하세요. · **Bitter cold tomorrow** — plan to layer up. | — |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 아주 추울 것 같아요.** · **Bitter cold {day}.** | {day}은(는) 한파예요. · Bitter cold {day}. |

### Cold (high ≤ 3 °C or low ≤ −6 °C)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **오늘은 꽤 추워요.** 따뜻하게 입으세요. · **Bundle up** — it’s cold today.<br>**손이 시린 날이에요.** 장갑 챙기세요. · **Cold enough for gloves today.** | 오늘은 꽤 추워요. · Cold today. |
| tomorrow | **내일은 꽤 쌀쌀해요.** 겉옷 하나 더 챙기세요. · **Chilly tomorrow** — bring an extra layer.<br>**내일은 추워요.** 따뜻하게 입으세요. · **Cold tomorrow** — dress warm. | — |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 추울 것 같아요.** · **Cold weather {day}.** | {day}은(는) 추워요. · Cold {day}. |

### Heat wave (high ≥ 33 °C)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **폭염이에요.** 한낮엔 무리하지 마세요. · **Heat wave today** — take it easy midday. | 폭염이에요, 무리하지 마세요. · Heat wave today. |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 폭염이 예상돼요.** · **Heat wave expected {day}.** | {day}은(는) 폭염이에요. · Heat wave {day}. |

### Hot (high ≥ 30 °C)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **오늘은 더워요.** 물 자주 드세요. · **Hot one today** — stay hydrated. | 오늘은 더워요. · Hot today. |
| tomorrow | **내일은 더워요.** · **Hot tomorrow.**<br>**내일은 한여름 같아요.** · **Feels like midsummer tomorrow.** | — |
| later (and tomorrow, if no tomorrow line) | **{day}은(는) 더울 것 같아요.** · **Hot {day}.** | {day}은(는) 더워요. · Hot {day}. |

### Warm night (today evening, low ≥ 25 °C)

| Day | No events: full line (strong part in **bold**) | With events: short line |
|---|---|---|
| today | **열대야예요.** 시원하게 주무세요. · **A warm night** — keep it cool. | 열대야예요. · A warm night. |


## The events line (days with events, under the weather)

| Events | 한국어 | English |
|---|---|---|
| 1–2, any day | ▬ 일정 2개 있어요. | ▬ 2 events on the calendar. |
| 3+, today | ▬ 일정 4개, 바쁜 하루예요. | ▬ 4 events — a full day. |
| 3+, another day | ▬ 일정 4개, 바쁜 하루가 되겠어요. | ▬ 4 events — a full day ahead. |

## Without a forecast

| Situation | 한국어 | English |
|---|---|---|
| today, no events | **오늘은 비어 있어요.** 여유롭게 보내세요. | **Nothing on the calendar today** — enjoy the breathing room. |
| later, no events | **내일은 아직 비어 있어요.** | **Nothing planned tomorrow** — wide open. |
| 1–2 events | 오늘은 ▬ 일정 2개 있어요. | ▬ 2 events today. |
| 3+, today | 오늘은 ▬ 일정 4개, 바쁜 하루예요. | ▬ 4 events today — a full day. |
| 3+, later | 내일은 ▬ 일정 4개, 바쁜 하루가 되겠어요. | ▬ 4 events tomorrow — a full day ahead. |
| a past day | 어제는 ▬ 일정 2개 있었어요. · 어제는 일정이 없었어요. | ▬ 2 events yesterday. · Nothing planned yesterday. |

## Mock data (Debug, `-useSampleData`)

`-mockWeather` takes one name per day from today (`MockDay`): `clear`, `mild`, `cloudy`, `rain` (afternoon),
`rainMorning`, `rainEvening`, `rainAllDay`, `rainMaybe`, `heavyRain`, `snow`, `firstSnow`, `cold`, `bitter`, `hot`,
`heatWave`, `colder`, `warmer` (8° from a 9° yesterday); `none` = no forecast. Without the flag: the sample
week (clear, cold, rain, cloudy, snow, hot, clear).
