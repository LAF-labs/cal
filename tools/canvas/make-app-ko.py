"""Make tools/canvas/app-ko.html: the v2 prototype in Korean, changed to look like the real app
(the reference captures in docs/screens/ko). Reads prototype/app.html, never writes it.
usage: python3 -I tools/canvas/make-app-ko.py   (from the repo root)
Every replacement must match exactly once, so a changed prototype fails loudly instead of drifting."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
src = open(os.path.join(root, 'prototype', 'app.html'), encoding='utf-8').read()
ko_css = open(os.path.join(here, 'ko.css'), encoding='utf-8').read()

R = []
def r(old, new): R.append((old, new))

# ---------- document ----------
r('<html lang="en" vid="1">', '<html lang="ko" vid="1">')
r('</style>\n</head>', '</style>\n<style id="ko">\n' + ko_css + '\n</style>\n</head>')
# extra icons the real app uses
r('  <symbol id="i-bed"', '''  <symbol id="i-dup" viewBox="0 0 24 24"><rect x="8" y="8" width="12" height="12" rx="2.6"/><path d="M16 8V6.6A2.6 2.6 0 0 0 13.4 4H6.6A2.6 2.6 0 0 0 4 6.6v6.8A2.6 2.6 0 0 0 6.6 16H8M14 11.5v5M11.5 14h5"/></symbol>
  <symbol id="i-checkc" viewBox="0 0 24 24"><circle cx="12" cy="12" r="8.6"/><path d="M8.3 12.3l2.5 2.5 4.8-5.3"/></symbol>
  <symbol id="i-grip" viewBox="0 0 24 24"><path d="M5 8h14M5 12h14M5 16h14"/></symbol>
  <symbol id="i-calg" viewBox="0 0 24 24"><rect x="4" y="5.5" width="16" height="14.5" rx="3.6"/><path d="M4 10.5h16M8.5 3.5V7M15.5 3.5V7M8 14h.01M12 14h.01M16 14h.01M8 17h.01M12 17h.01"/></symbol>
  <symbol id="i-repeat" viewBox="0 0 24 24"><path d="M4.5 11V9.6A3.6 3.6 0 0 1 8.1 6h11.4M16.5 3l3 3-3 3M19.5 13v1.4a3.6 3.6 0 0 1-3.6 3.6H4.5M7.5 21l-3-3 3-3"/></symbol>
  <symbol id="i-search" viewBox="0 0 24 24"><circle cx="10.8" cy="10.8" r="6.3"/><path d="M15.5 15.5l4.5 4.5"/></symbol>
  <symbol id="i-minus" viewBox="0 0 24 24"><path d="M5.5 12h13"/></symbol>
  <symbol id="i-bed"''')

# ---------- markup: three phones, Korean ----------
r('''<button class="tab on" aria-current="page"><svg class="ic"><use href="#i-sun"/></svg>Today</button>
      <button class="tab" aria-label="Calendar"><svg class="ic"><use href="#i-cal"/></svg></button>
      <button class="tab" aria-label="Tasks"><svg class="ic"><use href="#i-tasks"/></svg></button>
    </nav>
    <button class="add" aria-label="New"><svg class="ic"><use href="#i-plus"/></svg></button>
  </section>

  <section class="phone cal"''', '''<button class="tab on" aria-current="page"><svg class="ic"><use href="#i-sun"/></svg>오늘</button>
      <button class="tab" aria-label="캘린더"><svg class="ic"><use href="#i-cal"/></svg></button>
      <button class="tab" aria-label="할 일"><svg class="ic"><use href="#i-tasks"/></svg></button>
    </nav>
    <button class="add" aria-label="새로 만들기"><svg class="ic"><use href="#i-plus"/></svg></button>
  </section>

  <section class="phone cal"''')
r('''<button class="ctl" data-act="months" aria-expanded="false"><span class="mo">January</span> <span class="y">2026</span><svg class="ic"><use href="#i-chev"/></svg></button>
      <button class="ctl" data-act="today">Today</button>''',
  '''<button class="ctl" data-act="months" aria-expanded="false"><span class="y">2026년</span> <span class="mo">12월</span><svg class="ic"><use href="#i-chev"/></svg></button>
      <button class="ctl" data-act="today">오늘</button>''')
r('''<button class="tab" aria-label="Today"><svg class="ic"><use href="#i-sun"/></svg></button>
      <button class="tab on" aria-current="page"><svg class="ic"><use href="#i-cal"/></svg>Calendar</button>
      <button class="tab" aria-label="Tasks"><svg class="ic"><use href="#i-tasks"/></svg></button>''',
  '''<button class="tab" aria-label="오늘"><svg class="ic"><use href="#i-sun"/></svg></button>
      <button class="tab on" aria-current="page"><svg class="ic"><use href="#i-cal"/></svg>캘린더</button>
      <button class="tab" aria-label="할 일"><svg class="ic"><use href="#i-tasks"/></svg></button>''')
r('''<button class="tab" aria-label="Today"><svg class="ic"><use href="#i-sun"/></svg></button>
      <button class="tab" aria-label="Calendar"><svg class="ic"><use href="#i-cal"/></svg></button>
      <button class="tab on" aria-current="page"><svg class="ic"><use href="#i-tasks"/></svg>Tasks</button>''',
  '''<button class="tab" aria-label="오늘"><svg class="ic"><use href="#i-sun"/></svg></button>
      <button class="tab" aria-label="캘린더"><svg class="ic"><use href="#i-cal"/></svg></button>
      <button class="tab on" aria-current="page"><svg class="ic"><use href="#i-tasks"/></svg>할 일</button>''')
# drop the fourth (demo sheet) phone: the states are driven on the three live ones
a = src.index('  <section class="phone today new"')
b = src.index('</section>', a) + len('</section>\n')
src = src[:a] + src[b:]

# ---------- time: Tue 8 Dec 2026, 3:20 PM (the captures' -screenshotNow 2026-12-08T15:20), 12-hour, weeks start on Sunday ----------
r("var TODAY = 23, NOW = 9 * 60 + 28;", "var TODAY = 342, NOW = 15 * 60 + 20;")
r("var prefs = {name: 'Noor', weekStart: 1, h24: true,", "var prefs = {name: 'Noor', weekStart: 0, h24: false,")
r("var WD = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];",
  "var WD = ['일요일', '월요일', '화요일', '수요일', '목요일', '금요일', '토요일'];")
r("var WS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];", "var WS = ['일', '월', '화', '수', '목', '금', '토'];")
r("var MO = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];",
  "var MO = ['1월', '2월', '3월', '4월', '5월', '6월', '7월', '8월', '9월', '10월', '11월', '12월'];")
r("var MS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];", "var MS = MO;")
r("function short(n) { var d = dateOf(n); return WS[d.getDay()] + ' ' + d.getDate() + ' ' + MS[d.getMonth()] + (d.getFullYear() !== 2026 ? ' ' + d.getFullYear() : ''); }",
  "function short(n) { var d = dateOf(n); return (d.getFullYear() !== 2026 ? d.getFullYear() + '년 ' : '') + MO[d.getMonth()] + ' ' + d.getDate() + '일 (' + WS[d.getDay()] + ')'; }\n"
  "  function dayOnly(n) { var d = dateOf(n); return d.getDate() + '일 (' + WS[d.getDay()] + ')'; }")
r("return prefs.h24 ? h + ':' + mm : (h % 12 || 12) + ':' + mm + (h < 12 ? ' AM' : ' PM');",
  "return prefs.h24 ? h + ':' + mm : (h < 12 ? '오전 ' : '오후 ') + (h % 12 || 12) + ':' + mm;")
r("if (!prefs.h24 && ((a % 1440) < 720) === ((b % 1440) < 720)) x = x.replace(/ [AP]M$/, '');",
  "if (!prefs.h24 && ((a % 1440) < 720) === ((b % 1440) < 720)) y = y.replace(/^오[전후] /, '');")
r("function dur(m) { var h = Math.floor(m / 60), r = m % 60; return h ? h + 'h' + (r ? ' ' + r + 'm' : '') : r + 'm'; }",
  "function dur(m) { var h = Math.floor(m / 60), r = m % 60; return h ? h + '시간' + (r ? ' ' + r + '분' : '') : r + '분'; }")
r("function durWords(m) { var h = Math.floor(m / 60), r = m % 60; return (h ? h + (h === 1 ? ' hr' : ' hrs') : '') + (h && r ? ' ' : '') + (r ? r + ' min' : ''); }",
  "function durWords(m) { return dur(m); }")
r("""    if (n === TODAY) return 'today';
    if (n === TODAY + 1) return 'tomorrow';
    if (n === TODAY - 1) return 'yesterday';
    if (n > TODAY && n < TODAY + 7) return 'on ' + weekday(n);
    return 'on ' + short(n);""", """    if (n === TODAY) return '오늘';
    if (n === TODAY + 1) return '내일';
    if (n === TODAY - 1) return '어제';
    if (n > TODAY && n < TODAY + 7) return weekday(n);
    return short(n);""")
r("function plural(n, w) { return n + ' ' + w + (n === 1 ? '' : 's'); }",
  "function plural(n, w) { return (w === 'event' ? '일정 ' : '할 일 ') + n + '개'; }\n"
  "  function finalC(w) { var c = w.charCodeAt(w.length - 1); return c >= 0xAC00 && c <= 0xD7A3 && (c - 0xAC00) % 28 !== 0; }")
r("function lateLabel(n) { return n === TODAY - 1 ? 'Yesterday' : short(n).replace(/ \\w+$/, ''); }",
  "function lateLabel(n) { var d = dateOf(n); return n === TODAY - 1 ? '어제' : MO[d.getMonth()] + ' ' + d.getDate() + '일'; }")
r("var CATNAME = {work: 'Work', personal: 'Personal', home: 'Home', health: 'Health'};",
  "var CATNAME = {work: '업무', personal: '개인', home: '집', health: '건강'};")

# ---------- data: SampleData.swift, anchored on today (index 23 of the prototype's January) ----------
r("""    var o = {day: n, name: a[0], start: mins(a[1]), end: mins(a[2]), cat: CAT[tok[0]]};""",
  """    var o = {day: n, name: KO[a[0]] || a[0], icon: guessIcon(a[0], CAT[tok[0]]), autoIcon: true, start: mins(a[1]), end: mins(a[2]), cat: CAT[tok[0]]};""")
r("""  var JAN = {""", """  var KO = {
    'Team sync': '팀 싱크', 'Design review': '디자인 리뷰', 'Deep work': '집중 작업',
    'Morning routine': '아침 루틴', 'Coffee with Sam': '샘과 커피', 'Lunch break': '점심시간',
    'Farmers market': '파머스 마켓', 'Home errands': '집안일', 'Evening walk': '저녁 산책',
    'Yoga with Priya': '프리야와 요가', 'Team check-in': '팀 체크인', 'Mom’s birthday': '엄마 생신'
  };
  var JAN = {""")
r("""      var toks;
      if (y === 2026 && m === 0) toks = JAN[n] ? JAN[n].split(' ') : [];
      else {
        var w = dateOf(n).getDay(), h = (Math.imul(n, 2654435761) >>> 0) % 7;""",
  """      var toks, k = n - TODAY + 23;
      if (k - 23 < -62 || k - 23 > 92) toks = [];
      else if (k >= 1 && k <= 31) toks = JAN[k] ? JAN[k].split(' ') : [];
      else {
        var w = dateOf(n).getDay(), h = (Math.imul(k, 2654435761) >>> 0) % 7;""")
r("""        if (n === TODAY && o.name === 'Deep work') o.dnd = true;
      });
    }
    if (y === 2026 && m === 0) addEvent({day: 25, name: 'Mom’s birthday', allDay: true, start: 0, end: 1440, cat: 'home', icon: 'cake', alert: null});""",
  """      });
      if (k === 25) addEvent({day: n, name: '엄마 생신', allDay: true, start: 0, end: 1440, cat: 'home', icon: 'cake', alert: null});
    }""")
r("if (/sync|check-in/i.test(a[0]) && n !== 24 && n !== 25) o.repeat = 'Every weekday';", "")
r("if (/Yoga/.test(a[0])) o.repeat = 'Every week';", "")
r("""    [22, 'Send invoice to Lumen', 'work'],
    [23, 'Reply to Mateo’s email', 'work', 600], [23, 'Book flights to Lisbon', 'personal'], [23, 'Pick up dry cleaning', 'home', 1080],
    [23, 'Send the sync recap', 'work'], [23, 'Call Grandma', 'personal'], [23, 'Water the monstera', 'home', null, true], [23, 'Stretch for ten minutes', 'health', null, true],
    [24, 'Return library books', 'home'], [24, 'Renew gym membership', 'health'], [24, 'Wrap Idris’s present', 'personal'],
    [27, 'Renew parking permit', 'home'], [29, 'Book the dentist', 'health'],
    [null, 'Fix the balcony light', 'home'], [null, 'Plan the Lisbon itinerary', 'personal']
  ].forEach(function (r) { addTask({day: r[0], name: r[1], cat: r[2], time: r[3] == null ? null : r[3], done: r[4]}); });
  ensureMonth(2026, 0);""",
  """    [-1, '루멘에 청구서 보내기', 'work'],
    [0, '마테오 메일 답장', 'work', 600], [0, '리스본 항공권 예매', 'personal'], [0, '세탁물 찾기', 'home', 1080],
    [0, '회의 요약 보내기', 'work'], [0, '할머니께 전화', 'personal'], [0, '몬스테라 물 주기', 'home', null, true], [0, '10분 스트레칭', 'health', null, true],
    [1, '도서관 책 반납', 'home'], [1, '헬스장 회원권 갱신', 'health'], [1, '이드리스 선물 포장', 'personal'],
    [4, '주차 허가증 갱신', 'home'], [6, '치과 예약', 'health'],
    [null, '베란다 전등 고치기', 'home'], [null, '리스본 여행 일정 짜기', 'personal']
  ].forEach(function (r) { addTask({day: r[0] == null ? null : TODAY + r[0], name: r[1], cat: r[2], time: r[3] == null ? null : r[3], done: r[4]}); });
  ensureMonth(2026, 11);""")

# ---------- rows ----------
r("ring.setAttribute('aria-label', (t.done ? 'Mark not done: ' : 'Mark done: ') + t.name);",
  "ring.setAttribute('aria-label', (t.done ? '완료 취소: ' : '완료로 표시: ') + t.name);")
r("row.querySelector('small').textContent = e.allDay ? 'All day' : range(e.start, e.end);",
  "row.querySelector('small').textContent = e.allDay ? '하루 종일' : range(e.start, e.end);")

# ---------- Today ----------
r("""    var g = h < 5 || h >= 22 ? 'Still up' : h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
    return g + (nm ? ', ' + esc(nm.split(/\\s+/)[0]) : '') + (g === 'Still up' ? '?' : '.');""",
  """    var g = h < 5 || h >= 22 ? '아직 안 주무세요?' : h < 12 ? '좋은 아침이에요.' : h < 17 ? '좋은 오후예요.' : '좋은 저녁이에요.';
    return (nm ? esc(nm.split(/\\s+/)[0]) + '님, ' : '') + g;""")
r("if (!tl) html += '<p class=\"empty-day\">' + (all.length ? 'No timed events today.' : 'Nothing scheduled. The day is yours.') + '</p>';",
  "if (!tl) html += '<p class=\"empty-day\">' + (all.length ? '오늘은 시간이 정해진 일정이 없어요.' : '예정된 일정이 없어요. 자유로운 하루예요.') + '</p>';")
r("if (state.indexOf('now') > -1) meta += ' · ' + (e.end - NOW) + ' min left';",
  "if (state.indexOf('now') > -1) meta += ' · ' + (e.end - NOW) + '분 남음';")
r("ic('moon') + 'Do not disturb</span>'", "ic('moon') + '방해 금지</span>'")
r("""view.innerHTML = '<h1 class="say"></h1><nav class="week" data-week aria-label="This week"></nav>""",
  """view.innerHTML = '<button class="corner gear" data-act="settings" aria-label="설정">' + ic('gear') + '</button><h1 class="say"></h1><nav class="week" data-week aria-label="이번 주"></nav>""")
