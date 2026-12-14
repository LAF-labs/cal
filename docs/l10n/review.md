# Native review list (v1)

The v1 translations of these 8 languages were written without a native speaker. Each section lists the strings the
translator was least sure of: what it says now and why it needs a look. Everything else still needs a
read-through in the app (the "다국어 점검" canvas page shows every main screen in every language).

Resolved during the merge (2026-12-14): `headline.day.in2` (the day after tomorrow) now uses the language's own word
(あさって, 后天, 後天, pasado mañana, après-demain, übermorgen, depois de amanhã, dopodomani); the slot check allows it.
Abbreviated dates no longer double the sentence's period, and CJK headlines no longer have spaces between template pieces.

## 日本語 (`ja`), 19 items

| Key | Now | Why |
|---|---|---|
| `headline.day.far` | {date} | {date} on its own (1月28日は…); check the system gives 1月28日 and not 1/28. |
| `headline.weather.cold.today` | {day}は*寒い*一日です。 | 「今日は寒い一日です。」 / hot: 「暑い一日です」 was chosen over the stiff 「寒いです」. Check the tone. |
| `headline.weather.clear.later` | {day}は*晴れ*でしょう。 | Other-day weather uses forecast-style 「でしょう」 (明日は晴れでしょう). Is it warm enough, or would 〜そうです read better? |
| `headline.schedule.both` | {day}は {events}、{tasks}あります。 | 「今日は ●●● 予定3件、○○ タスク2件あります。」 Check how it reads with the beads and where it wraps at 28 pt. |
| `day.light.future` | {name}はゆったりした日です。 | 「ゆったりした日です」 for a light day (1–3 items). Check the nuance against 余裕があります. |
| `day.open.future` | {name}は一日空いています。 | 「一日空いています」 for an empty day; past is 「静かな日でした」. |
| `summary.firstUp` | 最初は%2$@の「%1$@」です。 | No leading space in Japanese. Order: 最初は9:00の「タイトル」です。 |
| `summary.overdue` | 期限切れのタスクが%lld件あります。 | Second sentence 「期限切れのタスクが%lld件あります。」 follows 「…あります。」, so あります appears twice. |
| `From earlier` | 持ち越し | 「持ち越し」 for overdue tasks on Today; the Tasks tab section uses 期限切れ. Check whether the two should be the same word. |
| `Later` | 今後 | 「今後」 for tasks due after tomorrow (EN Later). |
| `alert.atTime` | 期限の時刻 | 「期限の時刻」 for a task alert at its due time. Check it fits the picker. |
| `Any time` | 時刻なし | 「時刻なし」 for a task with no time. |
| `Planning` | 予定 | Settings section title 「予定」 (EN Planning). Alternative: プランニング. |
| `Haptics` | 触覚フィードバック | 「触覚フィードバック」 might be long for a row with a toggle; 触覚 alone is shorter. |
| `Make it yours.` | あなた好みに整えましょう。 | 「あなた好みに整えましょう。」 / named 「%@さん好みに整えましょう。」 for the Settings headline. |
| `category.home` | 家 | Built-in category 「家」; 自宅 or 暮らし are alternatives. |
| `Book flights to Lisbon` | 沖縄行きの航空券を予約 | Samples lightly localised: Lisbon → 沖縄, Sam/Priya/Mateo/Idris → 美咲/由佳/健太さん/大輝, Lumen → ルーメン社. |
| `Step %1$lld of %2$lld` | ステップ %1$lld/%2$lld | VoiceOver 「ステップ 1/3」. Check how VoiceOver reads the slash. |
| `greeting.afternoon` | こんにちは。 | Good afternoon → 「こんにちは。」, Good evening → 「こんばんは。」 (Japanese has no closer equivalent). |

## 简体中文 (`zh-Hans`), 17 items

