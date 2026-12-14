# Glossary

The words every screen shares, in all 10 languages. Keep new strings consistent with this table; change a term here and in every catalog together (`python3 -I tools/l10n/l10n.py export` lists where it appears).

Translations other than English and Korean were written for v1 and still need a native reviewer (see each language's notes and the review list in the hand-over).

| English | 한국어 | 日本語 | 简体中文 | 繁體中文 | Español (LatAm) | Français | Deutsch | Português (BR) | Italiano |
|---|---|---|---|---|---|---|---|---|---|
| Today | 오늘 | 今日 | 今天 | 今天 | Hoy | Aujourd’hui | Heute | Hoje | Oggi |
| Calendar | 캘린더 | カレンダー | 日历 | 行事曆 | Calendario | Calendrier | Kalender | Calendário | Calendario |
| Tasks | 할 일 | タスク | 待办 | 待辦事項 | Pendientes | Tâches | Aufgaben | Tarefas | Attività |
| Task | 할 일 | タスク | 待办 | 待辦 | Pendiente | Tâche | Aufgabe | Tarefa | Attività |
| Event | 일정 | 予定 | 日程 | 行程 | Evento | Événement | Termin | Evento | Impegno |
| Someday | 언젠가 | いつか | 以后再说 | 之後再說 | Algún día | Un jour | Irgendwann | Algum dia | Prima o poi |
| All day | 종일 | 終日 | 全天 | 整日 | Todo el día | Journée entière | Ganztägig | Dia inteiro | Tutto il giorno |
| Alert | 알림 | 通知 | 提醒 | 提醒 | Alerta | Alerte | Erinnerung | Alerta | Avviso |
| Repeat | 반복 | 繰り返し | 重复 | 重複 | Repetir | Répéter | Wiederholen | Repetir | Ripeti |
| Category | 카테고리 | カテゴリー | 分类 | 分類 | Categoría | Catégorie | Kategorie | Categoria | Categoria |
| Overdue | 지난 할 일 | 期限切れ | 已过期 | 已過期 | Atrasados | En retard | Überfällig | Atrasadas | In ritardo |
| Morning summary | 아침 요약 | 朝のまとめ | 早间汇总 | 早晨摘要 | Resumen de la mañana | Résumé matinal | Morgenübersicht | Resumo da manhã | Riepilogo mattutino |
| Done | 완료 | 完了 | 完成 | 完成 | Hecho | Terminée (tâche) | Erledigt | Concluir (ação) / Concluída (estado) | Fatto |
| Undo | 실행 취소 | 元に戻す | 撤销 | 還原 | Deshacer | Annuler | Widerrufen | Desfazer | Annulla |

### More UI terms (the App Store listings name these too)

| English | 한국어 | 日本語 | 简体中文 | 繁體中文 | Español (LatAm) | Français | Deutsch | Português (BR) | Italiano |
|---|---|---|---|---|---|---|---|---|---|
| Icon | 아이콘 | アイコン | 图标 | 圖示 | Ícono | Icône | Symbol | Ícone | Icona |
| Category and icon | 카테고리와 아이콘 | カテゴリーとアイコン | 分类和图标 | 分類與圖示 | Categoría e ícono | Catégorie et icône | Kategorie und Symbol | Categoria e ícone | Categoria e icona |
| Time | 시간 | 時刻 | 时间 | 時間 | Hora | Heure | Uhrzeit | Horário | Orario |
| Weather (credit) | 날씨 | 天気 | 天气 | 天氣 | Clima | Météo | Wetter | Clima | Meteo |
| Daily | 매일 | 毎日 | 每天 | 每天 | Diario | Tous les jours | Täglich | Todo dia | Ogni giorno |
| Weekdays | 평일마다 | 平日 | 工作日 | 平日 | Entre semana | En semaine | Werktags | Dias úteis | Giorni feriali |
| Weekly | 매주 | 毎週 | 每周 | 每週 | Semanal | Toutes les semaines | Wöchentlich | Toda semana | Ogni settimana |
| Every 2 weeks | 2주마다 | 隔週 | 每两周 | 隔週 | Cada 2 semanas | Toutes les 2 semaines | Alle 2 Wochen | A cada 2 semanas | Ogni 2 settimane |
| Monthly | 매월 | 毎月 | 每月 | 每月 | Mensual | Tous les mois | Monatlich | Todo mês | Ogni mese |
| Sign in with Apple | Apple로 로그인 | Appleでサインイン | 通过 Apple 登录 | 使用 Apple 登入 | Iniciar sesión con Apple | Se connecter avec Apple | Mit Apple anmelden | Iniciar sessão com a Apple | Accedi con Apple |

## Store listings (docs/appstore/terminology.md)

The app's words win. Where a listing names a screen or control, it uses the term above. Decisions on that file's open points:

1. **es Tasks tab: Pendientes** (task: pendiente). The app does not use "tareas", so the es-MX listing's *Pendientes* matches.
   es-ES is a store-only voice and may keep "tareas" in prose, but it should name the tab "Pendientes".
2. **es icon: ícono** (LatAm spelling, as in "Categoría e ícono").
3. **de: Aufgaben** for the tab, counts and toasts. „To-dos“ is not used in the UI, so captions should say Aufgaben.
4. **ja: タスク** for the tab and single items. ToDo is not used in the UI; ToDoリスト is fine as a store-only name.
5. **Bead**: the UI never names the dot, so the bead words stay store-only.

Other differences between the listings and the UI, for the listings to follow where they name UI:
- **Event:** fr uses « événement », not « rendez-vous ». es uses evento (es-ES *cita* is store-only). pt-BR uses
  **evento** (Apple's own word; 2026-12-14: « compromisso » was too long for the Calendar day sentence, which then
  lost its beads), not « compromisso ».
- **Morning summary:** es « Resumen de la mañana », fr « Résumé matinal », pt-BR « Resumo da manhã »,
  it « Riepilogo mattutino ».
- **Weekdays:** ko is 평일마다, not 평일.
- **Weather credit:** it uses « Dati meteo » (meteo, as the listing has it).

## Notes per language

### 한국어 (ko)

- 해요체 throughout; buttons are short nouns or verbs (저장, 삭제, 실행 취소).
- Particles after a variable use markers resolved at run time: `을(를) 이(가) 은(는) 과(와) (으)로` (see README).
- Counters: 일정 N개, 할 일 N개.

### 日本語 (ja)

- Register: polite です/ます in sentences, toasts and VoiceOver hints; buttons, chips and row labels are nouns or short verb forms (保存, 削除, 元に戻す, 完了にする). Headline fragments such as 「%lld件完了、」「残り%lld件。」 stay noun-style.
Counters: 件 for both events and tasks — 予定3件, タスク2件. Other categories use 個 (カテゴリー); repeat counts use 回.
Tasks = タスク (tab, counts, buttons). The listing uses ToDo in the name and promo text but タスク in the body; タスク is shorter and reads better in UI and in counts (ToDo2件 looks awkward). Store and app still match on 予定・タスク・いつか・朝のまとめ・カテゴリー・通知・繰り返し.
Alert = 通知 (like the listing and iOS Calendar's Japanese UI); Invitation = 出席依頼; read-only = 読み出し専用 (Apple's terms). Sign in with Apple = Appleでサインイン; Settings paths use 設定 › ユーザ名 › … as Apple's Japanese docs write them.
Headlines: {day}は … あります／ありました。 Weather: today 「です／降りそうです」, other days forecast-style 「でしょう」. Day phrases have no particle (今日／明日／日曜日／1月28日); the particle は sits in the templates. Toast titles use 「」.

### 简体中文 (zh-Hans)

- 称呼用“你”（与 Apple 中国和商店文案一致）；语气简洁、温和，句末用全角标点（。，：“”）。
量词：日程用“个”（3 个日程），待办用“项”（2 项待办）；数字/拉丁字母与汉字之间留一个半角空格（Apple 简体中文惯例）。
核心词与商店文案一致：日程、待办、以后再说、早间汇总、分类、通过 Apple 登录。商店描述里出现过一次“任务”，App 内统一用“待办”。
“Not now”译作“暂不”，避免与“以后再说”（Someday）撞词；“Later”分区译作“之后”。
Apple 官方用语：轻点（tap）、连按两下（VoiceOver 双击）、储存空间、屏幕使用时间、Apple 账户、复制（Duplicate）。

### 繁體中文 (zh-Hant)

- Register: 你 throughout (as Apple Taiwan); polite requests with 請. Taiwan vocabulary: 行事曆, 行程, 待辦, 設定, 週, 儲存, 帳號, 螢幕使用時間, 使用 Apple 登入, Apple 帳號.
Counters: events 個 (「3 個行程」), tasks 項 (「2 項待辦」), items 個項目; no plural dicts. Half-width space between CJK and digits/Latin, full-width punctuation, 「」 around titles in toasts.
Tasks tab = 待辦事項, a single task = 待辦. The listing sometimes says 任務; the UI uses 待辦 only, so the tab, counts and toasts all match.
Someday = 之後再說 (as in the listing). Because of it, the Tasks section 'Later' is 未來 and 'Not now' is 現在不要, so nothing sounds like Someday.
Undo = 還原 and OK = 好 (Apple zh-TW system terms); All day = 整日 (iOS Calendar zh-TW); Alert = 提醒 (Calendar's word; Apple's Reminders app is 提醒事項, which we don't use).
Every 2 weeks = 隔週, Weekdays = 平日, matching the listing's repeat list.

### Español (LatAm) (es)

- Register: tú throughout (never usted/vosotros); neutral LatAm vocabulary: agregar, clima, ícono, boleto, laptop, Configuración (iOS es-MX name; Spain iPhones say Ajustes).
Tasks = Pendientes / Task = pendiente, as in the listing name; tareas avoided so the app and store agree. Both evento and pendiente are masculine, so participles (Movido, Agregado, hechos, atrasados) agree for either.
Counters: plural dicts one/other/many for counts; '%lld done,' and 'summary.overdue' also given plural dicts for agreement (hecho/hechos).
Day phrases carry the article (el {weekday}, el {date}); weather uses Hace/Hará + sol/frío/calor, Está/Estará nublado, Va a llover/nevar.
Times avoid 'a las %@' (wrong for 1:00 → 'a la 1'): alerts use a comma ('El día anterior, 9:00 a.m.'), Due at → 'Hora límite: %@'.
Apple names: Iniciar sesión con Apple, cuenta de Apple, Tiempo en pantalla, Inicio de sesión y seguridad (es-MX iOS).

### Français (fr)

- Vouvoiement everywhere (buttons, toasts, VoiceOver); iOS names: Réglages, Temps d’écran, Se connecter avec Apple, compte Apple, Connexion et sécurité.
Event = « événement » (Apple Calendar term, counter « 3 événements »); the listing’s prose says « rendez-vous », which is too narrow for UI labels and counts. « Plans » kept as in the listing.
Alert = « alerte » (Apple Calendar’s word); the listing says « rappels » in marketing prose, but in the UI « Rappels » would collide with Apple’s Reminders app.
Someday = « Un jour », matching the listing (« un jour »); capitalised as a list name in toasts (« déplacée vers Un jour »).
Task toasts/states agree in the feminine (tâche: « terminée », « supprimée », « déplacée »); the generic editor toasts (event or task) use the default masculine (« Ajouté au … », « Déplacé au … », « « %@ » supprimé »).
Typography: NO-BREAK SPACE (U+00A0) inside « » and before ? ! : ; so they never wrap alone; typographic apostrophe ’.

### Deutsch (de)

- Register: du throughout (buttons, toasts, VoiceOver hints), like Apple's German copy and the listing; „…“ quotes in toasts; Apple's iOS terms: Mitteilungen, Bildschirmzeit, Sichern, Mit Apple anmelden, Apple Account, Einstellungen › dein Name › Anmelden & Sicherheit.
Core terms match the listing: Termin, Aufgabe, Kategorie, Erinnerung, Morgenübersicht, Irgendwann, Symbol (icon), Konto. The listing's marketing word „To-dos“ is kept out of the UI: tab, counts and toasts use „Aufgabe(n)“ (the listing body uses Aufgabe too).
Alert = „Erinnerung“ (as in the listing) rather than Apple Calendar's „Hinweis“; Undo = Apple's „Widerrufen“; „Auto“ (automatic icon) is spelled „Automatisch“ because „Auto“ is the Car icon in German.
Counts: one/other (Termin/Termine, Aufgabe/Aufgaben, Eintrag/Einträge); hours as „Std.“, short chips use SI „h“/„min“.
Headlines never start with {day} (the app doesn't capitalise it): day phrases carry the preposition („am Sonntag“, „am 28. Jan.“, „übermorgen“); calendar weekday lines use „Am {name} …“ so all seven (masculine) weekdays work.

### Português (BR) (pt-BR)

- Register: você, warm and everyday Brazilian ("Vamos lá.", "Nada marcado. O dia é todo seu."); Settings is "Ajustes", Sign in with Apple is "Iniciar sessão com a Apple", Screen Time is "Tempo de Uso", Apple Account is "Conta Apple" (Apple pt-BR names).
Event = "evento" (changed from "compromisso" on 2026-12-14, see the Event note above) and Task = "tarefa"; events that live in the user's other (system) calendars are called "eventos" in the calendar-access copy, matching the listing's "eventos dos calendários".
Counters: "%lld evento(s)" / "%lld tarefa(s)" with one/other/many; 0 takes "one" per CLDR. Plural dicts also added for "%lld done," (feita/feitas), "%lld to go." (pendente/pendentes) and the summary's overdue count.
Weekday slots: no article before weekdays (bare "segunda-feira"/"sábado", natural in BR speech; the day after tomorrow also uses the weekday, since the validator requires {weekday}) and Calendar weekday sentences use gender-free predicates ("parece leve", "está livre", "foi um dia corrido", "{name}: dia corrido.") so all seven days agree.
Done/Undo: actions are verbs ("Concluir", "Reabrir", "Desfazer"); task-state words are feminine (concluída, atrasadas) because they always refer to tarefas. Someday = "Algum dia" (listing's "algum dia").
Durations use "h"/"min" ("1 h 30 min", short "1h 30min"); weather words: sol, nublado, chover, nevar, frio, calor.

### Italiano (it)

- Register: tu everywhere (buttons, toasts, VoiceOver), friendly and tidy; Italian words over anglicisms.
Event = impegno (as in the listing: “impegni e attività”); “evento” only for entries of the user's other system calendars (permission prompt, Calendars page), matching the listing's “eventi dei calendari”.
Task = attività (invariable, feminine): counts “1 attività / 3 attività”; Tasks headline agrees in the feminine (“2 fatte, 3 da fare”). The listing's “cose da fare” is too long for UI, so attività is used throughout.
Someday = “Prima o poi” (from the listing's idee “prima o poi”); Undo and Cancel are both “Annulla”, as on iOS.
Gender-neutral constructions: toasts with a title use “Hai eliminato/completato/spostato “…””, no “Sei stato invitato”, “Ancora in piedi?” instead of sveglio/a; Calendar day sentences use “{name}: giornata piena.”, which works for all seven weekdays.
Today headlines keep {day} at the end (the template is not auto-capitalised); weekday day phrase is the bare weekday (“domenica”, also for the day after tomorrow: “dopodomani” has no {weekday} slot and the validator requires it), far dates “il {date}”.
