#!/usr/bin/env python3
"""Builds the canvas page "온보딩 시안" (onboarding proposal) for the Cal canvas.

    python3 -I build_onboarding.py <out_root> <font_blob_url> [live canvas.json]

Writes <out_root>/project/OB-*.dc.html and, when a live canvas.json is given, the merged index
<out_root>/project/canvas.json (page `onboarding`, inserted after `proposal`; every other entry kept).
Phones are HTML/CSS mock-ups; frames of a storyboard are the same markup frozen at a time `--t`
(CSS animations paused with a negative delay), so the stills and the player share one motion.
"""
import html, json, math, sys, os

OUT = sys.argv[1]
FONT = sys.argv[2]
LIVE = sys.argv[3] if len(sys.argv) > 3 else None
PROJ = os.path.join(OUT, 'project')
os.makedirs(PROJ, exist_ok=True)
E = html.escape


# ---------------------------------------------------------------- springs → CSS linear()

def spring(response, damping, n=44):
    w0 = 2 * math.pi / response
    z = damping
    wd = w0 * math.sqrt(1 - z * z)
    x = lambda t: 1 - math.exp(-z * w0 * t) * (math.cos(wd * t) + (z * w0 / wd) * math.sin(wd * t))
    T, t = 0.0, 0.0
    while t < 4:
        if abs(1 - x(t)) > 0.003:
            T = t
        t += 0.002
    T = round(T + 0.02, 2)
    pts = [f"{x(T * i / n):.3f}" for i in range(n + 1)]
    pts[-1] = '1'
    return T, 'linear(' + ','.join(pts) + ')'


SOFT = spring(0.5, 0.86)     # text, cards, step change
BEAD = spring(0.38, 0.6)     # beads, sun, check
MORPH = spring(0.55, 0.82)   # step 2 matched geometry
DROP = spring(0.45, 0.72)    # notification banner

# ---------------------------------------------------------------- copy

L = {
 'ko': dict(
  lang='ko', skip='건너뛰기', cont='계속', of='{n}단계 중 {i}단계',
  t1='하루를 한 문장으로.', b1='날씨와 일정, 할 일을 한 줄로 읽어요. 색 점은 일정, 동그라미는 할 일이에요.',
  weather=['햇살', '좋은', '날이에요.'],
  sched=[('m', '오늘은'), ('beads',), ('s', '일정 3개,'), ('rings',), ('n', '할 일 ', '5', '4', '개'), ('m', '있어요.')],
  wk='일월화수목금토', wkStart=6, today=2,
  t2='세 화면이면 충분해요.', b2='같은 일정과 할 일을 지금, 한 달, 목록으로 봐요.',
  tabs=['오늘', '캘린더', '할 일'],
  caps=['오늘 · 지금 할 일을 한눈에', '캘린더 · 한 달을 훑고 날짜를 눌러요', '할 일 · 날짜 없는 할 일까지 한곳에'],
  ev=[('아침 산책', '오전 7:30'), ('팀 싱크', '오전 9:00'), ('점심 약속', '오후 12:30')],
  tk=['세탁물 찾기', '보고서 보내기', '엄마께 전화'], month='12월',
  t3='쓰던 캘린더도 함께.', b3='iPhone 캘린더 앱의 일정을 Cal에서 함께 보고 고칠 수 있어요.',
  src='iPhone 캘린더', chips=['개인', '회사', '가족'],
  connect='캘린더 연결', later='나중에', done3='캘린더 3개를 연결했어요.', denied3='설정에서 언제든 켤 수 있어요.',
  al3t='‘Cal’이(가) 사용자의 캘린더에 전체 접근하도록 허용하겠습니까?',
  al3b='다른 캘린더의 일정을 내 계획과 함께 보여 주고, 수정한 내용을 그 캘린더에 저장해요.',
  al3n='허용 안 함', al3y='전체 접근 허용',
  t4='마지막으로 두 가지.', apple='Apple로 로그인',
  appleNote='선택 사항이에요. 로그인하지 않아도 계획은 내 iCloud에 저장되고, 로그인해도 이메일은 공유되지 않아요.',
  appleDone='Apple 계정 연결됨', nt='알림', ns='매일 아침 7:30 오늘 계획 요약과 알림',
  bnT='팀 싱크', bnB='10분 뒤 · 오전 9:00', bnTime='지금',
  al4t='‘Cal’에서 알림을 보내고자 합니다.', al4b='알림에는 경고, 사운드 및 아이콘 배지가 포함될 수 있습니다.',
  al4n='허용 안 함', al4y='허용', start='시작하기'),
 'en': dict(
  lang='en', skip='Skip', cont='Continue', of='Step {i} of {n}',
  t1='Your day, in a sentence.', b1='Weather, plans and to-dos, read in one line. Dots are events; rings are tasks.',
  weather=['Clear', 'skies', 'all', 'day.'],
  sched=[('beads',), ('s', '3 events'), ('m', 'and'), ('rings',), ('n', '', '5', '4', ' tasks'), ('m', 'today.')],
  wk='SMTWTFS', wkStart=6, today=2,
  t2='Three views. That’s it.', b2='The same plans, seen now, by the month, and as a list.',
  tabs=['Today', 'Calendar', 'Tasks'],
  caps=['Today · what’s on, at a glance', 'Calendar · scan the month, tap a day', 'Tasks · dated or someday, all in one place'],
  ev=[('Morning walk', '7:30 AM'), ('Team sync', '9:00 AM'), ('Lunch with Mia', '12:30 PM')],
  tk=['Pick up laundry', 'Send the report', 'Call Mom'], month='December',
  t3='Bring your calendars.', b3='See and edit events from the Calendar app on your iPhone, right in Cal.',
  src='Calendar on iPhone', chips=['Personal', 'Work', 'Family'],
  connect='Connect calendars', later='Not now', done3='3 calendars connected.', denied3='You can turn this on in Settings any time.',
  al3t='Allow “Cal” full access to your calendars?',
  al3b='Cal shows events from your other calendars alongside your plans and saves changes you make to them.',
  al3n='Don’t Allow', al3y='Allow Full Access',
  t4='Two last things.', apple='Sign in with Apple',
  appleNote='Optional. Your plans stay in your own iCloud either way, and your email stays private.',
  appleDone='Signed in with Apple', nt='Notifications', ns='Today’s plan every morning at 7:30, plus your alerts',
  bnT='Team sync', bnB='In 10 min · 9:00 AM', bnTime='now',
  al4t='“Cal” Would Like to Send You Notifications', al4b='Notifications may include alerts, sounds and icon badges.',
  al4n='Don’t Allow', al4y='Allow', start='Start planning'),
 'de': dict(
  lang='de', skip='Überspringen', cont='Weiter', of='Schritt {i} von {n}',
  t1='Dein Tag in einem Satz.', b1='Wetter, Termine und Aufgaben in einer Zeile. Punkte sind Termine, Ringe sind Aufgaben.',
  weather=['Heute', 'den', 'ganzen', 'Tag', 'klar.'],
  sched=[('beads',), ('s', '3 Termine'), ('m', 'und'), ('rings',), ('n', '', '5', '4', ' Aufgaben'), ('m', 'heute.')],
  wk='MDMDFSS', wkStart=7, today=1,
  t2='Drei Ansichten. Mehr nicht.', b2='Dieselben Pläne – für jetzt, für den Monat und als Liste.',
  tabs=['Heute', 'Kalender', 'Aufgaben'],
  caps=['Heute · alles auf einen Blick', 'Kalender · Monat überfliegen, Tag antippen', 'Aufgaben · mit oder ohne Datum, an einem Ort'],
  ev=[('Morgenspaziergang', '07:30'), ('Team-Sync', '09:00'), ('Mittagessen mit Mia', '12:30')],
  tk=['Wäsche abholen', 'Bericht senden', 'Mama anrufen'], month='Dezember',
  t3='Bring deine Kalender mit.', b3='Sieh und bearbeite Termine aus der Kalender-App deines iPhone direkt in Cal.',
  src='Kalender auf dem iPhone', chips=['Privat', 'Arbeit', 'Familie'],
  connect='Kalender verbinden', later='Nicht jetzt', done3='3 Kalender verbunden.', denied3='Du kannst das jederzeit in den Einstellungen aktivieren.',
  al3t='„Cal“ vollen Zugriff auf deine Kalender erlauben?', al3b='', al3n='Nicht erlauben', al3y='Vollzugriff erlauben',
  t4='Noch zwei Dinge.', apple='Mit Apple anmelden',
  appleNote='Optional. Deine Pläne bleiben so oder so in deiner eigenen iCloud, und deine E-Mail-Adresse bleibt privat.',
  appleDone='Mit Apple angemeldet', nt='Mitteilungen', ns='Jeden Morgen um 07:30 der Tagesplan, dazu deine Erinnerungen',
  bnT='Team-Sync', bnB='In 10 Min. · 09:00', bnTime='jetzt',
  al4t='', al4b='', al4n='', al4y='', start='Los geht’s'),
 'fr': dict(
  lang='fr', skip='Passer', cont='Continuer', of='Étape {i} sur {n}',
  t1='Votre journée en une phrase.', b1='La météo, vos rendez-vous et vos tâches en une ligne. Les points sont des événements, les anneaux des tâches.',
  weather=['Grand', 'soleil', 'toute', 'la', 'journée.'],
  sched=[('beads',), ('s', '3 événements'), ('m', 'et'), ('rings',), ('n', '', '5', '4', ' tâches'), ('m', 'aujourd’hui.')],
  wk='LMMJVSD', wkStart=7, today=1,
  t2='Trois vues, c’est tout.', b2='Les mêmes projets : maintenant, sur le mois et en liste.',
  tabs=['Aujourd’hui', 'Calendrier', 'Tâches'],
  caps=['Aujourd’hui · tout en un coup d’œil', 'Calendrier · parcourez le mois, touchez un jour', 'Tâches · datées ou non, au même endroit'],
  ev=[('Promenade', '07:30'), ('Point d’équipe', '09:00'), ('Déjeuner avec Mia', '12:30')],
  tk=['Récupérer le linge', 'Envoyer le rapport', 'Appeler maman'], month='Décembre',
  t3='Ajoutez vos calendriers.', b3='Consultez et modifiez les événements de l’app Calendrier de votre iPhone, directement dans Cal.',
  src='Calendrier de l’iPhone', chips=['Perso', 'Travail', 'Famille'],
  connect='Connecter les calendriers', later='Plus tard', done3='3 calendriers connectés.', denied3='Vous pouvez l’activer à tout moment dans Réglages.',
  al3t='', al3b='', al3n='', al3y='',
  t4='Deux dernières choses.', apple='Se connecter avec Apple',
  appleNote='Facultatif. Vos projets restent dans votre iCloud dans tous les cas, et votre adresse e-mail reste privée.',
  appleDone='Connecté avec Apple', nt='Notifications', ns='Le programme du jour chaque matin à 07:30, et vos rappels',
  bnT='Point d’équipe', bnB='Dans 10 min · 09:00', bnTime='maintenant',
  al4t='', al4b='', al4n='', al4y='', start='C’est parti'),
 'ja': dict(
  lang='ja', skip='スキップ', cont='続ける', of='{n}ステップ中{i}',
  t1='一日を、ひと文で。', b1='天気も予定もタスクも、一行で。点は予定、輪はタスクです。',
  weather=['一日中、', 'よく', '晴れます。'],
  sched=[('m', '今日は'), ('beads',), ('s', '予定3件、'), ('rings',), ('n', 'タスク', '5', '4', '件。')],
  wk='日月火水木金土', wkStart=6, today=2,
  t2='3つの画面で、ぜんぶ。', b2='同じ予定とタスクを、今日・ひと月・リストで。',
  tabs=['今日', 'カレンダー', 'タスク'],
  caps=['今日 · いまの予定がひと目で', 'カレンダー · ひと月を眺めて、日付をタップ', 'タスク · 日付なしのタスクも一か所に'],
  ev=[('朝の散歩', '7:30'), ('チーム定例', '9:00'), ('ランチ', '12:30')],
  tk=['クリーニング受け取り', 'レポート送信', '母に電話'], month='12月',
  t3='いつものカレンダーも一緒に。', b3='iPhoneのカレンダーAppの予定を、Calで見たり編集したりできます。',
  src='iPhoneのカレンダー', chips=['個人', '仕事', '家族'],
  connect='カレンダーを接続', later='あとで', done3='カレンダーを3つ接続しました。', denied3='設定からいつでもオンにできます。',
  al3t='', al3b='', al3n='', al3y='',
  t4='最後に、ふたつだけ。', apple='Appleでサインイン',
  appleNote='任意です。どちらでも予定はあなたのiCloudに保存され、メールアドレスは共有されません。',
  appleDone='Appleでサインイン済み', nt='通知', ns='毎朝7:30に今日の予定のまとめと通知',
  bnT='チーム定例', bnB='10分後 · 9:00', bnTime='今',
  al4t='', al4b='', al4n='', al4y='', start='はじめる'),
}

# ---------------------------------------------------------------- icons