| Key | Now | Why |
|---|---|---|
| `headline.day.week` | {weekday} | 过去和未来一周内都显示“星期X”；中文句子本身不分时态，请确认“星期一有 3 个日程。”用于过去日期时不会误解。 |
| `headline.schedule.both.past` | {day}有 {events} 和 {tasks}。 | 过去时与现在时同文（“昨天有……”），中文靠 {day} 体现时间；如需更明显可改为“{day}共有……”。 |
| `headline.schedule.both` | {day}有 {events} 和 {tasks}。 | “和”作为独立灰色词放在两组圆珠之间、“。”贴在待办计数后；请在真机上看 28 pt 两行是否放得下（尤其 {day} 为“1月28日”时）。 |
| `headline.weather.clear.today` | {day}天气*晴朗*。 | 晴用“天气晴朗”，多云用“多云”，冷/热用“很冷/很热”（未来加“会”），雨雪用“可能下雨/下雪”；请确认语感统一。 |
| `day.light.past` | {name}过得挺轻松。 | “{name}过得挺轻松。”/“{name}很清闲。”/“{name}安排得很满。”请确认过去日的三档描述自然。 |
| `day.open.future` | {name}全天空闲。 | “{name}全天空闲。”用于今天/明天/星期X；确认语气是否足够温和。 |
| `summary.firstUp` | 第一个日程：%2$@ %1$@。 | 无前导空格；格式“第一个日程：上午9:00 团队例会。”请确认时间与标题的顺序和标点。 |
| `alert.atTime` | 准时 | 待办到点提醒译作“准时”，与日程的“开始时”区分；确认是否清楚。 |
| `To remove Cal from your Apple Account too, open Settings › your name › Sign-In & Security › Sign in with Apple.` | 如需同时从你的 Apple 账户中移除 Cal，请前往“设置” › 你的姓名 › 登录与安全性 › 通过 Apple 登录。 | 请对照当前 iOS 简体中文核对路径名“登录与安全性”。 |
| `sample.Holidays` | 中国大陆节假日 | 用 Apple 订阅日历的名称“中国大陆节假日”，确认与系统一致。 |
| `Coffee with Sam` | 和小杨喝咖啡 | 示例人名已本地化：Sam→小杨、Mateo→陈明、Idris→乐乐、Priya→佳佳；Lumen、里斯本保留。确认截图观感。 |
| `none to go.` | 一项不剩。 | 与前半句拼成“已完成 3 项，一项不剩。”；确认读起来顺。 |
| `Later` | 之后 | 明天之后的待办分区译作“之后”，以免与“以后再说”混淆；确认是否清楚。 |
| `From earlier` | 之前未完成 | “今天”页面中过期待办的小标题译作“之前未完成”；Tasks 页同类分区用“已过期”，确认是否需要统一。 |
| `Duplicate` | 复制 | 按 Apple 简体中文惯例 Duplicate=复制（Copy=拷贝）；确认用户不会误解。 |
| `Sign in, if you like.` | 想登录的话，也可以。 | 引导页标题“想登录的话，也可以。”略口语，可考虑“登录（可选）。” |
| `Your other plans, alongside.` | 其他安排，一并呈现。 | 标题“其他安排，一并呈现。”略书面，确认语气。 |

## 繁體中文 (`zh-Hant`), 13 items

| Key | Now | Why |
|---|---|---|
| `headline.day.far` | {date} | Uses the system {date}; check that zh-Hant gives 「1月28日」 with no weekday or spaces, so 「1月28日可能會下雨。」 reads well. |
| `headline.schedule.both` | {day}有 {events}、{tasks}。 | 「今天有 ●●● 3 個行程、○○ 2 項待辦。」: check spacing before the beads, and that 、 stays attached to the event count when the line wraps. |
| `events.beforeTasks` | %@、 | Calendar sentence joins counts with 、 and leaves 'and' empty: 「今天行程滿滿。●● 2 個行程、○ 1 項待辦。」 Check the joined result on device. |
| `day.light.future.weekday` | {name}很輕鬆。 | {name} is the system weekday (星期二). Check the day sentences with all seven days (「星期二很輕鬆。」, 「星期六整天有空。」). |
| `headline.weather.rain.today` | {day}可能會*下雨*。 | Rain and snow say 可能會 (it may), since the trigger is a 40% or higher chance. Check that this is not too hedged against the English 'It’ll rain'. |
| `greeting.evening` | 晚安。 | 晚安 works as 'good evening' in Taiwan but also means 'good night'. Check it reads right around 18:00. |
| `Later` | 未來 | Section for tasks after tomorrow = 未來, kept apart from 之後再說 (Someday). Check it reads naturally next to 已過期/今天/明天. |
| `From earlier` | 先前未完成 | Overdue section on the Today card = 先前未完成. Check the tone; 已過期 is used in the Tasks tab. |
| `Fresh start.` | 準備出發。 | Greeting when nothing today is done yet = 準備出發 (and 開了個好頭 / 全部完成！ for the other states). Check the warmth. |
| `Call Grandma` | 打電話給阿嬤 | Sample uses Taiwanese 阿嬤; Hong Kong users would say 嫲嫲. Screenshots only. |
| `sample.Holidays` | 台灣國定假日 | 台灣國定假日 for the sample holiday calendar. The same zh-Hant ships to the Hong Kong and Macau storefronts. |
| `alert.atTime` | 準時 | Task alert at its due time = 準時. Check that it's clear in the alert picker next to 「10 分鐘前」. |
| `To remove Cal from your Apple Account too, open Settings › your name › Sign-In & Security › Sign in with Apple.` | 如要同時從 Apple 帳號移除 Cal，請前往「設定」›「你的名稱」›「登入與安全性」›「使用 Apple 登入」。 | Check the current iOS zh-TW labels: 你的名稱 / 登入與安全性 / 使用 Apple 登入 / Apple 帳號. |