r("""      if (evs.length) h += '<span class="m">You have</span> <span class="bd" data-ev></span><span data-en></span><br><span class="m">and</span> ';
      else h += '<span class="m">No events,</span><br><span class="m">just</span> ';
      if (left.length) h += '<span class="bd r" data-rings></span><span data-n></span> <span class="m">today.</span>';
      else h += '<span data-n></span> <span class="m">done.</span>';""",
  """      if (evs.length) h += '<span class="m">오늘</span> <span class="bd" data-ev></span><span data-en></span>' + (today.length ? ',' : ' <span class="m">있어요.</span>') + '<br>';
      else h += '<span class="m">일정은 없고,</span><br>';
      if (left.length) h += '<span class="bd r" data-rings></span><span data-n></span> <span class="m">남았어요.</span>';
      else if (today.length) h += '<span class="m">할 일은</span> 모두 <span class="m">끝냈어요.</span><span data-n hidden></span>';
      else if (evs.length) h += '<span data-n hidden></span>';
      else h += '할 일도 <span class="m">없어요.</span><span data-n hidden></span>';""")
r("var shape = [evs.length > 0, left.length > 0, prefs.name, prefs.h24].join('|');",
  "var shape = [evs.length > 0, left.length > 0, today.length > 0, prefs.name, prefs.h24].join('|');")