ICON = {
 'sun': '<circle cx="12" cy="12" r="4"/><path d="M12 2.8v2M12 19.2v2M2.8 12h2M19.2 12h2M5.5 5.5l1.4 1.4M17.1 17.1l1.4 1.4M5.5 18.5l1.4-1.4M17.1 6.9l1.4-1.4"/>',
 'cal': '<rect x="4" y="5.5" width="16" height="14.5" rx="3.6"/><path d="M4 10.5h16M8.5 3.5V7M15.5 3.5V7"/>',
 'tasks': '<circle cx="12" cy="12" r="8.6"/><path d="M8.3 12.3l2.5 2.5 4.8-5.3"/>',
 'bell': '<path d="M6.5 16.5v-5.3a5.5 5.5 0 0 1 11 0v5.3l1.5 2h-14l1.5-2z"/><path d="M10 20.9a2.2 2.2 0 0 0 4 0"/>',
 'check': '<path d="M5.5 12.6l4.2 4.2 8.8-9.3"/>',
 'gear': '<path d="M10.4 3.5h3.2l.5 2.3 1.6.9 2.2-.8 1.6 2.8-1.7 1.5v1.6l1.7 1.5-1.6 2.8-2.2-.8-1.6.9-.5 2.3h-3.2l-.5-2.3-1.6-.9-2.2.8-1.6-2.8 1.7-1.5v-1.6L4.5 8.7l1.6-2.8 2.2.8 1.6-.9z"/><circle cx="12" cy="12" r="2.6"/>',
 'plus': '<path d="M12 5.5v13M5.5 12h13"/>',
}
APPLE = '<path d="M15.8 12.6c0-2 1.6-2.9 1.7-3-1-1.4-2.4-1.6-2.9-1.6-1.2-.1-2.4.7-3 .7-.6 0-1.6-.7-2.6-.7-1.4 0-2.6.8-3.3 2-1.4 2.4-.4 6 1 7.9.7 1 1.4 2 2.4 2 1 0 1.3-.6 2.5-.6s1.5.6 2.5.6 1.7-1 2.3-1.9c.7-1.1 1-2.1 1-2.2 0 0-1.7-.7-1.6-3.2zM13.9 6.4c.5-.7.9-1.6.8-2.5-.8 0-1.7.5-2.3 1.2-.5.6-.9 1.5-.8 2.4.9.1 1.8-.4 2.3-1.1z"/>'


def icon(name, size, color='currentColor', sw=1.8, extra='', cls=''):
    c = f' class="{cls}"' if cls else ''
    return (f'<svg{c} aria-hidden="true" width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" '
            f'stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round" style="display: block; flex: none{extra}">{ICON[name]}</svg>')


def apple_glyph(size, color):
    return f'<svg aria-hidden="true" width="{size}" height="{size}" viewBox="0 0 24 24" fill="{color}" style="display: block; flex: none">{APPLE}</svg>'


# ---------------------------------------------------------------- CSS shared by every board

CSS = """
@font-face{font-family:Pretendard;src:url(@FONT@) format('truetype');font-weight:100 900;font-display:swap}
body{margin:0;background:#0A0A0B}
.ph{--bg:#18181A;--bg3:#212124;--bg2:#2C2C30;--bg4:#3B3B40;--tx:#F4F3EF;--tx2:#9D9DA4;--tx3:#85858C;--mu:#7C7C83;--sun:#F5D36C;--sunf:#F5D36C;--ink:#141413;--blue:#80ABF7;--coral:#F3937F;--green:#7FD19E;--lilac:#B79DF3;--isl:rgba(255,255,255,.075);--hl:rgba(255,255,255,.14);--hair:rgba(255,255,255,.07);--apbg:#FFFFFF;--apfg:#000000;--alert:rgba(44,44,48,.96);--dim:rgba(0,0,0,.45);--glass:rgba(58,58,62,.82);font-family:Pretendard,'Noto Sans JP',-apple-system,sans-serif;color:var(--tx);-webkit-font-smoothing:antialiased}
.ph.lt{--bg:#F4F2ED;--bg3:#FFFFFF;--bg2:#ECEAE4;--bg4:#E2DFD8;--tx:#19191B;--tx2:#55555C;--tx3:#5E5E65;--mu:#66666D;--sun:#8A5B00;--sunf:#F5C844;--blue:#3B73DB;--coral:#CF4E37;--green:#1D8551;--lilac:#8660DA;--isl:rgba(0,0,0,.045);--hl:rgba(0,0,0,.075);--hair:rgba(0,0,0,.06);--apbg:#000000;--apfg:#FFFFFF;--alert:rgba(246,246,248,.97);--dim:rgba(0,0,0,.22);--glass:rgba(255,255,255,.86)}
.ph :lang(ja),.ph:lang(ja){font-family:Pretendard,'Noto Sans JP',sans-serif}
.ph button{font:inherit;color:inherit;border:0;background:none;padding:0;margin:0;cursor:pointer}
.ph button:focus-visible{outline:2px solid var(--sun);outline-offset:3px}
.w{display:inline-block}
.a{animation-fill-mode:both}
.k-rise{animation:rise @ST@s @SE@ both}
.k-card{animation:card @ST@s @SE@ both}
.k-sun{animation:sunin @BT@s @BE@ both}
.k-pop{animation:pop @BT@s @BE@ both}
.k-grow{animation:grow @BT@s @BE@ both;transform-origin:0 50%}
.k-fade{animation:fade .35s ease-out both}
.k-step{animation:step @ST@s @SE@ both}
.k-drop{animation:drop @DT@s @DE@ both}
.k-ring{animation:ring .6s ease-in-out both}
.k-draw{animation:draw .38s cubic-bezier(.2,.8,.2,1) both;stroke-dasharray:30;stroke-dashoffset:0}
.k-fill{animation:fill 4s linear infinite}
.k-roll{animation:roll 4s linear infinite}
.ph .a{animation-delay:calc(var(--d,0ms) - var(--t,0ms))}
.still .a,.still .loop{animation-play-state:paused}
.rm .a{animation-name:fade!important;animation-duration:.2s!important;animation-timing-function:ease-out!important}
.rm .loop{animation:none!important}
@media (prefers-reduced-motion:reduce){.ph .a{animation-name:fade!important;animation-duration:.2s!important}.ph .loop{animation:none!important}}
@keyframes rise{from{opacity:0;transform:translateY(14px)}}
@keyframes card{from{opacity:0;transform:scale(.96)}}
@keyframes sunin{from{opacity:0;transform:rotate(-50deg) scale(.4)}}
@keyframes pop{from{opacity:0;transform:translateY(-16px) scale(.3)}}
@keyframes grow{from{opacity:0;transform:scaleX(0)}}
@keyframes fade{from{opacity:0}}
@keyframes step{from{opacity:0;transform:translateX(28px)}}
@keyframes drop{from{opacity:.0;transform:translateY(-26px) scale(.96)}}
@keyframes ring{0%{transform:rotate(0)}20%{transform:rotate(14deg)}45%{transform:rotate(-10deg)}70%{transform:rotate(6deg)}100%{transform:rotate(0)}}
@keyframes draw{from{stroke-dashoffset:30}}
@keyframes fill{0%,34%{background-color:transparent;animation-timing-function:@SE@}42%,82%{background-color:var(--c)}86%{background-color:var(--c);animation-timing-function:ease-in}92%,100%{background-color:transparent}}
@keyframes roll{0%,34%{transform:translateY(0);animation-timing-function:@SE@}46%,84%{transform:translateY(-50%);animation-timing-function:@SE@}96%,100%{transform:translateY(0)}}
"""
CSS = (CSS.replace('@FONT@', FONT).replace('@ST@', str(SOFT[0])).replace('@SE@', SOFT[1])
       .replace('@BT@', str(BEAD[0])).replace('@BE@', BEAD[1]).replace('@DT@', str(DROP[0])).replace('@DE@', DROP[1]))


def a(cls, d, extra=''):
    """class + delay style for an animated element."""
    return f'class="a {cls}" style="--d: {int(d)}ms{("; " + extra) if extra else ""}"'


# ---------------------------------------------------------------- text-size estimates (for illustration scale)

def is_cjk(ch):
    o = ord(ch)
    return 0x3000 <= o <= 0x9fff or 0xac00 <= o <= 0xd7af or 0xff00 <= o <= 0xffef


def width(s, size):
    w = 0
    for ch in s:
        if is_cjk(ch):
            w += size * (0.92 if 0xac00 <= ord(ch) <= 0xd7af else 1.0)
        elif ch == ' ':
            w += size * 0.26
        elif ch in 'mwMWÜÄÖ':
            w += size * 0.78
        elif ch in 'iljtf.,:;’\'|!':
            w += size * 0.3
        else:
            w += size * 0.56
    return w


def lines(s, size, wid):
    if not s:
        return 0
    toks = []
    cur = ''
    for ch in s:
        if is_cjk(ch):
            if cur:
                toks.append(cur); cur = ''
            toks.append(ch)
        elif ch == ' ':
            cur += ' '
            toks.append(cur); cur = ''
        else:
            cur += ch
    if cur:
        toks.append(cur)
    n, lw = 1, 0
    for t in toks:
        tw = width(t, size)
        if lw + tw > wid * 0.97 and lw > 0:
            n += 1; lw = tw
        else:
            lw += tw
    return n


SIZES = {  # W, H, top inset, bottom inset, corner radius
    'pro': (402, 874, 62, 34, 56),
    'max': (440, 956, 62, 34, 60),
    'se': (375, 667, 24, 16, 8),
}

# type scale: normal / AX1 (accessibility size 1, approximated)
TYPE = {
    False: dict(title=(28, 36), body=(16, 22), btn=17, btnH=52, skip=15, note=(13, 18), row=(17, 22), sub=(14, 18)),
    True: dict(title=(34, 41), body=(28, 34), btn=26, btnH=64, skip=24, note=(22, 28), row=(28, 34), sub=(24, 30)),
}


# ---------------------------------------------------------------- pieces

def dots(i, n=4):
    out = []
    for k in range(n):
        if k == i:
            out.append('<span style="display: block; width: 18px; height: 6px; border-radius: 3px; background: var(--sun)"></span>')
        else:
            out.append('<span style="display: block; width: 6px; height: 6px; border-radius: 3px; background: var(--bg4)"></span>')
    return ''.join(out)


EVC = ['var(--coral)', 'var(--blue)', 'var(--lilac)']
RINGC = ['var(--blue)', 'var(--coral)', 'var(--lilac)', 'var(--blue)', 'var(--coral)']


def headline(c, d0=180, size=26, lh=34, loop=True):
    """The Today sentence: weather line + schedule line with beads and rings."""
    out = [f'<p style="margin: 0; font-size: {size}px; line-height: {lh}px; font-weight: 600; letter-spacing: -0.02em; color: var(--tx)">']
    out.append(f'<span {a("w k-sun", d0 - 60, "vertical-align: -4px; margin-right: 8px")}>{icon("sun", size + 2, "var(--sun)", 2.0)}</span>')
    d = d0
    for wd in c['weather']:
        out.append(f'<span {a("w k-rise", d)}>{E(wd)}</span> ')
        d += 55
    out.append('</p><p style="margin: 0; font-size: %dpx; line-height: %dpx; font-weight: 600; letter-spacing: -0.02em; color: var(--tx)">' % (size, lh))
    d += 60
    for pc in c['sched']:
        k = pc[0]
        if k == 'm':
            out.append(f'<span {a("w k-rise", d, "color: var(--mu)")}>{E(pc[1])}</span> ')
            d += 55
        elif k == 's':
            out.append(f'<span {a("w k-rise", d)}>{E(pc[1])}</span> ')
            d += 55
        elif k == 'beads':
            out.append('<span class="w" style="white-space: nowrap; vertical-align: 2px; margin-right: 6px">')
            for j, (wd, col) in enumerate(zip([10, 20, 20], EVC)):
                out.append(f'<span {a("w k-pop", d, f"width: {wd}px; height: 10px; border-radius: 5px; background: {col}; margin-right: 4px")}></span>')
                d += 60
            out.append('</span>')
        elif k == 'rings':
            out.append('<span class="w" style="white-space: nowrap; vertical-align: 1px; margin-right: 6px">')
            for j, col in enumerate(RINGC):
                fill = ''
                cls = 'w k-pop'
                inner = ''
                if j == 0 and loop:
                    inner = f'<span class="loop k-fill" style="display: block; width: 100%; height: 100%; border-radius: 6px; --c: {col}; animation-delay: calc(2600ms - var(--t,0ms))"></span>'
                out.append(f'<span {a(cls, d, f"width: 12px; height: 12px; box-sizing: border-box; border: 2px solid {col}; border-radius: 6px; margin-right: 4px; overflow: hidden")}>{inner}</span>')
                d += 50
            out.append('</span>')
        elif k == 'n':
            pre, n1, n2, post = pc[1], pc[2], pc[3], pc[4]
            roll = (f'<span class="w" style="height: {lh}px; overflow: hidden; vertical-align: top">'
                    f'<span class="loop k-roll" style="display: block; animation-delay: calc(2600ms - var(--t,0ms))">'
                    f'<span style="display: block; line-height: {lh}px">{n1}</span><span style="display: block; line-height: {lh}px">{n2}</span></span></span>') if loop else n1
            out.append(f'<span {a("w k-rise", d)}>{E(pre)}{roll}{E(post)}</span> ')
            d += 55
    out.append('</p>')
    return ''.join(out), d


