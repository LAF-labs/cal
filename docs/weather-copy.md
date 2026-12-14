# Today headline — weather copy (proposal for the owner's review)

Status 2026-12-14: **proposal, not in the app yet.** The app currently shows the simple first version
("오늘은 흐려요." / "It's cloudy today." plus the high and low). After approval this bank replaces it,
with every string kept in one place in code (`CalEngine/Today/WeatherCopy.swift`). Edit this file freely;
it is the source the code will follow.

Owner's brief: short but not curt; warm, natural, a little personal; the kind of line people enjoy seeing
each morning. Korean in 해요체, written natively; English in natural en-US.

## How a line is chosen

1. **The day** the headline is about: today, tomorrow, the day after, or a later day picked in the week
   strip. Today also depends on the **time of day**: morning (5–12), afternoon (12–17), evening (17–22),
   night (22–5).
2. **What matters most** that day, first match wins:
   1. first snow of the season
   2. snow (chance ≥ 40 %)
   3. rain (chance ≥ 40 %), with its timing from the hourly forecast: morning / afternoon / evening / all day,
      or "might rain" at 40–60 %
   4. a big temperature change: the high is 7 °C (13 °F) or more above or below the day before
   5. extreme temperature: bitter cold (low ≤ −10 °C), cold (high ≤ 3 °C or low ≤ −6 °C),
      heat wave (high ≥ 33 °C), hot (high ≥ 30 °C)
   6. a lovely mild day (clear, high 18–26 °C)
   7. the sky: clear or cloudy
3. **A variant**, picked from the cell by the date (a stable hash of the day and the condition). The line
   stays the same all day and doesn't flicker on re-render; tomorrow may pick another one.
4. **Line 2** (muted, as now): the high and low in the user's unit, "최고 4° · 최저 −3°" / "High 39° · Low 27°".