r("count(say.querySelector('[data-n]'), left.length ? plural(left.length, 'task') : 'every task', animated);",
  "count(say.querySelector('[data-n]'), left.length ? plural(left.length, 'task') : '', animated);")
r("""el.innerHTML = w === 'sub:late' ? '<span>From earlier</span><button data-act="move-late">Move all to today</button>' : '<span>Today</span>';""",
  """el.innerHTML = w === 'sub:late' ? '<span>지난 할 일</span><button data-act="move-late">모두 오늘로</button>' : '<span>오늘</span>';""")
r("more.querySelector('span').textContent = open ? 'Show less' : 'Show ' + extraCount + ' more';",
  "more.querySelector('span').textContent = open ? '접기' : extraCount + '개 더 보기';")

# ---------- Calendar ----------
r("""      bar.querySelector('.mo').textContent = MO[m];
      bar.querySelector('.y').textContent = y;""", """      bar.querySelector('.mo').textContent = MO[m];
      bar.querySelector('.y').textContent = y + '년';""")
r("""    var line = entries.length ? '<span class="phrase"><span class="bd event-marks">' + marks + '</span>' + plural(entries.length, 'event') + '</span>' : '';
    if (pending.length) line += (entries.length ? ' ' : '') + '<span class="phrase">' + (entries.length ? '<span class="m">and</span> ' : '') + '<span class="bd r">' + rings + '</span>' + plural(pending.length, 'task') + '</span>';
    var name = d === TODAY ? 'Today' : d === TODAY + 1 ? 'Tomorrow' : weekday(d);
    var busy = entries.length + pending.length;
    var past = d < TODAY;
    say.innerHTML = '<span class="day-name">' + name + (past ? (busy === 0 ? ' was quiet.' : busy < 4 ? ' was light.' : ' was a full one.') : busy === 0 ? ' is wide open.' : busy < 4 ? ' looks easy.' : ' is a full one.') + '</span><br>' + (line ? line + '.' : '<span class="m">' + (past ? 'Nothing was planned.' : 'Tap + to plan something.') + '</span>');""",
  """    var evw = plural(entries.length, 'event');
    var line = entries.length ? '<span class="phrase"><span class="bd event-marks">' + marks + '</span>' + evw + (pending.length ? ',' : '.') + '</span>' : '';
    if (pending.length) line += (entries.length ? ' ' : '') + '<span class="phrase"><span class="bd r">' + rings + '</span>' + plural(pending.length, 'task') + '.</span>';
    var name = d === TODAY ? '오늘' : d === TODAY + 1 ? '내일' : d === TODAY - 1 ? '어제' : weekday(d);
    var busy = entries.length + pending.length;
    var past = d < TODAY;
    var topic = name + (finalC(name) ? '은' : '는');
    say.innerHTML = '<span class="day-name">' + topic + (past ? (busy === 0 ? ' 조용했어요.' : busy < 4 ? ' 여유로웠어요.' : ' 바빴어요.') : busy === 0 ? ' 비어 있어요.' : busy < 4 ? ' 여유로워요.' : ' 바빠요.') + '</span> ' + (line ? line : '<span class="m">' + (past ? '계획된 일이 없었어요.' : '+를 눌러 계획을 세워 보세요.') + '</span>');""")