def week_strip(c, d0, beads=None, ring_today=True, flying=False):
    """7 columns; beads = {col: [(width, color), …]} drawn under the numbers."""
    cols = []
    start = c['wkStart']
    for i in range(7):
        n = start + i
        today = i == c['today']
        num_style = ('width: 32px; height: 32px; border-radius: 16px; box-sizing: border-box; display: flex; align-items: center; justify-content: center; '
                     'font-size: 15px; font-weight: 600; font-variant-numeric: tabular-nums; color: var(--tx)')
        if today and ring_today:
            num_style += '; border: 1.5px solid var(--sun)'
        bl = ''
        if beads and i in beads:
            bl = ''.join(f'<span {a("w k-pop", d0 + 80 + 30 * (i + j), f"width: {w}px; height: 4px; border-radius: 2px; background: {col}")}></span>'
                         for j, (w, col) in enumerate(beads[i]))
        cols.append(f'<div style="display: flex; flex-direction: column; align-items: center; gap: 6px; flex: 1 1 0">'
                    f'<span style="font-size: 12px; line-height: 16px; color: var(--tx3)">{E(c["wk"][i])}</span>'
                    f'<span style="{num_style}">{n}</span>'
                    f'<span style="display: flex; gap: 2px; height: 4px">{bl}</span></div>')
    return f'<div {a("k-rise", d0, "display: flex")}>{"".join(cols)}</div>'


WEEKBEADS = {0: [(6, 'var(--green)')], 1: [(10, 'var(--blue)'), (6, 'var(--blue)')], 2: [(4, 'var(--coral)'), (8, 'var(--blue)'), (8, 'var(--blue)')],
             3: [(6, 'var(--lilac)')], 4: [(6, 'var(--lilac)'), (6, 'var(--coral)'), (6, 'var(--green)')], 5: [(8, 'var(--blue)')], 6: [(6, 'var(--green)')]}


# ---------------------------------------------------------------- step illustrations (340 × 300 box)

def ill1(c):
    hl, d = headline(c)
    return (f'<div {a("k-card", 0, "position: absolute; left: 0; right: 0; top: 50%; translate: 0 -50%; box-sizing: border-box; padding: 24px 22px 20px; border-radius: 28px; background: var(--bg3); display: flex; flex-direction: column; gap: 22px; border: 1px solid var(--hair)")}>'
            f'<div>{hl}</div>{week_strip(c, d + 60, WEEKBEADS)}</div>')


# step 2 geometry (card-relative)
CYC = 9000
LOOP2 = 700
PCT = [(0, 30), (37, 63), (70, 96)]


def ill2(c):
    cx, cy = 20, 0
    # bead geometry per state: (left, top, w, h, radius, filled)
    A = [(18, 44 + 40 * i + 8 * i, 6, 40, 3, True) for i in range(3)]
    gx0, cw, gy0, rh = 17, 38, 40, 28
    bx = gx0 + cw * 2 + cw / 2
    by = gy0 + rh * 1 + 21
    B = [(bx - 13, by, 6, 3, 1.5, True), (bx - 5, by, 10, 3, 1.5, True), (bx + 7, by, 6, 3, 1.5, True)]
    C = [(18, 44 + 48 * i + 11, 18, 18, 9, False) for i in range(3)]
    kf = []
    beads = []
    for i in range(3):
        col = EVC[i]
        def st(g):
            l, t, w, h, r, f = g
            return f'left:{l}px;top:{t}px;width:{w}px;height:{h}px;border-radius:{r}px;background-color:{col if f else "transparent"}'
        name = f'm{i}'
        kf.append(f'@keyframes {name}{{0%,30%{{{st(A[i])};animation-timing-function:{MORPH[1]}}}37%,63%{{{st(B[i])};animation-timing-function:{MORPH[1]}}}'
                  f'70%,96%{{{st(C[i])};animation-timing-function:{MORPH[1]}}}100%{{{st(A[i])}}}}}')
        l, t, w, h, r, f = A[i]
        beads.append(f'<span class="loop" style="position: absolute; box-sizing: border-box; border: 2px solid {col}; left: {l}px; top: {t}px; width: {w}px; height: {h}px; '
                     f'border-radius: {r}px; background-color: {col}; animation: {name} {CYC}ms linear infinite both; animation-delay: calc({LOOP2 + 40 * i}ms - var(--t,0ms))"></span>')
    # layer opacity keyframes
    kf.append('@keyframes la{0%,31%{opacity:1}35%,98%{opacity:0}100%{opacity:1}}')
    kf.append('@keyframes lb{0%,33%{opacity:0}38%,64%{opacity:1}68%,100%{opacity:0}}')
    kf.append('@keyframes lc{0%,66%{opacity:0}71%,96%{opacity:1}99%,100%{opacity:0}}')
    hlx = [59 + 62 * k for k in range(3)]
    kf.append(f'@keyframes hl{{0%,30%{{left:{hlx[0]}px;animation-timing-function:{MORPH[1]}}}37%,63%{{left:{hlx[1]}px;animation-timing-function:{MORPH[1]}}}'
              f'70%,96%{{left:{hlx[2]}px;animation-timing-function:{MORPH[1]}}}100%{{left:{hlx[0]}px}}}}')
    lay = lambda n: f'class="loop" style="position: absolute; inset: 0; opacity: {1 if n == "la" else 0}; animation: {n} {CYC}ms linear infinite both; animation-delay: calc({LOOP2}ms - var(--t,0ms))"'
    # A layer: today rows
    la = [f'<span style="position: absolute; left: 18px; top: 14px; font-size: 12px; color: var(--tx3); font-weight: 600">{E(c["tabs"][0])}</span>']
    for i, (tt, tm) in enumerate(c['ev']):
        y = 44 + 48 * i
        la.append(f'<span style="position: absolute; left: 36px; right: 14px; top: {y + 1}px; font-size: 15px; line-height: 20px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{E(tt)}</span>'
                  f'<span style="position: absolute; left: 36px; top: {y + 21}px; font-size: 12px; line-height: 16px; color: var(--tx3)">{E(tm)}</span>')
    # B layer: month grid (Dec 2026, Sunday first)
    lb = [f'<span style="position: absolute; left: 18px; top: 14px; font-size: 12px; color: var(--tx3); font-weight: 600">{E(c["month"])}</span>']
    days = [29, 30] + list(range(1, 32)) + [1, 2]
    dots_b = {9: 'var(--lilac)', 10: 'var(--coral)', 15: 'var(--blue)', 17: 'var(--green)', 22: 'var(--blue)', 24: 'var(--lilac)', 29: 'var(--coral)', 3: 'var(--blue)'}
    for k in range(35):
        r, col = divmod(k, 7)
        n = days[k]
        x = gx0 + cw * col
        y = gy0 + rh * r
        out = (k < 2) or (k > 32)
        ring = '; border: 1.5px solid var(--sun); border-radius: 11px' if (n == 8 and not out) else ''
        lb.append(f'<span style="position: absolute; left: {x + cw / 2 - 11:.1f}px; top: {y}px; width: 22px; height: 22px; box-sizing: border-box; display: flex; align-items: center; justify-content: center; '
                  f'font-size: 11px; font-variant-numeric: tabular-nums; color: {"var(--tx3)" if out else "var(--tx2)"}; opacity: {0.5 if out else 1}{ring}">{n}</span>')
        if n in dots_b and not out:
            lb.append(f'<span style="position: absolute; left: {x + cw / 2 - 3:.1f}px; top: {y + 21}px; width: 6px; height: 3px; border-radius: 1.5px; background: {dots_b[n]}"></span>')
    # C layer: tasks rows
    lc = [f'<span style="position: absolute; left: 18px; top: 14px; font-size: 12px; color: var(--tx3); font-weight: 600">{E(c["tabs"][2])}</span>']
    for i, tt in enumerate(c['tk']):
        y = 44 + 48 * i
        lc.append(f'<span style="position: absolute; left: 48px; right: 14px; top: {y + 10}px; font-size: 15px; line-height: 20px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{E(tt)}</span>')
    # island
    isl = [f'<div style="position: absolute; left: 57px; top: 194px; width: 186px; height: 46px; border-radius: 23px; background: var(--isl); border: 1px solid var(--hair); box-sizing: border-box"></div>',
           f'<div class="loop" style="position: absolute; left: {hlx[0]}px; top: 198px; width: 58px; height: 38px; border-radius: 19px; background: var(--hl); animation: hl {CYC}ms linear infinite both; animation-delay: calc({LOOP2}ms - var(--t,0ms))"></div>']
    for k, nm in enumerate(['sun', 'cal', 'tasks']):
        isl.append(f'<div style="position: absolute; left: {57 + 62 * k}px; top: 194px; width: 62px; height: 46px; display: flex; align-items: center; justify-content: center; color: var(--tx)">{icon(nm, 21)}</div>')
    caps = []
    for k, cap in enumerate(c['caps']):
        nm = ['la', 'lb', 'lc'][k]
        caps.append(f'<span class="loop" style="position: absolute; left: 0; right: 0; top: 0; text-align: center; opacity: {1 if k == 0 else 0}; animation: {nm} {CYC}ms linear infinite both; animation-delay: calc({LOOP2}ms - var(--t,0ms))">{E(cap)}</span>')
    card = (f'<div {a("k-card", 0, "position: absolute; left: 20px; top: 0; width: 300px; height: 252px; border-radius: 30px; background: var(--bg3); border: 1px solid var(--hair); overflow: hidden")}>'
            f'<div {lay("la")}>{"".join(la)}</div><div {lay("lb")}>{"".join(lb)}</div><div {lay("lc")}>{"".join(lc)}</div>'
            f'{"".join(beads)}{"".join(isl)}</div>'
            f'<div {a("k-rise", 260, "position: absolute; left: 0; right: 0; top: 266px; height: 24px; font-size: 14px; line-height: 20px; color: var(--tx2)")}>{"".join(caps)}</div>')
    return card, '\n'.join(kf)


FLIGHT = [  # (source chip, target column, width)
    (0, 1, 10), (1, 1, 6), (2, 0, 6), (0, 3, 8), (1, 2, 12), (2, 5, 8), (0, 4, 6), (1, 4, 10), (2, 6, 6)]
CHIPC = ['var(--blue)', 'var(--coral)', 'var(--green)']


def ill3(c, state):
    """state: idle | done. Beads fly from the chips' dots into the week strip."""
    chips = []
    for k, nm in enumerate(c['chips']):
        x = 117 * k
        mark = f'<span style="width: 8px; height: 8px; border-radius: 4px; background: {CHIPC[k]}; flex: none"></span>'
        if state == 'done':
            mark = f'<span class="a k-pop" style="--d: {80 * k}ms; flex: none; color: {CHIPC[k]}; margin: 0 -3px">{icon("check", 14, "currentColor", 2.6, cls="a k-draw")}</span>'
        chips.append(f'<div {a("k-pop", 80 + 70 * k, f"position: absolute; left: {x}px; top: 30px; width: 106px; height: 36px; box-sizing: border-box; padding: 0 10px 0 12px; border-radius: 18px; background: var(--bg2); display: flex; align-items: center; gap: 8px")}>'
                     f'{mark}<span style="font-size: 14px; line-height: 18px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{E(nm)}</span></div>')
    # week card at top 150
    cw = 340 / 7
    wk = []
    for i in range(7):
        n = c['wkStart'] + i
        today = i == c['today']
        ring = '; border: 1.5px solid var(--sun)' if today else ''
        wk.append(f'<span style="position: absolute; left: {cw * i + cw / 2 - 16:.1f}px; top: 34px; width: 32px; height: 32px; box-sizing: border-box; border-radius: 16px; display: flex; align-items: center; justify-content: center; font-size: 15px; font-weight: 600; font-variant-numeric: tabular-nums{ring}">{n}</span>'
                  f'<span style="position: absolute; left: {cw * i:.1f}px; width: {cw:.1f}px; top: 12px; text-align: center; font-size: 12px; line-height: 16px; color: var(--tx3)">{E(c["wk"][i])}</span>')
    kf = []
    beads = []
    count = {}
    for j, (src, col, w) in enumerate(FLIGHT):
        row = count.get(col, 0)
        count[col] = row + 1
        tx = cw * col + cw / 2 - w / 2
        ty = 150 + 74 + row * 7
        sx = 117 * src + 12 + 4 - w / 2
        sy = 30 + 18 - 2
        dx, dy = sx - tx, sy - ty
        mx, my = dx * 0.45, dy * 0.55 - 26
        kf.append(f'@keyframes f{j}{{0%{{opacity:0;transform:translate({dx:.1f}px,{dy:.1f}px) scale(.5)}}'
                  f'12%{{opacity:1;transform:translate({dx:.1f}px,{dy:.1f}px) scale(1);animation-timing-function:cubic-bezier(.3,0,.6,1)}}'
                  f'45%{{transform:translate({mx:.1f}px,{my:.1f}px);animation-timing-function:cubic-bezier(.4,0,.9,.6)}}'
                  f'78%{{transform:translate(0,0) scale(1.25,.7);animation-timing-function:{BEAD[1]}}}100%{{opacity:1;transform:none}}}}')
        beads.append(f'<span class="a" style="--d: {550 + 90 * j}ms; position: absolute; left: {tx:.1f}px; top: {ty}px; width: {w}px; height: 4px; border-radius: 2px; '
                     f'background: {CHIPC[src]}; animation: f{j} 1.0s linear both; animation-delay: calc(var(--d) - var(--t,0ms))"></span>')
    html_ = (f'<span {a("k-rise", 0, "position: absolute; left: 12px; top: 0; font-size: 13px; line-height: 18px; color: var(--tx3); font-weight: 500")}>{E(c["src"])}</span>'
             f'{"".join(chips)}'
             f'<div {a("k-fade", 300, "position: absolute; left: 169px; top: 84px; width: 2px; height: 44px; background: linear-gradient(var(--bg4), transparent); border-radius: 1px")}></div>'
             f'<div {a("k-card", 120, "position: absolute; left: 0; top: 150px; width: 340px; height: 110px; border-radius: 26px; background: var(--bg3); border: 1px solid var(--hair)")}>'
             f'{"".join(wk)}</div>'
             f'{"".join(beads)}')
    return html_, '\n'.join(kf)


