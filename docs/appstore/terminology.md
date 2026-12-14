# Store ↔ app terminology

The words the App Store listings (`listings/<locale>.md`) use for things the user will see in the app, so the store
and the UI say the same thing. Written for the l10n work (`docs/l10n/glossary.md`): **the app's UI string wins**.
If l10n picks a different word for a screen or control, tell the store-assets owner (or edit the listing and rerun
`python3 -I tools/appstore-shots/check_listings.py`); screenshot captions and descriptions name these things.

App languages (owner decision, 2026-12-14): en, ko, ja, zh-Hans, zh-Hant, es (neutral, LatAm-leaning), fr, de,
pt-BR, it. Store listings: en-US, en-GB, ko, ja, zh-Hans, zh-Hant, es-MX, es-ES, fr, de, pt-BR, it. en-GB, es-MX and
es-ES are store-only regional voices over the app's en and neutral es.

## Tone

| Lang | Address | Voice |
|---|---|---|
| en | you | Plain, calm, short. No hype, no exclamation marks. "Cal does the rest". US spelling in the app; en-GB listing uses UK spelling and "diary/organiser" as store words only. |
| ko | 해요체 | 차분하고 친근하게. "~해 줘요", "~할 수 있어요". 명사형 남발 금지. |
| ja | です・ます | 丁寧で簡潔。体言止めは見出しだけ。 |
| zh-Hans | 你 | 简洁、安静；不用感叹号。大陆用语（日程、待办、设置）。 |
| zh-Hant | 你 | 簡潔、安靜。台灣用語（行事曆、行程、待辦、設定），不是簡轉繁。 |
| es | tú | Cercano y tranquilo. Store: es-MX "agrega, pendientes, clima, ícono"; es-ES "añade, tareas, tiempo, icono". The app's neutral es should pick one form — listings will follow it where they name UI. |
| fr | vous | Sobre, factuel, pas d'anglicismes inutiles. |
| de | du | Sachlich und ruhig; Datenschutz früh nennen. |
| pt-BR | você | Amigável, leve. Not European Portuguese. |
| it | tu | Naturale, italiano vero (impegni, promemoria) invece di prestiti inglesi. |

## UI terms the store copy names

Store words in *italics* are marketing-only (name, subtitle, keywords) and need no UI match.

| Concept | en | ko | ja | zh-Hans | zh-Hant | es-MX / es-ES | fr | de | pt-BR | it |
|---|---|---|---|---|---|---|---|---|---|---|
| Today screen/tab | Today | 오늘 | 今日 | 今天 | 今天 | Hoy | Aujourd'hui | Heute | Hoje | Oggi |
| Calendar screen/tab | Calendar | 캘린더 | カレンダー | 日历 | 行事曆 | Calendario | Calendrier | Kalender | Calendário | Calendario |
| Tasks screen/tab, a to-do | to-do (tab: Tasks) | 할 일 | タスク (*ToDoリスト* store name only) | 待办 | 待辦 | Pendientes (es-ES prose may say tareas) | tâches | Aufgaben (*To-dos* subtitle only) | tarefas | attività · cose da fare |
| Event | event (en-GB: appointment) | 일정 | 予定 | 日程 | 行程 | evento / cita | événement (*rendez-vous* keyword only) | Termin | evento (*compromissos* store prose and keyword only) | impegno |
| Someday (no date) | Someday | 언젠가 | いつか | 以后再说 | 之後再說 | algún día | un jour | irgendwann | algum dia | prima o poi |
| Category | category | 카테고리 | カテゴリー | 分类 | 分類 | categoría | catégorie | Kategorie | categoria | categoria |
| Icon | icon | 아이콘 | アイコン | 图标 | 圖示 | ícono (both) | icône | Symbol | ícone | icona |
| Bead (category dot) | bead | 구슬 | ビーズ | 圆珠 | 圓珠 | bolita / cuenta | perle | Perle | bolinha | perla |
| Weather | weather | 날씨 | 天気 | (not mentioned: WeatherKit in CN unconfirmed) | 天氣 | clima / tiempo | météo | Wetter | clima | meteo |
| Morning summary | morning summary | 아침 요약 | 朝のまとめ | 早间汇总 | 早晨摘要 | Resumen de la mañana | Résumé matinal | Morgenübersicht | Resumo da manhã | Riepilogo mattutino |
| Repeat options | daily, weekdays, weekly, every 2 weeks, monthly | 매일, 평일마다, 매주, 격주, 매월 | 毎日・平日・毎週・隔週・毎月 | 每天、工作日、每周、每两周、每月 | 每天、平日、每週、隔週、每月 | diario, entre semana, semanal, cada 2 semanas, mensual | — | — | — | — |
| Sign in with Apple | Sign in with Apple | Apple로 로그인 | Appleでサインイン | 通过 Apple 登录 | 使用 Apple 登入 | Iniciar sesión con Apple | Se connecter avec Apple | Mit Apple anmelden | Iniciar sessão com a Apple | Accedi con Apple |

"—" = the listing doesn't spell these out; use Apple's own wording. "Sign in with Apple" must be Apple's official
localized button name in every language.

## Settled with l10n (2026-12-14)

`docs/l10n/glossary.md` is now the source of truth ("More UI terms" and "Store listings" sections). Applied to the
listings: es tab **Pendientes**, **ícono** in both Spanish listings; de **Aufgaben** in captions and prose (subtitle
keeps To-dos for search); ja **タスク** in captions and prose (name keeps ToDoリスト); fr **événement**; morning
summary names as above; ko 평일마다. The UI never names the bead, so those words are store-only.