r("""p.innerHTML = '<div class="mpk-h"><button data-act="py" aria-label="Previous year">' + ic('back') + '</button><b>' + s.pickY + '</b><button data-act="ny" aria-label="Next year">'""",
  """p.innerHTML = '<div class="mpk-h"><button data-act="py" aria-label="이전 해">' + ic('back') + '</button><b>' + s.pickY + '년</b><button data-act="ny" aria-label="다음 해">'""")

# ---------- Tasks ----------
r("""    ['late', 'Overdue', function""", """    ['late', '지난 할 일', function""")
r("""    ['today', 'Today', function""", """    ['today', '오늘', function""")
r("""    ['tomorrow', 'Tomorrow', function""", """    ['tomorrow', '내일', function""")
r("""    ['later', 'Later', function""", """    ['later', '나중에', function""")
r("""    ['someday', 'Someday', function""", """    ['someday', '언젠가', function""")
r("""aria-label="Task categories"><button class="chip on" data-filter="all" aria-pressed="true">All</button>""",
  """aria-label="할 일 카테고리"><button class="chip on" data-filter="all" aria-pressed="true">전체</button>""")
r("head.querySelector('span').textContent = g[0] === 'today' ? short(TODAY).replace(/ \\w+$/, '') : g[0] === 'tomorrow' ? short(TODAY + 1).replace(/ \\w+$/, '') : visible;",
  "head.querySelector('span').textContent = g[0] === 'today' ? dayOnly(TODAY) : g[0] === 'tomorrow' ? dayOnly(TODAY + 1) : visible;")
r("""    count(say.querySelector('[data-hi]'), (todo.length === 0 && done.length ? 'All done' : done.length ? 'Nice start' : 'Fresh start') + (nm ? ', ' + nm : '') + (todo.length === 0 && done.length ? '!' : '.'), false);""",
  """    count(say.querySelector('[data-hi]'), (nm ? nm + '님, ' : '') + (todo.length === 0 && done.length ? '다 끝냈어요!' : done.length ? '좋은 출발이에요.' : '새롭게 시작해요.'), false);""")
r("count(say.querySelector('[data-dn]'), done.length + ' done,', animated);", "count(say.querySelector('[data-dn]'), done.length + '개 완료,', animated);")
r("count(say.querySelector('[data-tn]'), todo.length ? todo.length + ' to go.' : 'none to go.', animated);",
  "count(say.querySelector('[data-tn]'), todo.length ? todo.length + '개 남음.' : '남은 일 없음.', animated);")

# ---------- Settings (as the app: nav rows ›, menu rows ⌄, value-only rows) ----------
a = src.index('  function renderSettings(view) {')
b = src.index('  var ALERTS = [null, 0, 5, 10, 15, 30, 60, 1440];')
src = src[:a] + r'''  // the back button scrolls away with the page's title, like the gear on Today
  var BACK = '<button class="corner back" data-act="back" aria-label="뒤로"><svg class="ic"><use href="#i-back"/></svg></button>';
  function renderSettings(view) {
    var nm = prefs.name.trim();
    var row = function (icon, label, val, act, kind, extra) {
      return '<button class="srow' + (extra || '') + '" data-act="' + act + '"><span class="si">' + ic(icon) + '</span><span class="lb">' + label + '</span>' + (val != null ? '<span class="val">' + val + '</span>' : '') + (kind === 'menu' ? ic('chev', 'chv dn') : kind === 'nav' ? ic('chev', 'chv') : '') + '</button>';
    };
    var tog = function (icon, label, key, sub) {
      return '<div class="srow"><span class="si">' + ic(icon) + '</span><span class="lb">' + label + (sub ? '<small>' + sub + '</small>' : '') + '</span><button class="sw" role="switch" data-pref="' + key + '" aria-checked="' + prefs[key] + '" aria-label="' + label + '"></button></div>';
    };
    view.innerHTML = BACK +
      '<h1 class="say st-h">설정.<br><span class="m">' + (nm ? esc(nm.split(/\s+/)[0]) + '님 취향대로.' : '내 취향대로.') + '</span></h1>' +
      '<div class="card acct"><span class="av">' + (nm ? esc(nm[0].toUpperCase()) : ic('people')) + '</span><span class="who"><b contenteditable="plaintext-only" spellcheck="false" role="textbox" aria-label="인사에 쓰는 이름" data-name>' + esc(nm) + '</b><small>' + ic('apple') + 'Apple로 로그인됨</small></span></div>' +
      '<div class="sgl">계획</div><div class="card sgrp">' +
      row('palette', '카테고리', '<span class="beadz">' + CATS.map(function (c) { return '<i class="c-' + c + '"></i>'; }).join('') + '</span>', 'cats', 'nav') +
      row('bell', '기본 알림', alertLabel(prefs.alert, false), 'c:alert', 'menu') +
      row('cal', '캘린더', '집, 가족 +2', 'noop', 'nav') + '</div>' +
      '<div class="sgl">날짜와 시간</div><div class="card sgrp">' +
      row('cal', '한 주의 시작', WD[prefs.weekStart], 'c:week', 'menu') +
      row('clock', '시간 표시', prefs.h24 ? '24시간제' : '12시간제', 'c:h24', 'menu') +
      row('clock', '기본 길이', durWords(prefs.len), 'c:len', 'menu') + '</div>' +
      '<div class="sgl">화면</div><div class="card sgrp">' +
      row('moon', '화면 모드', '시스템 설정', 'noop', 'menu') + '</div>' +
      '<div class="sgl">매일</div><div class="card sgrp">' +
      tog('sun', '아침 요약', 'summary', hm(450) + ' · 오늘 계획을 한 줄로') +
      tog('pulse', '햅틱', 'haptics') + '</div>' +
      '<div class="sgl">정보</div><div class="card sgrp">' +
      row('cloud', 'iCloud 동기화', '최신 상태', 'noop') +
      row('chat', '도움말 및 의견', null, 'noop', 'nav') +
      row('shield', '개인정보 처리방침', null, 'noop', 'nav') +
      row('book', '라이선스', null, 'noop', 'nav') + '</div>' +
      '<div class="card sgrp solo">' + row('trash', '계정 삭제', null, 'noop', 'nav', ' bad') + '</div>' +
      '<p class="st-foot">버전 1.0 (1)</p>';
  }
  function renderCats(view) {
    view.innerHTML = BACK +
      '<h1 class="say st-h">카테고리.<br><span class="bd dots">' + CATS.map(function (c) { return '<i class="c-' + c + '"></i>'; }).join('') + '</span><span class="m">계획에 색을 입혀요.</span></h1>' +
      '<div class="card catl">' + CATS.map(function (c) {
        return '<div class="crow c-' + c + '"><button class="cdot" aria-label="색과 삭제"></button><span class="lb">' + CATNAME[c] + '</span><button class="grip" aria-label="순서 바꾸기">' + ic('grip') + '</button></div>';
      }).join('') +
      '<button class="crow new"><span class="si">' + ic('plus') + '</span><span class="lb">새 카테고리</span></button></div>' +
      '<p class="st-note">색을 눌러 바꾸거나 삭제하고, 손잡이를 끌어 순서를 바꿔요.</p>';
  }
  function renderOnb(view, step) {
    var nm = prefs.name.trim().split(/\s+/)[0];
    var dots = '<div class="onb-steps" aria-label="3단계 중 ' + (step + 1) + '단계">' + [0, 1, 2].map(function (i) { return '<i' + (i === step ? ' class="on"' : '') + '></i>'; }).join('') + '</div>';
    if (step === 0) view.innerHTML = dots +
      '<h1 class="say">안녕하세요.<br><span class="m">어떻게 불러 드릴까요?</span></h1>' +
      '<div class="onb-field' + (nm ? ' filled' : '') + '" role="textbox" aria-label="이름">' + (nm ? esc(nm) : '이름') + '</div>' +
      '<p class="onb-note">인사말에만 써요. 예: “Noor님, 좋은 아침이에요.”</p>' +
      '<div class="onb-btns"><button class="sun"' + (nm ? '' : ' disabled') + '>계속</button><button class="quiet">건너뛰기</button></div>';
    else if (step === 1) view.innerHTML = dots +
      '<h1 class="say">' + (nm ? '반가워요, ' + esc(nm) + '님.' : '반가워요.') + '<br><span class="m">원하면 로그인하세요.</span></h1>' +
      '<p class="onb-body">로그인하지 않아도 계획은 내 iCloud에 저장돼요. Apple로 로그인하면 Cal이 Apple 계정에 연결되고, 이메일은 공유되지 않아요.</p>' +
      '<div class="onb-btns"><button class="apple">' + ic('apple') + 'Apple로 로그인</button><button class="quiet">나중에</button></div>';
    else view.innerHTML = dots +
      '<h1 class="say">하나만 더.<br><span class="m">필요할 때만 물어볼게요.</span></h1>' +
      '<div class="onb-asks"><p>' + ic('cal') + '다른 캘린더를 보여 주기로 할 때 캘린더 접근을.</p><p>' + ic('bell') + '첫 알림을 추가하거나 아침 요약을 켤 때 알림 권한을.</p></div>' +
      '<p class="onb-note">미리 묻지 않아요. 언제든 설정에서 바꿀 수 있어요.</p>' +
      '<div class="onb-btns"><button class="sun">시작하기</button></div>';
  }
''' + src[b:]
r("""    if (a == null) return 'No alert';
    if (a === 0) return isTask ? 'At time' : 'At start';
    if (a === 1440) return '1 day before';
    return (a >= 60 ? a / 60 + ' hour' : a + ' min') + ' before';""",
  """    if (a == null) return '알림 없음';
    if (a === 0) return isTask ? '정시' : '시작할 때';
    if (a === 1440) return '1일 전';
    return (a >= 60 ? a / 60 + '시간' : a + '분') + ' 전';""")