## Español (LatAm) (`es`), 17 items

| Key | Now | Why |
|---|---|---|
| `Settings.` | Configuración. | Uses iOS es-MX 'Configuración' everywhere (listing too); Spain iOS calls the app 'Ajustes'. Confirm one term is acceptable for Spain users. |
| `headline.day.far` | el {date} | 'el {date}' assumes the system short date reads like '28 ene' → 'Hará sol el 28 ene.' Check it reads naturally. |
| `day.full.future` | {name} tienes el día lleno. | Named-day sentences use 'tienes' ('Hoy tienes el día lleno', 'Mañana tienes el día libre'); weekday variants use a colon form ('Martes: día lleno.') to avoid article/capitalisation issues. Check the pair feels consistent. |
| `day.light.future` | {name} se ve relajado. | Light day = 'se ve relajado' / 'fue un día relajado', kept distinct from open past 'fue un día tranquilo'. Confirm the nuance. |
| `Moved to %@` | Movido para %@ | 'Movido para %@' chosen because %@ can be 'el viernes' ('a el' would break). Check 'Movido para mañana / para el viernes' reads fine; same for 'Agregado para %@'. |
| `%lld to go.` | one: %lld pendiente. / other: %lld pendientes. / many: %lld pendientes. | Tasks headline reads '¡Buen comienzo! 2 hechos, 3 pendientes.' / '3 hechos, ninguno pendiente.' Confirm natural. |
| `Fresh start.` | Todo por delante. | 'Todo por delante.' for 'Fresh start' (nothing done yet). Alternative: 'Día nuevo.' |
| `greeting.stillUp` | ¿Aún sin dormir? | '¿Aún sin dormir?' used to stay gender-neutral (¿Sigues despierto/a? would need gender). |
| `greeting.evening` | Buenas noches. | 'Buenas noches' doubles as good night; check it fits the hour the app switches to evening. |
| `alert.allDay.sameDay` | El mismo día, %@ | All-day alert times use a comma ('El mismo día, 9:00 a.m.') instead of 'a las' to avoid 'a las 1:00'. Confirm acceptable. |
| `summary.firstUp` |  Primero: %1$@, %2$@. | ' Primero: %1$@, %2$@.' (title, time) avoids 'a las'. Check it reads well in the notification. |
| `%@ left` | Termina en %@ | 'Termina en %@' used instead of 'Quedan %@' to avoid singular/plural mismatch with '1 hora 5 min'. |
| `Haptics` | Vibración | 'Vibración' chosen for brevity over Apple's 'Respuesta háptica'. |
| `View only` | Solo lectura | Translated as 'Solo lectura' (same as Read only); 'Add only' = 'Solo agregar'. Check the pair is clear for calendar access levels. |
| `Farmers market` | Mercado local | 'Mercado local' is neutral; Mexico would say tianguis, other countries feria. Sample only. |
| `sample.Holidays` | Días festivos de México | Mexico chosen as main country: 'Días festivos de México'. |
| `Car` | Automóvil | 'Automóvil' (icon name) avoids coche/carro/auto regional split and the clash with the 'Auto' icon option. |