def ill4(c, on, player=False):
    """Notification preview: faint while the switch is off, drops in when it turns on."""
    icon_box = (f'<span style="width: 38px; height: 38px; border-radius: 10px; background: var(--sunf); display: flex; align-items: center; justify-content: center; flex: none">'
                f'{icon("sun", 22, "#141413", 2.0)}</span>')
    def banner(cls_extra, d, opacity, y):
        return (f'<div {a(cls_extra, d, f"position: absolute; left: 6px; right: 6px; top: {y}px; box-sizing: border-box; padding: 14px 16px; border-radius: 26px; background: var(--glass); border: 1px solid var(--hair); display: flex; gap: 12px; align-items: center; opacity: {opacity}; box-shadow: 0 10px 30px rgba(0,0,0,.18)")}>'
                f'{icon_box}<div style="flex: 1 1 auto; min-width: 0"><div style="display: flex; gap: 8px; align-items: baseline"><span style="font-size: 15px; line-height: 20px; font-weight: 600; flex: 1 1 auto; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{E(c["bnT"])}</span>'
                f'<span style="font-size: 12px; color: var(--tx3); flex: none">{E(c["bnTime"])}</span></div>'
                f'<div style="font-size: 14px; line-height: 18px; color: var(--tx2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{E(c["bnB"])}</div></div></div>')
    ghost = (f'<div {a("k-fade", 0, "position: absolute; left: 24px; right: 24px; top: 46px; height: 70px; border-radius: 24px; background: var(--glass); opacity: .45")}></div>')
    if on:
        return ghost + banner('k-drop', 0, 1, 60)
    return (f'<div {a("k-fade", 0, "position: absolute; left: 6px; right: 6px; top: 60px; height: 76px; border-radius: 26px; border: 1.5px dashed var(--bg4); box-sizing: border-box")}></div>'
            + banner('k-rise', 100, 0.38, 60).replace('opacity: 0.38', 'opacity: 0.38; filter: grayscale(1)'))


# ---------------------------------------------------------------- phone

def phone_inner(step, c, size, ax=False, st=None, player=False):
    """Inner markup of one screen. st: dict of sub-states (s3, apple, notif, alert)."""
    st = st or {}
    W, H, top, bot, rad = SIZES[size]
    T = TYPE[ax]
    tw = W - 40
    kf = ''
    on = st.get('notif') == 'on'
    # ---- text block estimate
    title = c[f't{step}'] if step <= 4 else ''
    body = c.get(f'b{step}', '') if step <= 4 else ''
    text_h = T['title'][1] * lines(title, T['title'][0], tw) + (10 + T['body'][1] * lines(body, T['body'][0], tw) if body else 0)
    extra_h = 0
    if step == 4:
        extra_h = 16 + T['btnH'] + 8 + T['note'][1] * lines(c['appleNote'], T['note'][0], tw) + 14 + 28 + max(36, T['row'][1] + T['sub'][1] * lines(c['ns'], T['sub'][0], tw - 120))
    if step == 3 and st.get('s3') in ('done', 'denied'):
        extra_h = 14 + 22
    btn_h = 20 + T['btnH'] + 8 + 44
    box_h = 300 if step in (1, 2, 3) else 200
    avail = H - top - 44 - 16 - text_h - extra_h - btn_h - bot - 24
    s = min(1.1 if size == 'max' else 1.0, avail / box_h)
    s = max(0.55, round(s, 3))
    hide_ill = ax or avail < 0.55 * box_h
    # ---- header
    hdr = f'<div style="height: {max(44, T["skip"] + 26)}px; flex: none; display: flex; align-items: center; justify-content: space-between">'
    if step <= 4:
        hdr += f'<div role="img" aria-label="{E(c["of"].format(i=step, n=4))}" style="display: flex; gap: 6px; align-items: center">{dots(step - 1)}</div>'
        if step <= 3:
            h = ' onClick="{{h_skip}}"' if player else ''
            hdr += f'<button type="button"{h} style="min-height: 44px; padding: 0 4px; font-size: {T["skip"]}px; font-weight: 500; color: var(--tx2)">{E(c["skip"])}</button>'
    hdr += '</div>'
    # ---- illustration
    if step == 1:
        ill = ill1(c)
    elif step == 2:
        ill, kf = ill2(c)
    elif step == 3:
        ill, kf = ill3(c, 'done' if st.get('s3') == 'done' else 'idle')
    elif step == 4:
        if player:
            ill = ('<sc-if value="{{c_on}}" hint-placeholder-val="{{ false }}">' + ill4(c, True) + '</sc-if>'
                   '<sc-if value="{{c_off}}" hint-placeholder-val="{{ true }}">' + ill4(c, False) + '</sc-if>')
        else:
            ill = ill4(c, on)
    if step <= 4 and not hide_ill:
        illus = (f'<div style="flex: 1 1 0; min-height: 0; display: flex; align-items: center; justify-content: center; padding: 8px 0 24px">'
                 f'<div style="position: relative; flex: none; width: {340 * s:.0f}px; height: {box_h * s:.0f}px">'
                 f'<div style="position: absolute; left: 0; top: 0; width: 340px; height: {box_h}px; transform: scale({s}); transform-origin: 0 0">{ill}</div></div></div>')
    elif step <= 4:
        illus = ''
    # ---- text
    txt = ''
    if step <= 4:
        txt = (f'<h2 {a("k-rise", 220, f"margin: 0; font-size: {T["title"][0]}px; line-height: {T["title"][1]}px; font-weight: 600; letter-spacing: -0.02em")}>{E(title)}</h2>')
        if body:
            txt += f'<p {a("k-rise", 290, f"margin: 10px 0 0; font-size: {T["body"][0]}px; line-height: {T["body"][1]}px; color: var(--tx2)")}>{E(body)}</p>'
    # ---- step-specific controls above the buttons
    ctl = ''
    if step == 3:
        def done_row(txt_, ok):
            ic = icon('check', 18, 'var(--sun)', 2.4, cls='a k-draw') if ok else icon('cal', 18, 'var(--tx3)')
            return (f'<div class="a k-rise" style="--d: 0ms; margin-top: 14px; display: flex; gap: 10px; align-items: center; font-size: {T["sub"][0]}px; line-height: {T["sub"][1]}px; color: {"var(--tx)" if ok else "var(--tx2)"}">{ic}<span>{E(txt_)}</span></div>')
        if player:
            ctl = ('<sc-if value="{{c_done}}" hint-placeholder-val="{{ false }}">' + done_row(c['done3'], True) + '</sc-if>'
                   '<sc-if value="{{c_denied}}" hint-placeholder-val="{{ false }}">' + done_row(c['denied3'], False) + '</sc-if>')
        elif st.get('s3') == 'done':
            ctl = done_row(c['done3'], True)
        elif st.get('s3') == 'denied':
            ctl = done_row(c['denied3'], False)
    if step == 4:
        def apple_btn():
            h = ' onClick="{{h_apple}}"' if player else ''
            return (f'<button type="button"{h} class="a k-rise" style="--d: 360ms; width: 100%; min-height: {T["btnH"]}px; border-radius: {T["btnH"] // 2}px; background: var(--apbg); color: var(--apfg); display: flex; align-items: center; justify-content: center; gap: 8px; padding: 6px 18px; box-sizing: border-box; font-size: {T["btn"]}px; font-weight: 600">'
                    f'{apple_glyph(T["btn"] + 3, "currentColor")}<span>{E(c["apple"])}</span></button>')
        def apple_done():
            return (f'<div class="a k-card" style="--d: 0ms; width: 100%; min-height: {T["btnH"]}px; border-radius: {T["btnH"] // 2}px; background: var(--bg3); border: 1px solid var(--hair); box-sizing: border-box; display: flex; align-items: center; justify-content: center; gap: 10px; padding: 6px 18px; font-size: {T["btn"]}px; font-weight: 600">'
                    f'{apple_glyph(T["btn"] + 3, "currentColor")}<span>{E(c["appleDone"])}</span>{icon("check", 20, "var(--sun)", 2.4, cls="a k-draw")}</div>')
        if player:
            ap = ('<sc-if value="{{c_apple}}" hint-placeholder-val="{{ false }}">' + apple_done() + '</sc-if>'
                  '<sc-if value="{{c_noapple}}" hint-placeholder-val="{{ true }}">' + apple_btn() + '</sc-if>')
        else:
            ap = apple_done() if st.get('apple') else apple_btn()
        def sw(on_):
            h = ' onClick="{{h_notif}}"' if player else ''
            knob = 'left: 22px' if on_ else 'left: 2px'
            return (f'<button type="button" role="switch" aria-checked="{"true" if on_ else "false"}" aria-label="{E(c["nt"])}"{h} style="position: relative; width: 51px; height: 31px; border-radius: 16px; flex: none; background: {"var(--sunf)" if on_ else "var(--bg4)"}">'
                    f'<span style="position: absolute; top: 2px; {knob}; width: 27px; height: 27px; border-radius: 14px; background: #FFFFFF; box-shadow: 0 2px 6px rgba(0,0,0,.25)"></span></button>')
        def bell(on_):
            cls = 'a k-ring' if on_ else ''
            return f'<span style="width: 36px; height: 36px; border-radius: 18px; background: var(--bg2); display: flex; align-items: center; justify-content: center; flex: none; color: {"var(--sun)" if on_ else "var(--tx)"}"><span class="{cls}" style="--d: 120ms; display: block; transform-origin: 50% 20%">{icon("bell", 20)}</span></span>'
        def row(on_):
            return (f'<div style="display: flex; gap: 12px; align-items: center">{bell(on_)}<div style="flex: 1 1 auto; min-width: 0">'
                    f'<div style="font-size: {T["row"][0]}px; line-height: {T["row"][1]}px; font-weight: 600">{E(c["nt"])}</div>'
                    f'<div style="font-size: {T["sub"][0]}px; line-height: {T["sub"][1]}px; color: var(--tx2)">{E(c["ns"])}</div></div>{sw(on_)}</div>')
        if player:
            rw = ('<sc-if value="{{c_on}}" hint-placeholder-val="{{ false }}">' + row(True) + '</sc-if>'
                  '<sc-if value="{{c_off}}" hint-placeholder-val="{{ true }}">' + row(False) + '</sc-if>')
        else:
            rw = row(on)
        ctl = (f'<div style="margin-top: 16px; display: flex; flex-direction: column; gap: 8px">{ap}'
               f'<p {a("k-rise", 400, f"margin: 0; padding: 0 6px; font-size: {T["note"][0]}px; line-height: {T["note"][1]}px; color: var(--tx3)")}>{E(c["appleNote"])}</p></div>'
               f'<div {a("k-rise", 450, "margin-top: 14px; padding: 14px 16px; border-radius: 22px; background: var(--bg3); border: 1px solid var(--hair)")}>{rw}</div>')
    # ---- buttons
    btns = ''
    if step <= 4:
        prim, sec = c['cont'], ''
        ph, sh = '{{h_next}}', '{{h_next}}'
        if step == 3:
            prim, sec = c['connect'], c['later']
            ph = '{{h_connect}}'
        if step == 4:
            prim = c['start']
            ph = '{{h_finish}}'
        def pbtn(label, handler):
            h = f' onClick="{handler}"' if player else ''
            return (f'<button type="button"{h} style="width: 100%; min-height: {T["btnH"]}px; border-radius: {T["btnH"] // 2}px; background: var(--sunf); color: #141413; font-size: {T["btn"]}px; font-weight: 600; padding: 6px 18px; box-sizing: border-box"><span class="a k-fade" style="--d: 60ms; display: inline-block">{E(label)}</span></button>')
        def sbtn(label, handler):
            if not label:
                return f'<div style="height: 44px"></div>'
            h = f' onClick="{handler}"' if player else ''
            return f'<button type="button"{h} class="a k-fade" style="--d: 60ms; min-height: 44px; padding: 0 16px; font-size: {T["skip"] + 1}px; font-weight: 500; color: var(--tx2)">{E(label)}</button>'
        if step == 3:
            if player:
                p = ('<sc-if value="{{c_s3idle}}" hint-placeholder-val="{{ true }}">' + pbtn(prim, ph) + '</sc-if>'
                     '<sc-if value="{{c_s3after}}" hint-placeholder-val="{{ false }}">' + pbtn(c['cont'], '{{h_next}}') + '</sc-if>')
                s2 = ('<sc-if value="{{c_s3idle}}" hint-placeholder-val="{{ true }}">' + sbtn(sec, sh) + '</sc-if>'
                      '<sc-if value="{{c_s3after}}" hint-placeholder-val="{{ false }}">' + sbtn('', '') + '</sc-if>')
            elif st.get('s3') in ('done', 'denied'):
                p, s2 = pbtn(c['cont'], ''), sbtn('', '')
            else:
                p, s2 = pbtn(prim, ''), sbtn(sec, '')
        else:
            p, s2 = pbtn(prim, ph), sbtn(sec, sh)
        # fixed chrome: the button area never slides or fades with the page; only its label cross-fades
        btns = f'<div style="flex: none; padding-top: 20px; display: flex; flex-direction: column; align-items: center; gap: 8px">{p}{s2}</div>'
    # ---- alerts
    def alert(t_, b_, n_, y_, hn, hy):
        hN = f' onClick="{hn}"' if player else ''
        hY = f' onClick="{hy}"' if player else ''
        b_html = f'<p style="margin: 6px 0 0; font-size: 13px; line-height: 18px">{E(b_)}</p>' if b_ else ''
        return (f'<div class="a k-fade" style="--d: 0ms; position: absolute; inset: 0; background: var(--dim); display: flex; align-items: center; justify-content: center; z-index: 5">'
                f'<div role="alertdialog" class="a k-card" style="--d: 0ms; width: 286px; border-radius: 30px; background: var(--alert); padding: 22px 20px 16px; box-sizing: border-box; text-align: center; box-shadow: 0 20px 60px rgba(0,0,0,.35)">'
                f'<p style="margin: 0; font-size: 17px; line-height: 22px; font-weight: 600">{E(t_)}</p>{b_html}'
                f'<div style="display: flex; gap: 10px; margin-top: 18px"><button type="button"{hN} style="flex: 1 1 0; min-height: 46px; border-radius: 23px; background: var(--bg2); font-size: 16px; font-weight: 500">{E(n_)}</button>'
                f'<button type="button"{hY} style="flex: 1 1 0; min-height: 46px; border-radius: 23px; background: var(--blue); color: #FFFFFF; font-size: 16px; font-weight: 600">{E(y_)}</button></div></div></div>')
    alerts = ''
    if step == 3:
        al = alert(c['al3t'], c['al3b'], c['al3n'], c['al3y'], '{{h_deny3}}', '{{h_allow3}}')
        if player:
            alerts = '<sc-if value="{{c_alert3}}" hint-placeholder-val="{{ false }}">' + al + '</sc-if>'
        elif st.get('alert'):
            alerts = al
    if step == 4:
        al = alert(c['al4t'], c['al4b'], c['al4n'], c['al4y'], '{{h_deny4}}', '{{h_allow4}}')
        if player:
            alerts = '<sc-if value="{{c_alert4}}" hint-placeholder-val="{{ false }}">' + al + '</sc-if>'
        elif st.get('alert'):
            alerts = al
    if step == 5:
        return today_screen(c, size), ''
    # ---- assemble (AX: text + controls scroll, buttons pinned)
    if ax:
        mid = (f'<div style="flex: 1 1 0; min-height: 0; position: relative; overflow: hidden; padding-top: 8px">{txt}{ctl}'
               f'<div style="position: absolute; left: 0; right: 0; bottom: 0; height: 64px; background: linear-gradient(transparent, var(--bg))"></div>'
               f'<div style="position: absolute; right: -14px; top: 12px; width: 3px; height: 90px; border-radius: 2px; background: var(--bg4)"></div></div>')
        content = mid
    else:
        content = illus + f'<div style="flex: none">{txt}{ctl}</div>'
    # Only the step content moves (k-step). Skip, the step dots and the bottom button are fixed chrome:
    # they never slide with the page. In the player the header lives outside the per-step screens.
    moving = f'<div {a("k-step", 0, "display: flex; flex-direction: column; flex: 1 1 auto; min-height: 0")}>{content}</div>'
    head = '' if player else hdr
    return head + moving + btns + alerts, kf