# ---------- screens: settings (3) and categories (4) are pushed pages ----------
r("var keys = ['today', 'cal', 'list'], titles = ['Today', 'Calendar', 'Tasks'];",
  "var keys = ['today', 'cal', 'list'], titles = ['오늘', '캘린더', '할 일'];")
r("""    if (s.index === 3) return;
    if (s.index === 0) renderToday""", """    if (s.index >= 3) return;
    if (s.index === 0) renderToday""")
r("""    var leavingSet = s.index === 3;""", """    var leavingSet = s.index >= 3;""")
r("""    var next = index === 3 ? newView(3) : (s.views[index] || newView(index));
    if (index !== 3) s.views[index] = next;""", """    var next = index >= 3 ? newView(index) : (s.views[index] || newView(index));
    if (index < 3) s.views[index] = next;""")
r("""    s.phone.classList.remove('today', 'cal', 'list', 'set');
    s.phone.classList.add(keys[index] || 'set');
    s.phone.setAttribute('aria-label', titles[index] || 'Settings');
    var dir = index === 3 ? 1 : leavingSet ? -1 : index > s.index ? 1 : -1;
    if (index !== 3) s.last = index;""", """    s.phone.classList.remove('today', 'cal', 'list', 'set', 'cats', 'onb');
    s.phone.classList.add(keys[index] || 'set');
    if (index === 4) s.phone.classList.add('cats');
    if (index >= 5) s.phone.classList.add('onb');
    s.phone.setAttribute('aria-label', titles[index] || (index === 4 ? '카테고리' : '설정'));
    var dir = index > s.index ? 1 : -1;
    if (index < 3) s.last = index;""")
r("""    if (index === 3) renderSettings(next); else syncScreen(s, false);
    if (index === 1) mountBar(s);
    if (s.dock && index !== 3) s.dock.refresh();
    var far = index === 3 || leavingSet;""", """    if (index === 3) renderSettings(next); else if (index === 4) renderCats(next); else if (index >= 5) renderOnb(next, index - 5); else syncScreen(s, false);
    if (index === 1) mountBar(s);
    if (s.dock && index < 3) s.dock.refresh();
    var far = index >= 3 || leavingSet;""")
r("""    if (index === 3) s.phone.querySelector('.back').focus({preventScroll: true});""",
  """    if (index >= 3) s.phone.querySelector('.back').focus({preventScroll: true});""")
# the gear lives in Today's scroll view (it scrolls away with the headline); back stays put
r("""    var gear = document.createElement('button');
    gear.className = 'corner gear'; gear.setAttribute('aria-label', 'Settings'); gear.innerHTML = ic('gear');
    var back = document.createElement('button');
    back.className = 'corner back'; back.setAttribute('aria-label', 'Back'); back.innerHTML = ic('back');
    s.phone.append(gear, back);
    var cornerGlass = {backdrop: s.stage, scheme: 'dark', interactive: true, tint: 'rgba(255,255,255,.06)', scale: 1.2};
    glass.attach(gear, cornerGlass);
    glass.attach(back, cornerGlass);
    gear.addEventListener('click', function () { showPage(s, 3); });
    back.addEventListener('click', function () { showPage(s, s.last || 0); });""",
  """    var back = document.createElement('button');
    back.className = 'corner back'; back.setAttribute('aria-label', '뒤로'); back.innerHTML = ic('back');
    s.phone.append(back);
    glass.attach(back, {backdrop: s.stage, scheme: 'dark', interactive: true, tint: 'rgba(255,255,255,.06)', scale: 1.2});
    back.addEventListener('click', function () { showPage(s, s.index === 4 ? 3 : (s.last || 0)); });""")

# ---------- sheet ----------
r("""'<div class="seg" role="group" aria-label="Item type"><button type="button" data-kind="event">Event</button><button type="button" data-kind="task">Task</button></div>' +
      '<button class="circ go" data-act="save" aria-label="Add">'""",
  """'<div class="seg" role="group" aria-label="항목 종류"><button type="button" data-kind="event">일정</button><button type="button" data-kind="task">할 일</button></div>' +
      '<button class="circ go" data-act="save" aria-label="추가">'""")