Placeholders: `{day}` = 오늘 · 내일 · 모레 · 28일 (KO; the date for 3+ days ahead, as in the owner's example) /
today · tomorrow · on Saturday (EN; always at the end of the English line). `{n}` = degrees of change, in the user's unit. The topic particle
(은/는) follows `{day}` automatically (오늘은, 모레는, 28일은).

## Phrase bank

### Clear

| When | 한국어 | English |
|---|---|---|
| today, morning | 오늘은 하루 종일 맑아요. | Clear skies all day. |
| | 햇살 좋은 날이에요. 잠깐이라도 걸어 보세요. | Clear skies all day — a good one to get outside. |
| | 구름 한 점 없는 하루예요. | Not a cloud in sight today. |
| today, afternoon | 해 질 때까지 맑아요. | Sunny right through sunset. |
| | 오후에도 햇살이 좋아요. | Plenty of sun this afternoon. |
| today, evening / night | 맑은 밤이에요. 별이 잘 보일지도 몰라요. | A clear night — maybe a few stars. |
| tomorrow | 내일은 맑아요. | Sunny tomorrow. |
| | 내일은 날이 좋아요. | Tomorrow looks bright. |
| day after / later | {day}은 맑아요. | Sunny {day}. |
| | {day}은 날씨가 좋을 것 같아요. | Looking nice {day}. |

### Mild and lovely (clear, high 18–26 °C)

| When | 한국어 | English |
|---|---|---|
| today | 걷기 딱 좋은 날씨예요. | Perfect weather for a walk. |
| | 창문 열어 두기 좋은 날이에요. | A windows-open kind of day. |
| tomorrow / later | {day}은 걷기 좋은 날씨예요. | Lovely weather {day} — made for a walk. |

### Cloudy

| When | 한국어 | English |
|---|---|---|
| today | 오늘은 흐려요. | Cloudy today. |
| | 하루 종일 구름이 많아요. | Gray skies all day. |
| | 오늘은 해 보기가 어렵겠어요. | Not much sun today. |
| today, evening / night | 구름 낀 밤이에요. | A cloudy night. |
| tomorrow | 내일은 흐려요. | Cloudy tomorrow. |
| | 내일은 구름이 많겠어요. | Mostly cloudy tomorrow. |
| day after / later | {day}은 흐릴 것 같아요. | Looks cloudy {day}. |

### Rain

| When | 한국어 | English |
|---|---|---|
| today, in the morning | 아침에 비가 와요. 우산 챙기세요. | Rain this morning — grab an umbrella. |
| today, in the afternoon | 오후에 비 소식이 있어요. 우산 챙기세요. | Rain this afternoon — bring an umbrella. |
| today, in the evening | 저녁에 비가 와요. 퇴근길 우산 잊지 마세요. | Rain moves in this evening — take an umbrella home. |
| today, all day | 하루 종일 비가 와요. | Rain on and off all day. |
| | 비 오는 하루예요. 따뜻한 차 한 잔 어때요? | A rainy one — good day for something warm to drink. |
| today, heavy (≥ 10 mm) | 비가 많이 와요. 길 조심하세요. | Heavy rain today — take it slow out there. |
| today, 40–60 % | 비가 올 수도 있어요. 작은 우산 하나 챙기세요. | Might rain — a small umbrella wouldn't hurt. |
| today, rain already over | 비는 오전에 그쳐요. | The rain clears out by noon. |
| tonight | 밤에 비가 와요. | Rain tonight. |
| tomorrow | 내일은 비가 와요. 우산 잊지 마세요. | Rain tomorrow — don't forget an umbrella. |
| tomorrow, timed | 내일 오후에 비 소식이 있어요. | Rain expected tomorrow afternoon. |
| day after / later | {day}은 비가 올 것 같아요. | Looks like rain {day}. |
| | {day}은 우산이 필요하겠어요. | You'll want an umbrella {day}. |

### Snow

| When | 한국어 | English |
|---|---|---|
| first snow, today | 첫눈이 와요! | First snow of the season! |
| first snow, later | {day} 첫눈 소식이 있어요. (내일 첫눈 소식이 있어요.) | The first snow could fall {day}. |
| today | 오늘은 눈이 와요. 미끄러우니 천천히 다니세요. | Snow today — watch your step. |
| | 눈 오는 하루예요. 길이 미끄러워요. | Snowy day — the roads may be slick. |
| tomorrow | 내일은 눈이 와요. | Snow tomorrow. |
| | 내일 아침엔 눈이 쌓일 수도 있어요. | Snow could stick by tomorrow morning. |
| day after / later | {day}은 눈이 올 것 같아요. | Snow is likely {day}. |

### Big change from the day before (high ±7 °C / ±13 °F or more)

| When | 한국어 | English |
|---|---|---|
| today, colder | 어제보다 {n}도 낮아요. 겉옷 챙기세요. | {n}° colder than yesterday — grab a jacket. |
| today, warmer | 어제보다 {n}도 따뜻해요. | {n}° warmer than yesterday. |
| tomorrow, colder | 내일은 오늘보다 {n}도 낮아요. 겉옷 하나 더 챙기세요. | Tomorrow's {n}° colder than today — bring a layer. |
| tomorrow, warmer | 내일은 오늘보다 {n}도 따뜻해요. | Tomorrow's {n}° warmer than today. |
| later, colder | {day}은 전날보다 {n}도 떨어져요. | Temperatures drop {n}° {day}. |

### Cold

| When | 한국어 | English |
|---|---|---|
| today | 오늘은 꽤 추워요. 따뜻하게 입으세요. | Bundle up — it's cold today. |
| | 손이 시린 날이에요. 장갑 챙기세요. | Cold enough for gloves today. |
| today, bitter (low ≤ −10 °C) | 한파예요. 오늘은 단단히 껴입으세요. | Bitter cold today — layer up. |
| today, cold morning only | 아침엔 영하로 떨어져요. 낮엔 좀 풀려요. | A freezing start, milder by afternoon. |
| tonight | 밤에는 꽤 추워요. | It gets cold tonight. |
| tomorrow | 내일은 꽤 쌀쌀해요. 겉옷 하나 더 챙기세요. | Chilly tomorrow — bring an extra layer. |
| | 내일은 추워요. 따뜻하게 입으세요. | Cold tomorrow — dress warm. |
| day after / later | {day}은 추울 것 같아요. | Cold weather {day}. |

### Hot

| When | 한국어 | English |
|---|---|---|
| today | 오늘은 더워요. 물 자주 드세요. | Hot one today — stay hydrated. |
| today, heat wave (≥ 33 °C) | 폭염이에요. 한낮엔 무리하지 마세요. | Heat wave today — take it easy midday. |
| tonight (low ≥ 25 °C) | 열대야예요. 시원하게 주무세요. | A warm night — keep it cool. |
| tomorrow | 내일은 더워요. | Hot tomorrow. |
| | 내일은 한여름 같아요. | Feels like midsummer tomorrow. |
| day after / later | {day}은 더울 것 같아요. | Hot {day}. |

## Without a forecast (no permission, offline, past days, beyond the forecast)

Beads ▬ and rings ○ stay inline as now. Counts use 일정 N개 / 할 일 N개 and "N events / N tasks".

| Situation | 한국어 | English |
|---|---|---|
| today, events and tasks | 오늘은 ▬ 일정 3개와 ○ 할 일 2개가 기다려요. | ▬ 3 events and ○ 2 tasks on today's plate. |
| today, events only | 오늘은 ▬ 일정이 3개 있어요. | ▬ 3 events lined up today. |
| today, tasks only | 오늘은 ○ 할 일 2개만 끝내면 돼요. | Just ○ 2 tasks to tackle today. |
| today, nothing | 오늘은 비어 있어요. 여유롭게 보내세요. | Nothing on the calendar — enjoy the breathing room. |
| today, every task done, nothing left | 오늘 할 일을 다 끝냈어요. 잘했어요! | All done for today. Nice work! |
| today, evening, nothing left | 오늘 일정은 다 지나갔어요. 푹 쉬세요. | That's a wrap for today. Get some rest. |
| tomorrow / later, something | {day}은 ▬ 일정 2개와 ○ 할 일 1개가 있어요. | ▬ 2 events and ○ 1 task {day}. |
| tomorrow / later, nothing | {day}은 아직 비어 있어요. | Nothing planned {day} — wide open. |
| a past day | {day}은 ▬ 일정 2개가 있었어요. | ▬ 2 events {day}. |

## What the richer lines need (for the implementation)

- **Rain timing, tonight's lows, "rain already over"**: WeatherKit's hourly forecast (`.hourly`, same request,
  no extra permission). Morning 6–12, afternoon 12–18, evening 18–24; the window with the highest chance ≥ 40 %
  names the timing; two or more windows mean "all day".
- **Big change**: the day before's high. For today that is yesterday: WeatherKit daily with a start date of
  yesterday (same call), or the saved snapshot.
- **First snow**: the date of the last snowy day the app saw, kept on the device with the forecast; "first"
  means none since 1 September (Southern Hemisphere: 1 March).
- **Heavy rain**: the day's precipitation amount (≥ 10 mm).
- Everything else uses what the app already fetches (condition, high/low, precipitation chance and type).

## Mock data for the canvas

Debug builds with `-useSampleData` show mock weather; `-mockWeather` picks the days (one word per day from
today: `clear`, `cloudy`, `rain`, `snow`, `cold`, `hot`), or `none` for the no-forecast line. The mock days
show the **current** simple copy, not this bank.