def today_screen(c, size):
    """Where onboarding hands over: the Today headline enters with the same word stagger as step 1."""
    W, H, top, bot, rad = SIZES[size]
    hl, d = headline(c, d0=260, size=28, lh=36, loop=False)
    rows = ''.join(
        f'<div style="display: flex; gap: 12px; align-items: center; min-height: 52px">'
        f'<span style="width: 8px; height: 40px; border-radius: 4px; background: {EVC[i]}; flex: none"></span>'
        f'<div style="min-width: 0"><div style="font-size: 16px; line-height: 22px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{E(t)}</div>'
        f'<div style="font-size: 13px; line-height: 18px; color: var(--tx3)">{E(tm)}</div></div></div>' for i, (t, tm) in enumerate(c['ev']))
    tabs = ''.join(f'<span style="flex: 1 1 0; display: flex; align-items: center; justify-content: center; gap: 6px; height: 46px; border-radius: 23px; {"background: var(--hl); font-weight: 600" if k == 0 else "color: var(--tx2)"}; font-size: 14px">{icon(nm, 20)}{E(c["tabs"][0]) if k == 0 else ""}</span>'
                   for k, nm in enumerate(['sun', 'cal', 'tasks']))
    return (f'<div class="a k-fade" style="--d: 0ms; display: flex; flex-direction: column; gap: 22px; flex: 1 1 auto; position: relative">'
            f'<div style="display: flex; justify-content: flex-end; height: 40px; align-items: center"><span style="width: 40px; height: 40px; border-radius: 20px; background: var(--bg2); display: flex; align-items: center; justify-content: center">{icon("gear", 20)}</span></div>'
            f'<div>{hl}</div>{week_strip(c, d + 60, WEEKBEADS)}'
            f'<div {a("k-rise", d + 200, "padding: 10px 16px; border-radius: 28px; background: var(--bg3); border: 1px solid var(--hair)")}>{rows}</div>'
            f'<div style="position: absolute; left: 0; right: 0; bottom: 8px; display: flex; gap: 12px; align-items: center">'
            f'<div style="flex: 1 1 auto; display: flex; padding: 4px; border-radius: 27px; background: var(--isl); border: 1px solid var(--hair)">{tabs}</div>'
            f'<span style="width: 56px; height: 56px; border-radius: 28px; background: var(--sunf); color: #141413; display: flex; align-items: center; justify-content: center; flex: none">{icon("plus", 26, "#141413", 2.2)}</span></div></div>')


def phone(step, lang, size='pro', theme='dk', t=None, st=None, ax=False):
    c = L[lang]
    W, H, top, bot, rad = SIZES[size]
    inner, kf = phone_inner(step, c, size, ax, st)
    still = ' still' if t is not None else ''
    tv = f'--t: {int(t)}ms; ' if t is not None else ''
    return (f'<div class="ph {theme}{still}" lang="{c["lang"]}" style="{tv}width: {W}px; height: {H}px; position: relative; overflow: hidden; border-radius: {rad}px; background: var(--bg); '
            f'box-sizing: border-box; padding: {top}px 20px {bot}px; display: flex; flex-direction: column; flex: none; box-shadow: 0 0 0 1px rgba(128,128,128,.18)">{inner}</div>'), kf


# ---------------------------------------------------------------- boards

def debrace(t):
    while '}}' in t or '{{' in t:
        t = t.replace('}}', '} }').replace('{{', '{ {')
    return t


def doc(title, lang, body, w, h, extra_css='', props=None, script=None, ja=False):
    fonts = ''
    if ja:
        fonts = ('<link rel="preconnect" href="https://fonts.googleapis.com">'
                 '<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+JP:wght@400..700&amp;display=swap" rel="stylesheet">')
    p = props or {}
    p['$preview'] = {'width': w, 'height': h}
    js = script or 'class Component extends DCLogic {\n  renderVals() { return {}; }\n}'
    return (f'<!doctype html>\n<html lang="{lang}">\n<head>\n<meta charset="utf-8">\n<title>{E(title)}</title>\n<script src="./support.js"></script>\n</head>\n<body>\n<x-dc>\n<helmet>\n{fonts}\n<style>\n{debrace(CSS)}\n{debrace(extra_css)}\n</style>\n</helmet>\n'
            f'{body}\n</x-dc>\n<script type="text/x-dc" data-dc-script data-props=\'{json.dumps(p, ensure_ascii=False)}\'>\n{js}\n</script>\n</body>\n</html>\n')


BADGE = ('<p style="margin: 0 0 12px; display: inline-block; padding: 5px 14px; border-radius: 999px; border: 1.5px solid {c}; color: {c}; font-size: 15px; line-height: 20px; font-weight: 700">승인됨 · 앱 적용</p>')

STEPNAMES = {1: '하루를 한 문장으로', 2: '세 화면 (오늘·캘린더·할 일)', 3: '캘린더 가져오기', 4: '마지막 두 가지 (Apple 로그인·알림)'}
STEP_PURPOSE = {
 1: '앱의 핵심인 ‘문장 헤드라인’이 스스로 써지며 점(일정)과 고리(할 일)의 뜻을 보여 줘요. 권한은 묻지 않아요.',
 2: '같은 점들이 오늘(막대) → 캘린더(날짜 밑 작은 점) → 할 일(고리)로 모양을 바꾸며 이동해요. 같은 계획을 세 방식으로 본다는 걸 움직임으로 설명해요.',
 3: '‘캘린더 연결’을 눌렀을 때만 캘린더 권한 창이 떠요. 점이 iPhone 캘린더 칩에서 주간 띠로 날아와 박혀요. ‘나중에’를 누르면 아무것도 묻지 않아요.',
 4: 'Apple 로그인은 선택. 알림 스위치는 설정 › 알림과 같은 스위치(아침 7:30 요약 + 일정·할 일 알림)로, 허용하기 전엔 꺼져 보이고 켤 때만 시스템 권한 창이 떠요. 켜면 알림 미리보기가 위에서 떨어져요. ‘시작하기’를 누르면 오늘 화면이 같은 단어 모션으로 이어져요. 위치는 묻지 않아요.',
}
FRAMES = {
 1: [(dict(t=160), '0.16s', '카드가 0.96→1로 커지며 나타나고, 해 아이콘이 −50°에서 돌며 떠요.'),
     (dict(t=520), '0.52s', '단어가 아래에서 하나씩 떠올라요 (55ms 간격, 부드러운 스프링).'),
     (dict(t=1300), '1.3s', '일정 점이 위에서 떨어져 박히고(살짝 튐), 할 일 고리가 줄지어 와요. 주간 띠가 올라와요.'),
     (dict(t=4700), '반복 · 4s 주기', '고리 하나가 채워지고 숫자가 5 → 4로 굴러가요. ‘할 일을 끝내면 문장이 바뀐다’를 보여 줘요.')],
 2: [(dict(t=260), '0.26s', '카드와 탭 섬이 올라와요. 첫 상태는 오늘.'),
     (dict(t=2200), '오늘', '세 점이 일정 줄 왼쪽의 세로 막대가 돼요. 탭 섬 하이라이트는 해 아이콘.'),
     (dict(t=3720), '→ 캘린더 (이동 중)', '같은 점 세 개가 스프링으로 줄어들며 8일 밑 작은 점으로 날아가요. 하이라이트도 같이 미끄러져요.'),
     (dict(t=5200), '캘린더', '한 달 격자, 오늘(8일) 고리 아래 세 점.'),
     (dict(t=7600), '할 일', '점이 속이 빈 고리로 바뀌어 할 일 줄의 체크 원이 돼요. 9초마다 반복, 탭을 누르면 바로 이동.')],
 3: [(dict(t=300), '0.3s', 'iPhone 캘린더 칩 세 개가 튀어나오고 주간 카드가 올라와요.'),
     (dict(t=1250), '1.25s', '점이 칩의 색 점에서 떨어져 포물선을 그리며 주간 띠로 날아가요 (90ms 간격).'),
     (dict(t=2900), '착지', '날짜 밑에 박힐 때 살짝 눌렸다(1.25×0.7) 튀어요.'),
     (dict(t=99999, st=dict(alert=True)), '캘린더 연결 → 시스템 창', '이때 처음으로 캘린더 권한을 물어요 (iOS가 그리는 창, 문구는 Info.plist).'),
     (dict(t=99999, st=dict(s3='done')), '허용 후', '칩에 체크가 그려지고, 버튼이 ‘계속’으로 바뀌어요. 거부하면 ‘설정에서 언제든 켤 수 있어요’.')],
 4: [(dict(t=600), '0.6s', '알림 미리보기는 흐린 점선 자리(꺼짐). Apple 버튼, 안내, 알림 줄이 차례로 올라와요.'),
     (dict(t=99999, st=dict(apple=True)), 'Apple로 로그인 → 연결됨', '버튼이 ‘연결됨’ 줄로 접히고 체크가 그려져요. 건너뛰어도 돼요.'),
     (dict(t=99999, st=dict(apple=True, alert=True)), '알림 스위치 → 시스템 창', '스위치를 켤 때만 알림 권한을 물어요.'),
     (dict(t=99999, st=dict(apple=True, notif='on')), '허용 후', '스위치가 켜지고 종이 흔들리며, 알림 미리보기가 위에서 스프링으로 떨어져요. 거부하면 스위치가 다시 꺼지고 ‘설정에서 켤 수 있어요’ 안내가 나와요.'),
     (dict(t=1700, step=5), '시작하기 → 오늘', '온보딩이 0.35s 페이드로 사라지고, 오늘 헤드라인이 1단계와 같은 단어 모션으로 써져요.')],
}
FRAMES_EN = {
 1: ['0.16s · card and sun enter', '0.52s · words rise, 55 ms apart', '1.3s · beads drop in, rings follow', 'loop · a ring fills, 5 rolls to 4'],
 2: ['0.26s · card and tab island enter', 'Today · beads are the event bars', '→ Calendar · beads morph and fly', 'Calendar · beads sit under the 8th', 'Tasks · beads become task rings'],
 3: ['0.3s · calendar chips pop in', '1.25s · beads fly into the week', 'landing · a small squash', 'Connect → system prompt', 'after Allow · checks, “Continue”'],
 4: ['0.6s · preview is faint (off)', 'Sign in with Apple → linked', 'switch → system prompt', 'after Allow · the banner drops in', 'Start planning → Today'],
}