r("""<button class="circ" data-act="close" aria-label="Close">""", """<button class="circ" data-act="close" aria-label="닫기">""")
r("""aria-label="Category and icon"><svg class="ic"><use href="#i-fork"/></svg></button><span class="item-name" role="textbox" aria-label="Title\"""",
  """aria-label="카테고리와 아이콘"><svg class="ic"><use href="#i-fork"/></svg></button><span class="item-name" role="textbox" aria-label="제목\"""")
r("""<span>Delete</span></button>';""", """<span>삭제</span></button>';""")
r("""      if (d.done) return 'done';
      if (d.day == null) return 'someday';
      return relDay(d.day) + (d.time != null ? ' at ' + hm(d.time) : '');
    }
    if (d.allDay) return relDay(d.day) + ', all day';
    if (d.id && d.day === TODAY && d.start <= NOW && d.end > NOW) return 'now · ' + (d.end - NOW) + ' min left';
    if (d.id && d.day === TODAY && d.end <= NOW) return 'today, ended at ' + hm(d.end);
    var len = d.end - d.start;
    return relDay(d.day) + ' at ' + hm(d.start) + (len !== prefs.len ? ' for ' + durWords(len) : '');""",
  """      if (d.done) return '완료';
      if (d.day == null) return '언젠가';
      return relDay(d.day) + (d.time != null ? ' ' + hm(d.time) : '');
    }
    if (d.allDay) return relDay(d.day) + ' 종일';
    if (d.id && d.day === TODAY && d.start <= NOW && d.end > NOW) return '지금 · ' + (d.end - NOW) + '분 남음';
    if (d.id && d.day === TODAY && d.end <= NOW) return '오늘 ' + hm(d.end) + '에 끝남';
    var len = d.end - d.start;
    return relDay(d.day) + ' ' + hm(d.start) + (len !== prefs.len ? '부터 ' + durWords(len) : '');""")
r("var label = (d.id ? 'Edit ' : 'New ') + d.kind;", "var label = (d.id ? (task ? '할 일 편집' : '일정 편집') : (task ? '새 할 일' : '새 일정'));")
r("inl.setAttribute('aria-label', d.done ? 'Mark not done' : 'Mark done');", "inl.setAttribute('aria-label', d.done ? '완료 취소' : '완료로 표시');")
r("inl.setAttribute('aria-label', 'Change icon');", "inl.setAttribute('aria-label', '아이콘');")
r("name.dataset.ph = task ? 'New task' : 'New event';", "name.dataset.ph = task ? '새 할 일' : '새 일정';")
r("""      date: ic('cal') + (d.day == null ? 'No date' : short(d.day).replace(/ 2026$/, '')),
      time: ic('clock') + (task ? (d.time == null ? 'Any time' : hm(d.time)) : d.allDay ? 'All day' : range(d.start, d.end)),""",
  """      date: ic('cal') + (d.day == null ? '날짜 없음' : short(d.day)),
      time: ic('clock') + (task ? (d.time == null ? '시간 미정' : hm(d.time)) : d.allDay ? '종일' : range(d.start, d.end)),""")
r("sh.querySelector('.del span').textContent = 'Delete ' + d.kind;", "sh.querySelector('.del span').textContent = task ? '할 일 삭제' : '일정 삭제';")
r("go.setAttribute('aria-label', d.id ? 'Save' : task ? 'Add task' : 'Add event');", "go.setAttribute('aria-label', d.id ? '저장' : task ? '할 일 추가' : '일정 추가');")
r("""var msg = d.day == null ? 'Saved to Someday. Give it a date when you’re ready.' : d.day === TODAY ? 'Lands in today’s list' + (d.time != null ? ' at ' + hm(d.time) + '.' : '.') : 'Shows up ' + relDay(d.day) + '.';""",
  """var msg = d.day == null ? '언젠가에 저장돼요. 준비되면 날짜를 정하세요.' : d.day === TODAY ? (d.time != null ? '오늘 목록 ' + hm(d.time) + '에 들어가요.' : '오늘 목록에 들어가요.') : relDay(d.day) + ' 목록에 나타나요.';""")
r("""var msg = d.allDay ? 'Shows above the timeline all day.' : clash ? 'Overlaps with ' + clash.name + ' at ' + hm(clash.start) + '.' : before ? 'Fits nicely after ' + (/ with |’s|'s|\\d/.test(before.name) ? before.name : 'the ' + before.name.charAt(0).toLowerCase() + before.name.slice(1)) + '.' : others.length ? 'Nothing else around then.' : 'The day is wide open.';""",
  """var msg = d.allDay ? '하루 종일 타임라인 위에 보여요.' : clash ? hm(clash.start) + ' ' + clash.name + ' 일정과 겹쳐요.' : before ? before.name + ' 다음에 딱 맞아요.' : others.length ? '그 즈음엔 다른 일정이 없어요.' : '이날은 비어 있어요.';""")
r("""(d.kind === 'task' ? '<button class="txt' + (d.day == null ? ' on' : '') + '" data-act="nodate">No date</button>' : '') +
      '<button data-act="dp-prev" aria-label="Previous month">' + ic('back') + '</button><button data-act="dp-next" aria-label="Next month">'""",
  """(d.kind === 'task' ? '<button class="txt' + (d.day == null ? ' on' : '') + '" data-act="nodate">날짜 없음</button>' : '') +
      '<button data-act="dp-prev" aria-label="이전 달">' + ic('back') + '</button><button data-act="dp-next" aria-label="다음 달">'""")
r("""return '<div class="ph-h"><b>' + MO[m] + ' <span>' + y + '</span></b>""", """return '<div class="ph-h"><b>' + MO[m] + ' <span>' + y + '년</span></b>""")
r("""var head = '<div class="allrow"><b>' + (task ? 'Set a time' : 'All day') + '</b><button class="sw" role="switch" data-act="' + (task ? 'hastime' : 'allday') + '" aria-checked="' + (task ? d.time != null : d.allDay) + '" aria-label="' + (task ? 'Set a time' : 'All day') + '"></button></div>';""",
  """var head = '<div class="allrow"><b>' + (task ? '시간 설정' : '종일') + '</b><button class="sw" role="switch" data-act="' + (task ? 'hastime' : 'allday') + '" aria-checked="' + (task ? d.time != null : d.allDay) + '" aria-label="' + (task ? '시간 설정' : '종일') + '"></button></div>';""")
r("""<small>At</small><b>""", """<small>시간</small><b>""")
r("""<small>Starts</small><b>""", """<small>시작</small><b>""")
r("""<small>Ends</small><b>""", """<small>종료</small><b>""")
r("""'<span class="plus">+1 day</span>'""", """'<span class="plus">+1일</span>'""")
r("""wheelCol('am', ['AM', 'PM'], h < 12 ? 0 : 1, 'ap')""", """wheelCol('am', ['오전', '오후'], h < 12 ? 0 : 1, 'ap')""")
r("""(a == null ? 'None' : alertLabel(a, task).replace(' before', ''))""", """(a == null ? '없음' : alertLabel(a, task).replace(' 전', ''))""")
r("""'<p class="ap-note">' + (task ? 'Alerts need a time.' : 'New events start with ' + alertLabel(prefs.alert).toLowerCase() + '. Change it in Settings.') + '</p>';""",
  """'<p class="ap-note">' + (task ? '알림을 받으려면 시간을 정하세요.' : '새 일정은 ‘' + alertLabel(prefs.alert) + '’ 알림으로 시작해요. 설정에서 바꿀 수 있어요.') + '</p>';""")