## Français (`fr`), 14 items

| Key | Now | Why |
|---|---|---|
| `greeting.afternoon` | Bon après-midi. | « Bon après-midi » is strictly a parting wish in French; check it reads fine as a greeting/notification title (alternative: « Bonjour. »). |
| `Moved “%@” to Someday` | « %@ » déplacée vers Un jour | « Un jour » as a list name inside a sentence (« déplacée vers Un jour ») — confirm it is not misread as « one day ». |
| `Added to Someday` | Ajouté à Un jour | Same « Un jour » list-name question; generic masculine « Ajouté » also covers tasks. |
| `Deleted “%@”` | « %@ » supprimé | Editor toast for an event OR a task: masculine « supprimé » is wrong for tasks (« supprimée »). Accept the default masculine or split the key by type. |
| `day.full.past` | {name}, journée bien remplie. | Calendar day sentences use « {name}, journée … » (verbless, works for all weekdays and Aujourd’hui/Demain/Hier); check the past variants (« bien remplie », « tranquille », « calme ») read as past enough. |
| `Move all to today` | Tout à aujourd’hui | Very short button; « Tout à aujourd’hui » is compact but slightly elliptical. Alternative « Tout reporter » if it fits. |
| `headline.weather.rain.today` | Il va *pleuvoir* {day}. | Rain/snow is « likely » (≥40 %); « Il va pleuvoir » states it firmly. Alternative « Risque de pluie {day}. » if a softer forecast is preferred. |
| `headline.weather.cloudy.today` | Il fait *gris* {day}. | « Il fait gris » chosen as the everyday word for cloudy (vs « nuageux »/« couvert »); confirm tone. |
| `Not done` | À faire | Swipe action on a ticked task rendered as « À faire » (back to to-do) next to « Terminée »; check it reads as an action. |
| `After a number of times` | Après un nombre de fois | Repeat-end option « Après un nombre de fois » is clear but a bit clunky; alternatives welcome. |
| `Name in greetings` | Prénom affiché | Settings row shortened to « Prénom affiché » to fit beside its value. |
| `New events go to` | Calendrier par défaut | Rendered with Apple’s setting name « Calendrier par défaut » rather than a literal phrase. |
| `Nice to meet you, %@.` | Bienvenue, %@. | « Enchanté » would force a gender on the app; « Bienvenue, %@. » used instead. |
| `sample.Holidays` | Jours fériés en France | « Jours fériés en France » — check against the name the system holiday calendar uses on French iPhones. |

## Deutsch (`de`), 19 items

| Key | Now | Why |
|---|---|---|
| `headline.schedule.both` | {events} und {tasks} {day}. | Verbless „●●● 3 Termine und ○○ 2 Aufgaben heute.“ keeps English length (two lines at 28 pt); a native may prefer „Du hast heute …“, but that runs to three lines. Same question for the .events/.tasks/.past variants. |
| `headline.schedule.none.past` | *Nichts* geplant {day}. | „Nichts geplant gestern.“ is the same verbless form as present; check it reads well for past days („… am Montag.“). |
| `headline.weather.rain.today` | Es gibt {day} *Regen*. | „Es gibt heute Regen.“ for ≥40 % chance: no hedge like „wohl“; check it isn't too certain. |
| `headline.day.far` | am {date} | Relies on the system short date („28. Jan.“) giving „am 28. Jan.“; check the locale's dayMonth output. |
| `headline.temperatures` | Max. {high} · Min. {low} | „Max. 12° · Min. 3°“ chosen over „Höchst/Tiefst“ for length. |
| `day.light.future.weekday` | Am {name} ist wenig los. | Weekday lines use „Am {name} ist wenig los.“; with long weekdays („Am Donnerstag ist wenig los.“) check it still fits two lines with the counts. |
| `day.open.future` | {name} ist alles frei. | „Heute ist alles frei.“ for „wide open“; check tone („frei“ could suggest a day off). |
| `Added to %@` | Für %@ eingetragen | %@ is a short date (e.g. „Fr., 30. Jan.“) → „Für Fr., 30. Jan. eingetragen“; check it reads naturally in the toast. |
| `Auto` | Automatisch | Translated „Automatisch“ (not „Auto“) because the Car icon is „Auto“ in German; check the chip width. |
| `At` | Um | Label „Um“ for the task time row: confirm it reads well where it appears. |
| `Any time` | Ohne Uhrzeit | „Ohne Uhrzeit“ for a dated task without time; confirm chip context. |
| `To remove Cal from your Apple Account too, open Settings › your name › Sign-In & Security › Sign in with Apple.` | Um Cal auch aus deinem Apple Account zu entfernen, öffne Einstellungen › dein Name › Anmelden & Sicherheit › Mit Apple anmelden. | Check iOS German path names: „Anmelden & Sicherheit“, „Mit Apple anmelden“, and „Apple Account“. |
| `Default alert` | Standarderinnerung | „Standarderinnerung“ is long for a Settings row beside a value like „15 Min. vorher“; check fit. |
| `Make it yours.` | Ganz wie du magst. | Rendered freely as „Ganz wie du magst.“ (Settings headline). |
| `Nice to meet you, %@.` | Freut mich, %@. | Shortened to „Freut mich, %@.“ instead of the longer „Schön, dich kennenzulernen“. |
| `From earlier` | Liegen geblieben | Idiomatic „Liegen geblieben“ for overdue tasks on Today; check tone. |
| `Fresh start.` | Auf geht’s. | „Auf geht’s.“ for nothing done yet (with „0 erledigt, 3 offen.“ after it). |
| `Team sync` | Jour fixe | Localised as „Jour fixe“ (and „Jour-fixe-Protokoll schicken“ for the recap) to feel German-office natural. |
| `Undo` | Widerrufen | „Widerrufen“ (Apple) vs the more app-common „Rückgängig“: confirm preference for the toast button. |