SCALE = 0.72


def storyboard(step, lang, theme, fname, title_prefix):
    c = L[lang]
    frames = FRAMES[step]
    fw = round(402 * SCALE)
    fh = round(874 * SCALE)
    kfs = set()
    cols = []
    light = theme == 'lt'
    ink, ink2, ground = ('#19191B', '#55555C', '#E8E6E0') if light else ('#F5F5F7', '#B4B4BA', '#0A0A0B')
    for k, (opt, when, desc) in enumerate(frames):
        stp = opt.get('step', step)
        ph, kf = phone(stp, lang, 'pro', theme, t=opt['t'], st=opt.get('st'))
        if kf:
            kfs.add(kf)
        if lang != 'ko':
            when, desc = FRAMES_EN[step][k].split(' · ', 1) if ' · ' in FRAMES_EN[step][k] else (FRAMES_EN[step][k], '')
        cols.append(f'<div style="width: {fw}px; flex: none; display: flex; flex-direction: column; gap: 14px">'
                    f'<div style="width: {fw}px; height: {fh}px; position: relative"><div style="position: absolute; left: 0; top: 0; transform: scale({SCALE}); transform-origin: 0 0">{ph}</div></div>'
                    f'<p style="margin: 0; font-size: 17px; line-height: 24px; font-weight: 700; color: {ink}"><span style="color: {"#8A5B00" if light else "#F2C94C"}">{k + 1}</span>  {E(when)}</p>'
                    f'<p style="margin: -8px 0 0; font-size: 15px; line-height: 22px; color: {ink2}">{E(desc)}</p></div>')
    n = len(frames)
    W = 56 * 2 + n * fw + (n - 1) * 40
    H = 990
    head = (f'<div>{BADGE.format(c="#8A5B00" if light else "#F2C94C")}'
            f'<h1 style="margin: 0; font-size: 30px; line-height: 40px; font-weight: 700; color: {ink}">{E(title_prefix)} {step}단계 · {E(STEPNAMES[step])}</h1>'
            f'<p style="margin: 8px 0 0; font-size: 18px; line-height: 27px; color: {ink2}; max-width: {W - 112}px">{E(STEP_PURPOSE[step])}</p></div>')
    body = (f'<div style="width: {W}px; height: {H}px; box-sizing: border-box; padding: 44px 56px; background: {ground}; display: flex; flex-direction: column; gap: 26px; font-family: Pretendard, -apple-system, sans-serif">'
            f'{head}<div style="display: flex; gap: 40px; align-items: flex-start">{"".join(cols)}</div></div>')
    title = f'{title_prefix} {step}단계 · {STEPNAMES[step]}'
    open(os.path.join(PROJ, fname), 'w').write(doc(title, 'ko', body, W, H, '\n'.join(kfs), ja=(lang == 'ja')))
    return W, H, title


def sizeboard(fname, title, lang, size, ax=False, note=''):
    c = L[lang]
    W0, H0, *_ = SIZES[size]
    sc = 0.8 if size == 'max' else 1.0
    fw, fh = round(W0 * sc), round(H0 * sc)
    kfs = set()
    cols = []
    sts = [None, None, dict(s3='done'), dict(apple=False, notif='on')]
    for step in range(1, 5):
        ph, kf = phone(step, lang, size, 'dk', t=99999 if step != 2 else 2200, st=sts[step - 1], ax=ax)
        if kf:
            kfs.add(kf)
        cols.append(f'<div style="width: {fw}px; flex: none; display: flex; flex-direction: column; gap: 12px">'
                    f'<div style="width: {fw}px; height: {fh}px; position: relative"><div style="position: absolute; left: 0; top: 0; transform: scale({sc}); transform-origin: 0 0">{ph}</div></div>'
                    f'<p style="margin: 0; font-size: 16px; line-height: 22px; font-weight: 600; color: #D9D9DE">{step}단계</p></div>')
    W = 56 * 2 + 4 * fw + 3 * 40
    H = 44 * 2 + 96 + 24 + fh + 12 + 22 + 8
    head = (f'<div><h1 style="margin: 0; font-size: 28px; line-height: 38px; font-weight: 700; color: #F5F5F7">{E(title)}</h1>'
            f'<p style="margin: 8px 0 0; font-size: 17px; line-height: 25px; color: #B4B4BA">{E(note)}</p></div>')
    body = (f'<div style="width: {W}px; height: {H}px; box-sizing: border-box; padding: 44px 56px; background: #0A0A0B; display: flex; flex-direction: column; gap: 24px; font-family: Pretendard, -apple-system, sans-serif">'
            f'{head}<div style="display: flex; gap: 40px; align-items: flex-start">{"".join(cols)}</div></div>')
    open(os.path.join(PROJ, fname), 'w').write(doc(title, 'ko', body, W, H, '\n'.join(kfs), ja=(lang == 'ja')))
    return W, H, title


# ---------------------------------------------------------------- player (interactive)

PLAYER_JS = r"""
class Component extends DCLogic {
  constructor(props) {
    super(props);
    this.state = { step: 1, lang: 'ko', theme: 'dk', rm: false, s3: 'idle', alert3: false, apple: false, notif: 'off', alert4: false, auto: true };
  }
  componentDidMount() { this.plan(); }
  componentWillUnmount() { clearTimeout(this.tm); clearTimeout(this.tp); }
  go(patch) {
    this.setState(patch);
    clearTimeout(this.tp);
    this.tp = setTimeout(() => this.plan(), 30);
  }
  reset(step) { return { step: step, s3: 'idle', alert3: false, apple: false, notif: 'off', alert4: false }; }
  plan() {
    clearTimeout(this.tm);
    const s = this.state;
    if (!s.auto) return;
    let ms = 4800, nx = null;
    if (s.step === 1) { nx = { step: 2 }; ms = 5600; }
    else if (s.step === 2) { nx = { step: 3 }; ms = 9800; }
    else if (s.step === 3) {
      if (s.alert3) { nx = { alert3: false, s3: 'done' }; ms = 1600; }
      else if (s.s3 === 'idle') { nx = { alert3: true }; ms = 3400; }
      else { nx = { step: 4 }; ms = 2000; }
    } else if (s.step === 4) {
      if (s.alert4) { nx = { alert4: false, notif: 'on' }; ms = 1400; }
      else if (!s.apple) { nx = { apple: true }; ms = 2400; }
      else if (s.notif === 'off') { nx = { alert4: true }; ms = 1500; }
      else { nx = { step: 5 }; ms = 2800; }
    } else { nx = this.reset(1); ms = 4200; }
    this.tm = setTimeout(() => this.go(nx), ms);
  }
  manual(patch) { this.go(Object.assign({ auto: false }, patch)); }
  renderVals() {
    const s = this.state;
    const btn = (on) => 'min-height: 44px; padding: 0 16px; border-radius: 22px; font-size: 15px; font-weight: 600; cursor: pointer; border: 1.5px solid ' + (on ? '#F2C94C' : '#3B3B40') + '; background: ' + (on ? '#F2C94C' : 'transparent') + '; color: ' + (on ? '#141413' : '#D9D9DE');
    const v = { ph: 'ph ' + s.theme + (s.rm ? ' rm' : '') };
    ['ko', 'en'].forEach((l) => { for (let i = 1; i <= 5; i++) v['v_' + l + i] = s.lang === l && s.step === i; });
    v.c_done = s.s3 === 'done'; v.c_denied = s.s3 === 'denied'; v.c_s3idle = s.s3 === 'idle'; v.c_s3after = s.s3 !== 'idle';
    v.c_alert3 = s.alert3; v.c_apple = s.apple; v.c_noapple = !s.apple; v.c_on = s.notif === 'on'; v.c_off = s.notif !== 'on'; v.c_alert4 = s.alert4;
    v.h_next = () => this.manual({ step: Math.min(5, s.step + 1) });
    v.h_skip = () => this.manual({ step: 5 });
    v.h_finish = () => this.manual({ step: 5 });
    v.h_connect = () => this.manual({ alert3: true });
    v.h_allow3 = () => this.manual({ alert3: false, s3: 'done' });
    v.h_deny3 = () => this.manual({ alert3: false, s3: 'denied' });
    v.h_apple = () => this.manual({ apple: true });
    v.h_notif = () => this.manual(s.notif === 'on' ? { notif: 'off' } : { alert4: true });
    v.h_allow4 = () => this.manual({ alert4: false, notif: 'on' });
    v.h_deny4 = () => this.manual({ alert4: false, notif: 'off' });
    v.prev = () => this.manual(this.reset(Math.max(1, s.step - 1)));
    v.next = () => this.manual(this.reset(Math.min(5, s.step + 1)));
    v.restart = () => this.go(Object.assign(this.reset(1), { auto: true }));
    v.toggleAuto = () => this.go({ auto: !s.auto });
    v.setKo = () => this.setState({ lang: 'ko' }); v.setEn = () => this.setState({ lang: 'en' });
    v.setDk = () => this.setState({ theme: 'dk' }); v.setLt = () => this.setState({ theme: 'lt' });
    v.toggleRm = () => this.setState({ rm: !s.rm });
    v.sAuto = btn(s.auto); v.sKo = btn(s.lang === 'ko'); v.sEn = btn(s.lang === 'en'); v.sDk = btn(s.theme === 'dk'); v.sLt = btn(s.theme === 'lt'); v.sRm = btn(s.rm); v.sPlain = btn(false);
    v.autoLabel = s.auto ? '자동 재생 중' : '자동 재생';
    const names = ['', '1 · 하루를 한 문장으로', '2 · 세 화면', '3 · 캘린더 가져오기', '4 · 마지막 두 가지', '끝 · 오늘 화면'];
    v.stepName = names[s.step];
    const sp = '@SOFTE@';
    v.hdrStyle = 'height: 44px; flex: none; align-items: center; justify-content: space-between; display: ' + (s.step <= 4 ? 'flex' : 'none');
    v.pDots = [1, 2, 3, 4].map((i) => ({ k: i, style: 'display: block; height: 6px; border-radius: 3px; width: ' + (i === s.step ? 18 : 6) + 'px; background: ' + (i === s.step ? 'var(--sun)' : 'var(--bg4)') + (s.rm ? '' : '; transition: width @SOFTT@s ' + sp + ', background-color .25s ease-out') }));
    v.ofLabel = s.lang === 'ko' ? '4단계 중 ' + s.step + '단계' : 'Step ' + s.step + ' of 4';
    v.skipLabel = s.lang === 'ko' ? '건너뛰기' : 'Skip';
    v.skipStyle = 'min-height: 44px; padding: 0 4px; font-size: 15px; font-weight: 500; color: var(--tx2); transition: opacity .2s ease-out; opacity: ' + (s.step <= 3 ? 1 : 0) + '; pointer-events: ' + (s.step <= 3 ? 'auto' : 'none');
    v.stepDots = [1, 2, 3, 4, 5].map((i) => ({ k: i, style: 'width: ' + (i === s.step ? 22 : 8) + 'px; height: 8px; border-radius: 4px; background: ' + (i === s.step ? '#F2C94C' : '#3B3B40'), go: () => this.manual(this.reset(i)) }));
    return v;
  }
}
"""