r("""<b>Icon</b><span class="ph-nav"><button class="txt' + (d.autoIcon ? ' on' : '') + '" data-act="autoicon">Auto</button>""",
  """<b>아이콘</b><span class="ph-nav"><button class="txt' + (d.autoIcon ? ' on' : '') + '" data-act="autoicon">자동</button>""")
r("""a.innerHTML = '<h3>Discard changes?</h3><p></p><div class="btns"><button class="keep" data-act="keep">Keep editing</button><button class="bad" data-act="discard">Discard changes</button></div>';
    a.querySelector('p').textContent = s.draft.name ? 'Your edits to “' + s.draft.name + '” won’t be saved.' : 'This won’t be saved.';""",
  """a.innerHTML = '<h3>변경 사항을 버릴까요?</h3><p></p><div class="btns"><button class="keep" data-act="keep">계속 편집</button><button class="bad" data-act="discard">변경 사항 버리기</button></div>';
    a.querySelector('p').textContent = s.draft.name ? '‘' + s.draft.name + '’ 수정 내용이 저장되지 않아요.' : '저장되지 않아요.';""")
r("""      var where = result.day == null ? 'Someday' : short(result.day).replace(/ 2026$/, '');""", """      var where = result.day == null ? '언젠가' : short(result.day);""")
r("""      if (!before) toast(s, 'Added to ' + where, s.index === 3 ? null : 'Show',""", """      if (!before) toast(s, where + '에 추가했어요', s.index >= 3 ? null : '보기',""")
r("""      else if (moved) toast(s, 'Moved to ' + where, 'Undo',""", """      else if (moved) toast(s, where + '(으)로 옮겼어요', '실행 취소',""")
r("""toast(s, 'Deleted “' + item.name + '”', 'Undo',""", """toast(s, '‘' + item.name + '’ 삭제했어요', '실행 취소',""")
r("""if (t.done && s.index === 2) toast(s, 'Done “' + t.name + '”', 'Undo',""", """if (t.done && s.index === 2) toast(s, '‘' + t.name + '’ 완료했어요', '실행 취소',""")
r("""toast(s, plural(moved.length, 'task') + ' moved to today', 'Undo',""", """toast(s, plural(moved.length, 'task') + '를 오늘로 옮겼어요', '실행 취소',""")
r("""    if (s.sheet || s.index === 3) return;
    opts = opts || {};""", """    if (s.sheet || s.index >= 3) return;
    opts = opts || {};""")

# ---------- clicks ----------
r("""    if (s.index === 3) return settingsClick(s, e);""", """    if (e.target.closest('.gear')) { showPage(s, 3); return; }
    if (e.target.closest('.view .back')) { showPage(s, s.index === 4 ? 3 : (s.last || 0)); return; }
    if (s.index >= 3) return settingsClick(s, e);""")
r("""    if (!r) return;
    var a = r.dataset.act;
    if (a === 'c:week')""", """    if (!r) return;
    var a = r.dataset.act;
    if (a === 'cats') { showPage(s, 4); return; }
    if (a === 'c:week')""")
r("""      else if (s.index === 3) showPage(s, s.last || 0);""", """      else if (s.index >= 3) showPage(s, s.index === 4 ? 3 : (s.last || 0));""")
r("""var s = {phone: phone, stage: phone.querySelector('.stage'), view: phone.querySelector('.view'), index: index, last: index, views: [], ym: ymOf(TODAY), sel: index === 1 ? 27 : TODAY};""",
  """var s = {phone: phone, stage: phone.querySelector('.stage'), view: phone.querySelector('.view'), index: index, last: index, views: [], ym: ymOf(TODAY), sel: TODAY};""")
r("""    s.views[index] = s.view;
    screens.set(phone, s);""", """    s.views[index] = s.view;
    screens.set(phone, s);
    window.KO = window.KO || {screens: [], api: {openSheet: openSheet, closeSheet: closeSheet, showPage: showPage, chooseDay: chooseDay, shiftMonth: shiftMonth, toggleMonths: toggleMonths, setPanel: setPanel, update: update, requestClose: requestClose, remove: remove, toggleTask: toggleTask, find: find, tasks: tasks, events: events, syncAll: syncAll, renderList: renderList, paintSheet: paintSheet, renderPanel: renderPanel}};
    window.KO.screens.push(s);""")

# ---------- sheet 2.0 (2026-12-08): repeat chip + panel, icon row → its own sheet ----------
import json as _json
import glob as _glob
_xc = {}
for _f in _glob.glob(os.path.join(root, 'Packages/CalKit/Sources/*/Resources/Localizable.xcstrings')) + [os.path.join(root, 'App/Localizable.xcstrings')]:
    if os.path.exists(_f): _xc.update(_json.load(open(_f, encoding='utf-8'))['strings'])
def _ko(k): return ((_xc.get(k) or {}).get('localizations', {}).get('ko', {}).get('stringUnit', {}) or {}).get('value') or k
_groups = [('Work & talk', 'people video laptop code briefcase pen mail chat phone money present mic flag'),
           ('Food & fun', 'fork cup drink cake gift heart star music film ticket camera'),
           ('Health & sport', 'dumbbell run pulse yoga ball bike wave leaf cross pill tooth'),
           ('Travel', 'plane suitcase train car pin'),
           ('Home & errands', 'cart bag book cap home wrench bed scissors paw moon cal')]
ICON_GROUPS = [[_ko(t), g.split()] for t, g in _groups]
r("""<button class="chip" data-panel="alert"></button></div></div>""",
  """<button class="chip" data-panel="alert"></button><button class="chip" data-panel="repeat"></button></div></div>""")
r("""      alert: ic('bell') + alertLabel(d.alert, task)
    };""", """      alert: ic('bell') + alertLabel(d.alert, task),
      repeat: ic('repeat') + repLabel(d.rep)
    };""")
r("""(k === 'alert' && d.alert == null));""", """(k === 'alert' && d.alert == null) || (k === 'repeat' && !d.rep));""")
r("""    alertChip.hidden = task && (d.day == null || d.time == null) && d.alert == null;""",
  """    alertChip.hidden = task && (d.day == null || d.time == null) && d.alert == null;
    sh.querySelector('.props [data-panel="repeat"]').hidden = task;""")