## Português (BR) (`pt-BR`), 20 items

| Key | Now | Why |
|---|---|---|
| `headline.day.week` | {weekday} | Bare weekday with no article ("3 compromissos segunda-feira.", "Vai chover sábado.") avoids na/no gender clash; check it reads natural, especially in past sentences. |
| `headline.day.far` | em {date} | "em {date}" gives "Vai fazer sol em 28 de jan."; some may prefer "dia {date}". |
| `headline.schedule.none` | *Nada* marcado {day}. | "*Nada* marcado {day}." – with no preposition allowed (it sits in the day phrase), "Nada marcado amanhã" instead of "para amanhã"; check it sounds fine. |
| `day.open.future` | {name} está livre. | "Hoje está livre." / "Amanhã está livre." – check this reads as 'nothing planned' and not odd. |
| `day.full.future.weekday` | {name}: dia corrido. | Weekday variant uses "{name}: dia corrido." (gender-free) while Today/Tomorrow say "vai ser corrido"; check the mix is acceptable. |
| `day.open.past.weekday` | {name} foi um dia tranquilo. | "Sábado foi um dia tranquilo." vs "Ontem foi tranquilo." – confirm natural for all seven weekdays (system gives "segunda-feira" etc.). |
| `greeting.stillUp` | Ainda de pé? | "Ainda de pé?" chosen because "Ainda acordado?" is gendered; check tone late at night. |
| `Fresh start.` | Vamos lá. | Rendered as "Vamos lá." (no natural short pt-BR for 'fresh start'); check it fits the Tasks headline mood. |
| `Deleted “%@”` | Apagado: “%@” | Generic masculine "Apagado: “%@”" for an event or a task title; check acceptable (task/category toasts use explicit "Tarefa apagada"/"Categoria apagada"). |
| `Added to %@` | Adicionado em %@ | "Adicionado em sex., 30 de jan." and "Movido para …" use generic masculine participles; check against the actual short-date format. |
| `To remove Cal from your Apple Account too, open Settings › your name › Sign-In & Security › Sign in with Apple.` | Para remover o Cal também da sua Conta Apple, abra Ajustes › seu nome › Início de Sessão e Segurança › Iniciar Sessão com a Apple. | Verify current iOS pt-BR names: "Início de Sessão e Segurança" and "Iniciar Sessão com a Apple" in that path. |
| `Haptics` | Retorno tátil | "Retorno tátil" follows Apple pt-BR; "Vibração" is shorter and more colloquial. |
| `iCloud sync` | Sincronização iCloud | "Sincronização iCloud" plus a value like "Inicie sessão no iCloud" may wrap on a 375 pt row. |
| `Teal` | Verde-água | Colour names "Verde-água" (Teal) and "Ardósia" (Slate) – check they match the swatches. |
| `Travel` | Trajeto | Icon category rendered "Trajeto" (commute, as Korean 이동) – confirm intended meaning vs "Viagem" (Trip). |
| `From earlier` | Ficou para trás | "Ficou para trás" as the overdue section on Today; check tone vs Tasks' "Atrasadas". |
| `Yoga` | Ioga | "Ioga" (dictionary form) vs "Yoga" (common in studios); also used in sample "Ioga com a Carol". |
| `Renew parking permit` | Renovar a CNH | Localised to "Renovar a CNH" (driver's licence) since residential parking permits aren't common in Brazil; samples also swap names (Bia, Carol, Mateus, Davi). |
| `Due at %@` | Até as %@ | Task reminder body "Até as %@" – check vs "Prazo: %@". |
| `%lld to go.` | one: %lld pendente. / other: %lld pendentes. / many: %lld pendentes. | Tasks headline "2 feitas, ○○○ 3 pendentes." – check the two counted parts read well together. |

## Italiano (`it`), 16 items

| Key | Now | Why |
|---|---|---|
| `headline.day.far` | il {date} | “il {date}” – elision is wrong for 1, 8, 11 (“il 8 gen” should be “l’8 gen”); is this acceptable or should we drop the article? |
| `toast.movedToDate` | Hai spostato “%@” al {date} | Same elision issue: “al {date}” gives “al 8 gen” instead of “all’8 gen”. |
| `until %@` | fino al %@ | Same elision issue: “fino al %@” with 1/8/11 (“fino all’8 gen”). |
| `headline.weather.clear.today` | C’è il *sole* {day}. | Today headlines can't start with {day} (no auto-capitalisation), so “C’è il sole oggi.” rather than the more natural “Oggi c’è il sole.” – check all weather/schedule templates read well with oggi/domani/domenica/il 28 gen. |
| `headline.schedule.both` | {events} e {tasks} {day}. | Verbless “3 impegni e 2 attività oggi.” (also used for past days, no tense marking) – natural enough as a headline? |
| `day.full.past` | {name}: giornata piena. | Past Calendar sentences are verbless (“Ieri: giornata piena.”) to avoid gender agreement with weekdays; OK, or prefer a past-tense form? |
| `Added to %@` | Aggiunto a %@ | “Aggiunto a ven 30 gen” / “Spostato a …” use default masculine for both events and tasks, and “a + date” – natural? |
| `Added to Someday` | Aggiunto a Prima o poi | “Aggiunto a Prima o poi” / “in Prima o poi” – list name as a destination reads a little odd; better phrasing? |
| `summary.firstUp` |  Si comincia con %1$@ alle %2$@. | “Si comincia con %1$@ alle %2$@.” – “alle 1:00” should be “all’1:00”; acceptable since rare? |
| `%lld done,` | one: %lld fatta, / other: %lld fatte, / many: %lld fatte, | Tasks headline “2 fatte, 3 da fare.” / “nessuna da fare.” – check flow with “Bell’inizio.” / “Si comincia.” / “Tutto fatto!”. |
| `Fresh start, %@.` | Si comincia, %@. | “Fresh start” rendered as “Si comincia.” – warm enough? |
| `Reopen the app to turn on` | Riapri l’app per attivarla | “Riapri l’app per attivarla” as a Settings row value – length on a 375 pt row next to “Sincronizzazione iCloud”. |
| `Off` | No | “Off” as “No”, the way iOS Settings shows switches that are off – confirm vs “Disattivato”. |
| `Sign out of Apple?` | Vuoi scollegarti da Apple? | “Vuoi scollegarti da Apple?” for “Sign out of Apple?” – check against Apple's wording. |
| `Team check-in` | Punto con il team | Sample titles lightly localised (Sara, Matteo, permesso ZTL, Aperitivo icon name); “Punto con il team” for Team check-in – natural? |
| `At` | Ora | “At” (panel label, Korean uses “time”) rendered as “Ora”; Hour picker is also “Ora” and the Time chip “Orario” – check these don’t clash on screen. |

## Today weather headline (added 2026-12-14)

The new weather + event-count headline (`weather.full.*`, `weather.short.*`, `headline.events.*`, `headline.schedule.*`) and the Notifications row. Rules: docs/weather-copy.md. `weather.short.*` must fit one line at 375 pt.

### Japanese (ja)
- `weather.short.colder.later` = '*{day}は{n}度ダウン。*': Used 「{n}度ダウン／アップ」 (weather-news style) for later days so it fits one line with a date; 「下がります」 would be ~12 chars. OK in tone?
- `headline.events.busy.today` = '{events}、充実した一日です。': Busy day rendered as 「充実した一日」 (warm, positive) rather than 「忙しい一日」; confirm it reads naturally after 予定4件.
- `weather.short.rain.maybe.later` = '*{day}は雨かも。*': 「{day}は雨かも。」 is casual (not です/ます) to fit one line; today's version is fully polite.
- `weather.short.rain.evening.today` = '*夜から雨の予報です。*': Evening (18–24 h) rendered as 夜から; tonight line is 今夜. Check the two don't feel redundant.
- `Today’s plan every morning at %@, plus your alerts` = '毎朝%@に今日の予定と、通知をお届け': Subtitle wording 「毎朝%@に今日の予定と、通知をお届け」; alternative 「毎朝%@の朝のまとめと通知」 if 朝のまとめ should appear.

### Chinese (Simplified) (zh-Hans)
- `headline.events.few` = '安排了 {events}。': “安排了 {events}。” chosen over “有 {events}。” for a calmer feel; check it reads naturally under the weather line.
- `weather.short.heatWave.today` = '*今天高温酷热。*': Heat wave rendered as 高温酷热 to stay distinct from Hot (很热); 热浪 felt too literal for mainland users.
- `weather.full.warmNight.today.1` = '*今晚闷热*，睡前让房间凉快些。': KO 열대야 has no everyday mainland equivalent; used 今晚闷热.
- `weather.short.colder.later` = '*{day}降温 {n} 度。*': Degrees written as “{n} 度” (not °) to read naturally in both °C and °F; confirm.
- `Today’s plan every morning at %@, plus your alerts` = '每天 %@ 推送今日安排及你的提醒': Dropped 早上 because %@ already shows 上午7:30 in 12-hour time.

### Chinese (Traditional) (zh-Hant)
- `weather.full.bitterCold.today.1` = '*寒流來襲。*今天記得多穿幾層。': Bitter cold rendered with 寒流來襲 (Taiwan's everyday word for a cold snap); also used in short/tomorrow/later lines.
- `weather.short.warmNight.today` = '*今晚很悶熱。*': Warm night = 今晚很悶熱 rather than 熱帶夜; check it reads natural for Taiwan.
- `weather.short.heatWave.today` = '*今天熱浪來襲。*': Heat wave = 熱浪來襲; CWA wording is 高溫, but 熱浪 is common in everyday Taiwanese usage.
- `headline.events.busy.today` = '{events}，充實的一天。': 'A full day' = 充實的一天 (warm, not 忙碌) — confirm tone.

### Spanish (es)
- `weather.short.firstSnow.later` = '*Primera nevada {day}.*': "Primera nevada pasado mañana." runs ~29 chars; may wrap to two lines on 375 pt. No shorter natural phrasing kept the meaning.
- `weather.short.heatWave.later` = '*Calorón {day}.*': Used colloquial "Calorón" to fit one line ("Ola de calor pasado mañana" is 27 chars). Check it is not too casual for a heat warning.
- `weather.short.rain.heavy.later` = '*Aguacero {day}.*': "Aguacero" (downpour) chosen for length instead of "Lluvias fuertes"; confirm it reads right for a whole day of heavy rain.
- `weather.short.rain.evening.today` = '*Lluvia por la noche.*': Evening (18–24 h) and tonight both land on "noche" in Spanish: "Lluvia por la noche" vs "Lluvia esta noche".
- `Today’s plan every morning at %@, plus your alerts` = 'El plan del día a las %@ y tus alertas': Dropped "every morning" to stay short; the row sits under "Todos los días" so the daily sense is kept.

### French (fr)
- `weather.short.firstSnow.later` = '*Première neige {day}.*': « Première neige après-demain. » is 28 chars, over one line; fine for demain/weekday. Shorter option needed if it wraps.
- `weather.short.rain.maybe.later` = '*Pluie possible {day}.*': Same: 27 chars with « après-demain »; « Pluie possible samedi. » fits.
- `weather.short.colder.later` = '*{n}° de moins {day}.*': « 8° de moins après-demain. » is ~25 chars; if it wraps, « Chute de {n}° {day}. » is the fallback.
- `headline.events.busy.later` = '{events}, journée bien remplie en vue.': « ●●● 3 événements, journée bien remplie en vue. » may run to two lines; « en vue » marks the future day.
- `Today’s plan every morning at %@, plus your alerts` = 'Résumé matinal à %@ et vos alertes': Used the glossary term « Résumé matinal » (morning summary) instead of a literal « Le programme du jour chaque matin à… » to stay short.

### German (de)
- `weather.short.firstSnow.later` = '*{day} erster Schnee.*': „Am Donnerstag erster Schnee.“ ≈ 28 chars, may overflow one line; dropping „erster“ would fit but reads like plain snow.
- `weather.short.rain.maybe.later` = '*{day} Regen möglich.*': „Am Donnerstag Regen möglich.“ ≈ 28 chars; shortest natural German for ‘might rain’. Alternative: „{day} Regen?“
- `weather.short.mild.later` = '*{day} herrlich.*': „Morgen herrlich.“ is clipped telegram style; „schönes Wetter“/„Traumwetter“ were too long for one line.
- `weather.short.clear.later` = '*{day} sonnig.*': All {day} templates put {day} first: German short dates end in a period („am 28. Dez.“), so ending on {day}. would print „Dez..“.
- `headline.schedule.events.past` = '{day} hattest du {events}.': Rephrased with past tense („Gestern hattest du ●● 2 Termine.“) instead of EN’s „2 Termine gestern.“
- `Today’s plan every morning at %@, plus your alerts` = 'Tagesplan um %@ und deine Erinnerungen': ‘every morning’ dropped to stay ≤ 40 chars; the time already implies it.

### Portuguese (Brazil) (pt-BR)
- `weather.short.rain.maybe.later` = '*Pode chover {day}.*': pt-BR headline.day.in2 is 'depois de amanhã' (16 chars), so with it the short later lines run ~25–29 chars (Pode chover / Chuva forte / Muito frio / Esquenta {n}° / Tempo bom + depois de amanhã) and may wrap. Suggest pt-BR in2 = '{weekday}' like EN; then every short line is ≤ 26 chars (EN parity).
- `weather.short.clear.later` = '*Sol {day}.*': {day} far = 'em {date}' and pt-BR {date} is '28 de dez.', so every '{day}.' template ends 'dez..' (double period). Same in other langs with abbreviated months (es/fr/de); best fixed in code (collapse '..').
- `weather.short.firstSnow.later` = '*1ª neve {day}.*': '1ª neve' to fit one line ('Primeira neve' + weekday/date is ~28 chars). OK in a headline?
- `weather.short.heatWave.later` = '*Calorão {day}.*': 'Calorão' (colloquial) for heat wave because 'Onda de calor {day}' is too long; today line keeps 'Onda de calor hoje.'
- `weather.full.rain.allDay.today.1` = '*Chove e para o dia todo.*': 'Chove e para o dia todo' = colloquial for 'rain on and off all day'.

### Italian (it)
- `weather.short.heatWave.later` = '*Gran caldo {day}.*': Short lines use “Gran caldo” for heat wave (“Ondata di caldo” does not fit one line); full lines keep “Ondata di caldo”. OK?
- `weather.short.rain.afternoon.tomorrow` = '*Domani pomeriggio piove.*': 24–25 chars, same length as EN; fits only if 28 pt allows it. Alternative: “Pioggia domani pom.” (abbreviation, avoided).
- `weather.short.rain.heavy.later` = '*Piove forte {day}.*': With {day} = a long date (“il 28 dicembre”) this may exceed one line; depends on how {date} is formatted.
- `headline.schedule.events.past` = '{events} {day}.': No past-tense verb (“c’erano” would agree with the count after the slot); reads “● 2 impegni ieri.” like EN.
- `Today’s plan every morning at %@, plus your alerts` = 'Riepilogo ogni mattina alle %@ e avvisi': Uses the glossary term “Riepilogo” (morning summary) instead of a literal “piano di oggi” to stay ≤ 40 chars.