def player(fname):
    kfs = set()
    screens = []
    for lang in ('ko', 'en'):
        c = L[lang]
        for step in range(1, 6):
            inner, kf = phone_inner(step, c, 'pro', False, None, player=True)
            if kf:
                kfs.add(kf)
            screens.append(f'<sc-if value="{{{{v_{lang}{step}}}}}" hint-placeholder-val="{{{{ {"true" if (lang == "ko" and step == 1) else "false"} }}}}"><div lang="{c["lang"]}" style="display: contents">{inner}</div></sc-if>')
    W, H = 1040, 1000
    # Fixed chrome: one header for every step, outside the per-step screens, so it never slides.
    # The active dot only changes width; Skip fades out on step 4 instead of moving.
    chrome = ('<div role="img" aria-label="{{ofLabel}}" style="{{hdrStyle}}">'
              '<div style="display: flex; gap: 6px; align-items: center"><sc-for list="{{pDots}}" as="d" hint-placeholder-count="4">'
              '<span style="{{d.style}}"></span></sc-for></div>'
              '<button type="button" onClick="{{h_skip}}" style="{{skipStyle}}">{{skipLabel}}</button></div>')
    ph = (f'<div class="{{{{ph}}}}" style="width: 402px; height: 874px; position: relative; overflow: hidden; border-radius: 56px; background: var(--bg); box-sizing: border-box; padding: 62px 20px 34px; '
          f'display: flex; flex-direction: column; flex: none; box-shadow: 0 0 0 1px rgba(128,128,128,.25), 0 30px 80px rgba(0,0,0,.5)">{chrome}{"".join(screens)}</div>')
    ctl = lambda label, h, s: f'<button type="button" onClick="{{{{{h}}}}}" style="{{{{{s}}}}}">{label}</button>'
    side = (f'<div style="flex: 1 1 auto; min-width: 0; display: flex; flex-direction: column; gap: 22px; color: #F5F5F7">'
            f'<div>{BADGE.format(c="#F2C94C")}<h1 style="margin: 0; font-size: 30px; line-height: 40px; font-weight: 700">재생해 보기</h1>'
            f'<p style="margin: 8px 0 0; font-size: 17px; line-height: 26px; color: #B4B4BA">흐름 전체가 저절로 재생돼요. 화면 속 버튼·스위치·권한 창을 직접 눌러도 돼요(누르면 자동 재생이 멈춰요). 실제 앱은 SwiftUI 스프링으로 같은 움직임을 만들어요.</p></div>'
            f'<div style="display: flex; flex-direction: column; gap: 10px"><p style="margin: 0; font-size: 14px; color: #9D9DA4; font-weight: 600">지금</p>'
            f'<p style="margin: 0; font-size: 22px; line-height: 30px; font-weight: 700">{{{{stepName}}}}</p>'
            f'<div style="display: flex; gap: 6px; align-items: center"><sc-for list="{{{{stepDots}}}}" as="d" hint-placeholder-count="5"><button type="button" aria-label="단계 {{{{d.k}}}}" onClick="{{{{d.go}}}}" style="min-height: 28px; padding: 10px 2px; display: flex; align-items: center; background: transparent; border: 0; cursor: pointer"><span style="{{{{d.style}}}}; display: block"></span></button></sc-for></div></div>'
            f'<div style="display: flex; flex-wrap: wrap; gap: 8px">{ctl("이전", "prev", "sPlain")}{ctl("다음", "next", "sPlain")}{ctl("처음부터", "restart", "sPlain")}{ctl("{{autoLabel}}", "toggleAuto", "sAuto")}</div>'
            f'<div style="display: flex; flex-wrap: wrap; gap: 8px">{ctl("한국어", "setKo", "sKo")}{ctl("English", "setEn", "sEn")}</div>'
            f'<div style="display: flex; flex-wrap: wrap; gap: 8px">{ctl("다크", "setDk", "sDk")}{ctl("라이트", "setLt", "sLt")}{ctl("동작 줄이기", "toggleRm", "sRm")}</div>'
            f'<p style="margin: 0; font-size: 15px; line-height: 23px; color: #9D9DA4">동작 줄이기를 켜면 이동·튐·반복 없이 0.2초 교차 페이드만 남아요. 브라우저 설정의 ‘동작 줄이기’도 따라요.</p></div>')
    body = (f'<div style="width: {W}px; height: {H}px; box-sizing: border-box; padding: 63px 56px; background: #0A0A0B; display: flex; gap: 56px; align-items: flex-start; font-family: Pretendard, -apple-system, sans-serif">'
            f'{ph}{side}</div>')
    open(os.path.join(PROJ, fname), 'w').write(doc('온보딩 재생해 보기', 'ko', body, W, H, '\n'.join(kfs), script=PLAYER_JS.replace('@SOFTE@', SOFT[1]).replace('@SOFTT@', str(SOFT[0]))))
    return W, H, '온보딩 · 재생해 보기 (눌러 보세요)'


# ---------------------------------------------------------------- summary + motion spec

def summary(fname):
    W, H = 1400, 1000
    steps = [
        ('1', '하루를 한 문장으로', '문장 헤드라인이 써지고 점·고리가 박혀요', '묻는 것 없음'),
        ('2', '세 화면', '같은 점이 오늘 → 캘린더 → 할 일로 모양을 바꿔요', '묻는 것 없음'),
        ('3', '캘린더 가져오기', '점이 iPhone 캘린더에서 주간 띠로 날아와요', '‘캘린더 연결’을 누를 때만 캘린더 권한'),
        ('4', '마지막 두 가지', 'Apple 로그인(선택) · 알림 스위치(설정과 같은 것)', '스위치를 켤 때만 알림 권한'),
    ]
    flow = ''.join(
        f'<div style="flex: 1 1 0; min-width: 0; padding: 22px 22px 24px; border-radius: 24px; background: #18181A; border: 1px solid rgba(255,255,255,.08); display: flex; flex-direction: column; gap: 8px">'
        f'<span style="width: 40px; height: 40px; border-radius: 20px; background: #F2C94C; color: #141413; font-size: 19px; line-height: 40px; font-weight: 700; text-align: center">{n}</span>'
        f'<p style="margin: 6px 0 0; font-size: 22px; line-height: 30px; font-weight: 700; color: #F5F5F7">{E(t)}</p>'
        f'<p style="margin: 0; font-size: 16px; line-height: 24px; color: #B4B4BA">{E(d)}</p>'
        f'<p style="margin: auto 0 0; padding-top: 10px; font-size: 15px; line-height: 22px; color: #F2C94C; font-weight: 600">{E(p)}</p></div>'
        for n, t, d, p in steps)
    changes = [
        ('이름 묻는 단계를 뺐어요', '오늘 화면이 더는 이름으로 인사하지 않아요(12/14 날씨 헤드라인 결정). 이름은 설정에서 바꿀 수 있고, Apple로 로그인하면 자동으로 채워져요.'),
        ('‘나중에 물어볼게요’ 안내 대신, 그 자리에서 물어요', '캘린더 권한은 3단계 ‘캘린더 연결’ 버튼, 알림 권한은 4단계 스위치를 켤 때만. 그 외엔 아무 창도 뜨지 않아요.'),
        ('위치는 온보딩에서 묻지 않아요', '온보딩이 끝난 뒤 오늘 화면이 처음 날씨를 가져올 때 물어요(지금 앱과 같음).'),
        ('1–3단계 오른쪽 위 ‘건너뛰기’', '바로 오늘 화면으로. 권한 창은 하나도 뜨지 않아요. 4단계는 ‘시작하기’가 끝.'),
        ('손가락으로 넘기고, 도중에 잡을 수 있어요', '단계 내용만 좌우로 넘어가고 건너뛰기·단계 점·버튼은 제자리에 있어요. 움직이는 중에 다시 잡으면 그 자리에서 따라와요(스프링).'),
    ]
    ch = ''.join(f'<li style="display: flex; gap: 16px; align-items: flex-start"><span style="flex: none; margin-top: 10px; width: 10px; height: 10px; border-radius: 5px; background: #F2C94C"></span>'
                 f'<div><p style="margin: 0; font-size: 20px; line-height: 28px; font-weight: 700; color: #F5F5F7">{E(a_)}</p><p style="margin: 2px 0 0; font-size: 16px; line-height: 24px; color: #B4B4BA">{E(b_)}</p></div></li>'
                 for a_, b_ in changes)
    qs = ['이름 단계를 빼도 될까요?', '알림 스위치는 설정 › 알림과 같은 스위치(아침 요약 + 알림), 허용 전엔 꺼져 보이고 켤 때 바로 권한 창 — 괜찮을까요?', '4단계 Apple 로그인 안내 문구(‘선택 사항이에요…’)가 괜찮을까요?']
    q = ''.join(f'<li style="font-size: 17px; line-height: 26px; color: #F5F5F7">{E(x)}</li>' for x in qs)
    body = (f'<div style="width: {W}px; height: {H}px; box-sizing: border-box; padding: 56px 64px; background: #0A0A0B; display: flex; flex-direction: column; gap: 30px; font-family: Pretendard, -apple-system, sans-serif">'
            f'<div>{BADGE.format(c="#F2C94C")}<h1 style="margin: 0; font-size: 44px; line-height: 56px; font-weight: 700; color: #F5F5F7">온보딩 시안</h1>'
            f'<p style="margin: 12px 0 0; font-size: 21px; line-height: 32px; color: #B4B4BA">첫 실행 화면을 4단계로 다시 짰어요. 각 단계의 그림이 움직이며 앱을 설명하고, 권한은 그 기능을 고르는 순간에만 물어요. 옆 ‘재생해 보기’ 보드에서 직접 눌러 볼 수 있어요.</p></div>'
            f'<div style="display: flex; gap: 16px">{flow}</div>'
            f'<div style="display: flex; gap: 48px; align-items: flex-start"><div style="flex: 3 1 0; min-width: 0"><p style="margin: 0 0 16px; font-size: 15px; font-weight: 700; color: #9D9DA4">지금 앱과 달라지는 점</p>'
            f'<ul style="margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 18px">{ch}</ul></div>'
            f'<div style="flex: 2 1 0; min-width: 0; display: flex; flex-direction: column; gap: 22px">'
            f'<div style="padding: 24px; border-radius: 24px; border: 1.5px solid #F2C94C"><p style="margin: 0 0 10px; font-size: 15px; font-weight: 700; color: #F2C94C">확인 부탁드려요</p>'
            f'<ol style="margin: 0; padding-left: 22px; display: flex; flex-direction: column; gap: 8px">{q}</ol>'
            f'<p style="margin: 14px 0 0; font-size: 15px; line-height: 23px; color: #B4B4BA">이 보드나 해당 화면에 댓글로 ‘승인’ 또는 고칠 점을 남겨 주세요. 승인 후에 앱 코드를 바꿔요.</p></div>'
            f'<div><p style="margin: 0 0 8px; font-size: 15px; font-weight: 700; color: #9D9DA4">점검한 범위</p>'
            f'<p style="margin: 0; font-size: 16px; line-height: 25px; color: #B4B4BA">iPhone SE(375×667)부터 Pro Max(440×956), 다크·라이트, 큰 글씨(접근성 크기), 동작 줄이기, VoiceOver, 가장 긴 언어(독일어·프랑스어)와 일본어. 아래 ‘크기·언어·글자’ 줄에 있어요. 문구는 한국어·영어를 먼저 쓰고, 나머지 8개 언어는 번역 담당이 옮겨요.</p></div></div></div></div>')
    open(os.path.join(PROJ, fname), 'w').write(doc('온보딩 시안 · 요약', 'ko', body, W, H))
    return W, H, '온보딩 시안 · 요약 (승인됨 · 앱 적용)'