r("""  function catPanel(s) {
    return '<div class="cp">' + CATS.map(function (c) { return '<button class="c-' + c + (s.draft.cat === c ? ' on' : '') + '" data-cat="' + c + '" aria-pressed="' + (s.draft.cat === c) + '"><i class="dot"></i>' + CATNAME[c] + '</button>'; }).join('') + '</div>' +
      (s.draft.kind === 'event' ? iconPanel(s) : '');
  }""", """  var REPS = [[null, '안 함'], ['d', '매일'], ['wd', '평일마다'], ['w', '매주'], ['2w', '2주마다'], ['m', '매월']];
  var REPW = {d: '매일', wd: '평일마다', w: '매주', '2w': '2주마다', m: '매월'};
  var ICON_GROUPS = """ + _json.dumps(ICON_GROUPS, ensure_ascii=False) + """;
  function repLabel(r) { return !r ? '반복 안 함' : REPW[r.f] + (r.end === 'count' ? ' · ' + r.n + '회' : r.end === 'date' ? ' · ' + short(r.until) + '까지' : ''); }
  function repeatPanel(s) {
    var r = s.draft.rep, f = r ? r.f : null, end = r ? r.end || 'never' : 'never';
    var h = '<div class="ap rp">' + REPS.map(function (o) { return '<button data-act="rep" data-f="' + o[0] + '" class="' + (f === o[0] ? 'on' : '') + '" aria-pressed="' + (f === o[0]) + '">' + o[1] + '</button>'; }).join('') + '</div>';
    if (!r) return h;
    h += '<p class="rp-l">반복 종료</p><div class="ap rp-end">' + [['never', '끝나지 않음'], ['date', '날짜 지정'], ['count', '횟수 지정']].map(function (o) { return '<button data-act="rep-end" data-e="' + o[0] + '" class="' + (end === o[0] ? 'on' : '') + '" aria-pressed="' + (end === o[0]) + '">' + o[1] + '</button>'; }).join('') + '</div>';
    if (end === 'count') h += '<div class="rp-n"><span>반복 횟수</span><button class="circ" data-act="rep-less" aria-label="한 번 줄이기">' + ic('minus') + '</button><b>' + r.n + '회</b><button class="circ" data-act="rep-more" aria-label="한 번 늘리기">' + ic('plus') + '</button></div>';
    return h;
  }
  function catPanel(s) {
    var d = s.draft;
    return '<div class="cp">' + CATS.map(function (c) { return '<button class="c-' + c + (d.cat === c ? ' on' : '') + '" data-cat="' + c + '" aria-pressed="' + (d.cat === c) + '"><i class="dot"></i>' + CATNAME[c] + '</button>'; }).join('') + '</div>' +
      (d.kind === 'event' ? '<button class="irow" data-act="iconsheet"><span class="ii">' + ic(d.icon || guessIcon(d.name, d.cat)) + '</span><span class="lb">아이콘</span><span class="val">' + (d.autoIcon ? '자동' : '') + '</span>' + ic('fwd', 'chv') + '</button>' : '');
  }
  // the icon sheet: its own sheet over the editor; choosing or closing returns to the editor
  function openIconSheet(s) {
    var d = s.draft, cur = d.autoIcon ? null : d.icon;
    var el = document.createElement('div');
    el.className = 'isheet c-' + d.cat; el.setAttribute('role', 'dialog'); el.setAttribute('aria-label', '아이콘 고르기');
    el.innerHTML = '<div class="is-top"><button class="circ" data-act="is-close" aria-label="닫기">' + ic('x') + '</button><b>아이콘 고르기</b></div>' +
      '<div class="is-search">' + ic('search') + '<span>아이콘 검색</span></div>' +
      '<button class="is-auto' + (d.autoIcon ? ' on' : '') + '" data-act="autoicon"><span class="ii">' + ic(guessIcon(d.name, d.cat)) + '</span><span class="lb"><b>자동</b><small>제목에 맞춰 골라요</small></span></button>' +
      '<div class="is-body">' + ICON_GROUPS.map(function (g) {
        return '<p class="is-g">' + g[0] + '</p><div class="is-grid">' + g[1].map(function (n) { return '<button data-icon="' + n + '" class="' + (n === cur ? 'on' : '') + '" aria-label="' + n + '" aria-pressed="' + (n === cur) + '">' + ic(n) + '</button>'; }).join('') + '</div>';
      }).join('') + '</div>';
    s.phone.appendChild(el); s.isheet = el;
    return el;
  }
  function closeIconSheet(s) { if (s.isheet) { s.isheet.remove(); s.isheet = null; } }""")
r("""p.innerHTML = k === 'date' ? datePanel(s) : k === 'time' ? timePanel(s) : k === 'cat' ? catPanel(s) : k === 'alert' ? alertPanel(s) : k === 'icon' ? iconPanel(s) : wellHTML(s);""",
  """p.innerHTML = k === 'date' ? datePanel(s) : k === 'time' ? timePanel(s) : k === 'cat' ? catPanel(s) : k === 'alert' ? alertPanel(s) : k === 'repeat' ? repeatPanel(s) : k === 'icon' ? iconPanel(s) : wellHTML(s);""")
r("""      if (act === 'autoicon') { update(s, function (x) { x.autoIcon = true; x.icon = null; }); return; }""",
  """      if (act === 'autoicon') { update(s, function (x) { x.autoIcon = true; x.icon = null; }); return; }
      if (act === 'iconsheet') { openIconSheet(s); return; }
      if (act === 'rep') { update(s, function (x) { var f = b.dataset.f === 'null' ? null : b.dataset.f; x.rep = f ? Object.assign({end: 'never', n: 10}, x.rep, {f: f}) : null; }); return; }
      if (act === 'rep-end') { update(s, function (x) { x.rep.end = b.dataset.e; if (x.rep.end === 'date' && !x.rep.until) x.rep.until = x.day + 28; }); return; }
      if (act === 'rep-less' || act === 'rep-more') { update(s, function (x) { x.rep.n = Math.max(2, Math.min(99, x.rep.n + (act === 'rep-more' ? 1 : -1))); }); return; }""")
r("""function snapshot(o) { return JSON.stringify(o, ['kind', 'name', 'day', 'start', 'end', 'allDay', 'time', 'cat', 'alert', 'icon', 'done']); }""",
  """function snapshot(o) { return JSON.stringify(o, ['kind', 'name', 'day', 'start', 'end', 'allDay', 'time', 'cat', 'alert', 'icon', 'done', 'rep', 'f', 'end', 'n', 'until']); }""")
r("""renderList: renderList, paintSheet: paintSheet, renderPanel: renderPanel}};""",
  """renderList: renderList, paintSheet: paintSheet, renderPanel: renderPanel, openIconSheet: openIconSheet, closeIconSheet: closeIconSheet}};""")

for old, new in R:
    n = src.count(old)
    if n != 1:
        sys.exit('expected exactly one match (found %d) for:\n%s' % (n, old[:300]))
    src = src.replace(old, new)

# headline/body copy left in English anywhere visible would show up here
import re as _re
sp = _re.search(r'<svg class="sprite".*?</svg>', src, _re.S).group(0)
open(os.path.join(here, 'sprite-ko.svg'), 'w', encoding='utf-8').write(sp)
out = os.path.join(here, 'app-ko.html')
open(out, 'w', encoding='utf-8').write(src)
print('wrote', out, len(src), 'bytes')