def motion(fname):
    W, H = 1700, 1200
    sp = lambda r, d: f'spring(response {r}, damping {d})'
    rows = [
        ('고정 요소', '항상', '건너뛰기 · 단계 점 · 아래 버튼은 넘길 때 움직이지 않아요(페이지 밖에 둠). 점은 활성 점 폭 6→18만, 버튼은 라벨만 교차, 건너뛰기는 4단계에서 0.2s 페이드아웃(밀리지 않음)', sp(0.5, 0.86) + ' / easeOut 0.2s', '점 폭은 바로 바뀜'),
        ('단계 전환', '계속 · 쓸어 넘김', '움직이는 건 단계 내용(그림·제목·본문)뿐: 들어오는 쪽 x +28→0 + 페이드 / 나가는 쪽 x 0→−28, 0.18s 페이드. 그림 0ms → 제목 +40 → 본문 +80', sp(0.5, 0.86), '0.2s 교차 페이드'),
        ('쓸어 넘김', '드래그', '내용만 손가락 1:1로 따라오고 고정 요소는 그대로. 놓을 때 속도로 다음/이전 결정, 도중에 다시 잡기 가능', 'interactiveSpring → ' + sp(0.42, 0.86), '이동은 유지, 장식 없음'),
        ('1 · 카드 · 해', '진입', '카드 scale .96→1 / 해 회전 −50°→0, scale .4→1', sp(0.5, 0.86) + ' / ' + sp(0.38, 0.6), '페이드'),
        ('1 · 단어', '진입 180ms~', 'y +14→0 + 페이드, 단어마다 55ms 간격', sp(0.5, 0.86), '한 번에 페이드'),
        ('1 · 점 · 고리', '단어 사이', '위에서 떨어지며 scale .3→1(살짝 튐), 점 60ms · 고리 50ms 간격', sp(0.38, 0.6), '페이드'),
        ('1 · 반복', '2.6s 뒤, 4s 주기', '첫 고리 채움 + 숫자 굴림(.contentTransition(.numericText()))', sp(0.5, 0.86), '멈춤 · 완성 상태'),
        ('2 · 점 모양 바꾸기', '2.7s마다 · 탭 누르면 즉시', 'matchedGeometryEffect: 위치·크기·모양(막대 → 작은 점 → 고리). 탭하면 6s 자동 멈춤', sp(0.55, 0.82), '교차 페이드 · 자동 넘김 없음'),
        ('2 · 탭 하이라이트', '같은 때', 'matchedGeometryEffect로 미끄러짐', sp(0.45, 0.8), '바로 바뀜'),
        ('3 · 점 비행', '진입 550ms~', '칩 색 점 → 주간 띠, 포물선(KeyframeAnimator: x 선형, y 위로 26pt), 착지 눌림 1.25×0.7, 90ms 간격', 'keyframes 1.0s + ' + sp(0.38, 0.6), '점이 제자리에 페이드'),
        ('3 · 연결 결과', '권한 응답', '칩 체크 trim 0→1, 버튼 라벨 교차(캘린더 연결 → 계속) + 성공 햅틱', 'easeOut 0.38s', '교차 페이드'),
        ('4 · Apple 로그인', '로그인 성공', '버튼이 ‘연결됨’ 줄로 접히고 체크가 그려져요', sp(0.45, 0.85), '교차 페이드'),
        ('4 · 알림 켜짐', '허용', '배너 y −26→0 + 선명해짐, 종 흔들림 0 → 14° → −10° → 6° → 0 (0.6s) + 가벼운 햅틱', sp(0.45, 0.72), '페이드 · 흔들림 없음'),
        ('끝', '시작하기 · 건너뛰기', '온보딩 오버레이 0.35s 페이드, 오늘 헤드라인이 1단계와 같은 단어 모션으로 써짐', 'smooth 0.35s', '페이드'),
    ]
    th = ''.join(f'<th style="text-align: left; padding: 12px 14px; font-size: 14px; color: #9D9DA4; font-weight: 700; border-bottom: 1px solid #2C2C30">{x}</th>' for x in ['무엇', '언제', '어떻게 움직이나', '곡선', '동작 줄이기'])
    tr = ''.join('<tr>' + ''.join(f'<td style="padding: 10px 14px; vertical-align: top; font-size: 15px; line-height: 22px; color: {"#F5F5F7" if i == 0 else "#B4B4BA"}; font-weight: {700 if i == 0 else 400}; border-bottom: 1px solid #1F1F22">{E(x)}</td>' for i, x in enumerate(r)) + '</tr>' for r in rows)
    perf = ['구조: 고정 요소(건너뛰기·단계 점·버튼)는 페이징 영역(ScrollView .paging) 밖 safeAreaInset에 두고, 페이지 안에는 단계 내용만 넣어요.',
            '움직이는 건 transform과 opacity뿐. 글자 크기·줄바꿈은 애니메이션 중 바뀌지 않아 레이아웃 재계산이 없어요.',
            '그림은 고정 크기(340×300pt)로 그리고 화면 크기에 맞춰 scaleEffect만 해요. 점·고리는 drawingGroup으로 한 번에 그려요.',
            'PhaseAnimator·KeyframeAnimator는 그 단계가 화면에 있을 때만 돌고, 앱이 비활성화되면 멈춰요.',
            '권한 요청과 EventKit 읽기는 async라 메인 스레드를 막지 않아요. 애니메이션 중에는 저장·네트워크가 없어요.',
            '스프링은 기기 주사율(60/120Hz)을 그대로 따라요. 끊김 기준: Instruments Animation Hitches 0.']
    a11y = ['VoiceOver: 단계 제목은 헤딩. 그림은 한 요소로 묶고 설명 문장(예: “예시 문장: 일정 3개, 할 일 5개 있어요”). 반복 애니메이션은 읽지 않아요.',
            'VoiceOver를 켜면 2단계 자동 넘김이 멈추고 탭 세 개가 버튼이 돼요. 단계 점은 위·아래로 쓸어 이전/다음.',
            '동작 줄이기: 이동·튐·반복 없이 0.2s 교차 페이드만, 그림은 완성 상태로 보여요.',
            '큰 글씨(접근성 크기): 그림은 숨기고 글과 버튼만. 글은 스크롤, 버튼은 아래에 고정(두 줄까지 허용).',
            '대비: 다크·라이트 모두 앱 토큰 그대로(본문 회색 6.6:1, 버튼 글자 11:1).']
    li = lambda xs: ''.join(f'<li style="font-size: 16px; line-height: 25px; color: #B4B4BA">{E(x)}</li>' for x in xs)
    body = (f'<div style="width: {W}px; height: {H}px; box-sizing: border-box; padding: 56px 64px; background: #0A0A0B; display: flex; flex-direction: column; gap: 28px; font-family: Pretendard, -apple-system, sans-serif">'
            f'<div>{BADGE.format(c="#F2C94C")}<h1 style="margin: 0; font-size: 36px; line-height: 46px; font-weight: 700; color: #F5F5F7">모션 명세</h1>'
            f'<p style="margin: 10px 0 0; font-size: 19px; line-height: 29px; color: #B4B4BA">모든 움직임은 스프링이고 도중에 끊고 다시 잡을 수 있어요. SwiftUI: withAnimation(.spring(response:dampingFraction:)), PhaseAnimator, KeyframeAnimator, matchedGeometryEffect.</p></div>'
            f'<div style="overflow-x: auto"><table style="width: 100%; border-collapse: collapse; table-layout: fixed"><colgroup><col style="width: 11%"><col style="width: 13%"><col style="width: 40%"><col style="width: 20%"><col style="width: 16%"></colgroup><thead><tr>{th}</tr></thead><tbody>{tr}</tbody></table></div>'
            f'<div style="display: flex; gap: 48px"><div style="flex: 1 1 0; min-width: 0"><p style="margin: 0 0 10px; font-size: 15px; font-weight: 700; color: #F2C94C">성능 (60/120fps, 끊김 없이)</p><ul style="margin: 0; padding-left: 20px; display: flex; flex-direction: column; gap: 6px">{li(perf)}</ul></div>'
            f'<div style="flex: 1 1 0; min-width: 0"><p style="margin: 0 0 10px; font-size: 15px; font-weight: 700; color: #F2C94C">접근성</p><ul style="margin: 0; padding-left: 20px; display: flex; flex-direction: column; gap: 6px">{li(a11y)}</ul></div></div></div>')
    open(os.path.join(PROJ, fname), 'w').write(doc('온보딩 모션 명세', 'ko', body, W, H))
    return W, H, '온보딩 · 모션 명세'


# ---------------------------------------------------------------- build everything + index

boards = []  # (file, w, h, title, row, interactive)
boards.append(('OB-00-summary.dc.html', *summary('OB-00-summary.dc.html'), 0, False))
boards.append(('OB-01-player.dc.html', *player('OB-01-player.dc.html'), 0, True))
boards.append(('OB-02-motion.dc.html', *motion('OB-02-motion.dc.html'), 0, False))
for step in range(1, 5):
    boards.append((f'OB-KO-D{step}.dc.html', *storyboard(step, 'ko', 'dk', f'OB-KO-D{step}.dc.html', '한국어 · 다크 ·'), 1, False))
for step in range(1, 5):
    boards.append((f'OB-KO-L{step}.dc.html', *storyboard(step, 'ko', 'lt', f'OB-KO-L{step}.dc.html', '한국어 · 라이트 ·'), 2, False))
for step in range(1, 5):
    boards.append((f'OB-EN-D{step}.dc.html', *storyboard(step, 'en', 'dk', f'OB-EN-D{step}.dc.html', 'English · 다크 ·'), 3, False))
SZ = [
    ('OB-SZ-se-ko.dc.html', 'iPhone SE 375×667 · 한국어', 'ko', 'se', False, '가장 작은 화면. 그림은 화면 높이에 맞춰 줄어들고(스케일만), 글과 버튼은 그대로예요.'),
    ('OB-SZ-se-de.dc.html', 'iPhone SE 375×667 · Deutsch', 'de', 'se', False, '가장 긴 언어 중 하나. 문구는 검증용 초안이고 최종 번역은 번역 담당이 해요.'),
    ('OB-SZ-se-fr.dc.html', 'iPhone SE 375×667 · Français', 'fr', 'se', False, '버튼 ‘Connecter les calendriers’처럼 긴 라벨도 한 줄에 들어가요.'),
    ('OB-SZ-max-ja.dc.html', 'iPhone Pro Max 440×956 · 日本語 (80%)', 'ja', 'max', False, '큰 화면에서는 그림이 1.1배까지 커져요. 일본어는 Pretendard JP(캔버스에선 Noto Sans JP로 대신).'),
    ('OB-SZ-se-ax.dc.html', 'iPhone SE · 큰 글씨(접근성 크기 1) · 한국어', 'ko', 'se', True, '접근성 크기에서는 그림을 숨기고 글이 스크롤돼요(아래 흐림 + 스크롤 막대). 버튼은 아래에 고정.'),
]
for f, t, lang, size, ax, note in SZ:
    boards.append((f, *sizeboard(f, t, lang, size, ax, note), 4, False))

# The real app, captured on simulators after it was built (tools/canvas/onboarding-shots.json: blob ids).
SHOTS = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'onboarding-shots.json')))
SHOT_FRAMES = [('1', '1단계'), ('2', '2단계'), ('3', '3단계'), ('3b', '3단계 · 연결 후'), ('4', '4단계')]


def shotsboard(fname, title, key, size, light, note):
    dw, dh = (375, 667) if size == 'se' else (352, 765)   # Pro Max 440×956 shown at 80%
    cols = []
    for suf, cap in SHOT_FRAMES:
        blob = SHOTS.get(f'{key}-{suf}')
        if not blob:
            continue
        cols.append(f'<div style="width: {dw}px; flex: none; display: flex; flex-direction: column; gap: 12px">'
                    f'<img src="/_blob/{blob}" alt="실제 앱 캡처: {E(cap)}" style="display: block; width: {dw}px; height: {dh}px; border-radius: 28px; border: 1px solid {"#D6D3CC" if light else "#2A2A2E"}">'
                    f'<p style="margin: 0; font-size: 16px; line-height: 22px; font-weight: 600; color: #D9D9DE">{E(cap)}</p></div>')
    n = len(cols)
    W = 56 * 2 + n * dw + (n - 1) * 40
    H = 44 * 2 + 96 + 24 + dh + 12 + 22 + 8
    head = (f'<div><h1 style="margin: 0; font-size: 28px; line-height: 38px; font-weight: 700; color: #F5F5F7">{E(title)}</h1>'
            f'<p style="margin: 8px 0 0; font-size: 17px; line-height: 25px; color: #B4B4BA">{E(note)}</p></div>')
    body = (f'<div style="width: {W}px; height: {H}px; box-sizing: border-box; padding: 44px 56px; background: #0A0A0B; display: flex; flex-direction: column; gap: 24px; font-family: Pretendard, -apple-system, sans-serif">'
            f'{head}<div style="display: flex; gap: 40px; align-items: flex-start">{"".join(cols)}</div></div>')
    open(os.path.join(PROJ, fname), 'w').write(doc(title, 'ko', body, W, H))
    return W, H, title


APP_NOTE = '시뮬레이터에서 실제 앱을 캡처했어요. 3단계는 연결 전과 ‘전체 접근 허용’ 후, 4단계는 알림을 허용한 상태예요. 2단계 그림은 오늘→캘린더→할 일로 저절로 바뀌어요.'
APP = [
    ('OB-APP-se-dk.dc.html', 'iPhone SE 375×667 · 한국어 · 다크 — 실제 앱', 'se-dk', 'se', False),
    ('OB-APP-se-lt.dc.html', 'iPhone SE 375×667 · 한국어 · 라이트 — 실제 앱', 'se-lt', 'se', True),
    ('OB-APP-max-dk.dc.html', 'iPhone Pro Max 440×956 (80%) · 한국어 · 다크 — 실제 앱', 'max-dk', 'max', False),
    ('OB-APP-max-lt.dc.html', 'iPhone Pro Max 440×956 (80%) · 한국어 · 라이트 — 실제 앱', 'max-lt', 'max', True),
]
for f, t, key, size, light in APP:
    if any(k.startswith(key + '-') for k in SHOTS):
        boards.append((f, *shotsboard(f, t, key, size, light, APP_NOTE), 0.5, False))

ROWNAMES = {0: '온보딩 시안 · 승인됨 · 앱 적용', 0.5: '실제 앱 캡처 (구현 완료)', 1: '한국어 · 다크 — 단계별 스토리보드', 2: '한국어 · 라이트 — 단계별 스토리보드',
            3: 'English · 다크 — 단계별 스토리보드', 4: '크기·언어·글자 점검 (마지막 상태)'}

layout = {}
notes = {}
y = 0
for r in sorted(ROWNAMES):
    rb = [b for b in boards if b[4] == r]
    if not rb:
        continue
    x = 0
    rowh = max(b[2] for b in rb)
    nk = 'ob-row-app' if r == 0.5 else f'ob-row{r}'
    notes[nk] = {'x': 0, 'y': y, 'text': ROWNAMES[r], 'kind': 'title1', 'page': 'onboarding'}
    by = y + 260
    for f, w, h, title, _, inter in rb:
        e = {'x': x, 'y': by, 'w': w, 'h': h, 'title': title, 'page': 'onboarding'}
        if inter:
            e['is_interactive'] = True
        layout[f] = e
        x += w + 80
    notes[nk]['maxW'] = x - 80
    y = by + rowh + 120

json.dump({'boards': layout, 'notes': notes}, open(os.path.join(OUT, 'layout.json'), 'w'), ensure_ascii=False, indent=1)

if LIVE:
    idx = json.load(open(LIVE))
    pages = [p for p in idx.get('pages', []) if p['id'] != 'onboarding']
    at = next((i + 1 for i, p in enumerate(pages) if p['id'] == 'proposal'), 0)
    pages.insert(at, {'id': 'onboarding', 'name': '온보딩 시안 (승인됨 · 앱 적용)'})
    idx['pages'] = pages
    for k in [k for k, v in idx['boards'].items() if v.get('page') == 'onboarding' and k not in layout]:
        del idx['boards'][k]
    idx['order'] = [o for o in idx['order'] if o not in layout and o in idx['boards']]
    for f, e in layout.items():
        idx['boards'][f] = e
        idx['order'].append(f)
    for k in [k for k, v in idx.get('notes', {}).items() if v.get('page') == 'onboarding' and k not in notes]:
        del idx['notes'][k]
    idx.setdefault('notes', {}).update(notes)
    json.dump(idx, open(os.path.join(PROJ, 'canvas.json'), 'w'), ensure_ascii=False, indent=1)

for f, w, h, title, r, inter in boards:
    print(f'{f}\t{w}x{h}\t{title}')
