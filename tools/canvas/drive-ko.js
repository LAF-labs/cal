// Paste into the browser pane on http://127.0.0.1:8765/app-ko.html (snapserver.py serving tools/canvas) after snap.js:
// drives the Korean copy through every captured state of the real app (docs/screens/ko) and snaps each one.
// await driveKO()  → list of "name:ok"
window.driveKO = async () => {
  const P = [...document.querySelectorAll('.phone')], S = KO.screens, A = KO.api, out = [];
  const byName = n => A.tasks.find(t => t.name === n) || A.events.find(e => e.name === n && e.day === 342);
  const shot = async (name, i) => { await wait(120); out.push(await snap(name, P[i])); };
  const T = S[0], C = S[1], L = S[2];
  await shot('01-today', 0); await shot('03-calendar', 1); await shot('06-tasks', 2);
  // 02 Today: the tasks card opened, scrolled to its end
  T.view.querySelector('.tasks .more').click(); await wait(700);
  T.view.scrollTop = T.view.scrollHeight; await shot('02-today-tasks-open', 0);
  T.view.querySelector('.tasks .more').click(); await wait(700); T.view.scrollTop = 0;
  // 04–05 Calendar
  A.toggleMonths(C, true); await wait(400); await shot('04-calendar-months', 1); A.toggleMonths(C, false);
  A.shiftMonth(C, -1); await wait(50); A.chooseDay(C, 309); await wait(500); await shot('05-calendar-other-month', 1);
  // 23 swipe actions on 세탁물 찾기
  const rowOf = n => L.view.querySelector('.task[data-id="' + byName(n).id + '"]');
  let r = rowOf('세탁물 찾기'); r.classList.add('swiped');
  const acts = document.createElement('div'); acts.className = 'swipe-acts';
  acts.innerHTML = '<button class="sun" aria-label="내일로 옮기기"><svg class="ic"><use href="#i-sun"/></svg></button><button class="bad" aria-label="삭제"><svg class="ic"><use href="#i-trash"/></svg></button>';
  r.appendChild(acts); await shot('23-swipe-actions', 2); r.classList.remove('swiped'); acts.remove();
  // 24 context menu on 리스본 항공권 예매
  r = rowOf('리스본 항공권 예매');
  const top = r.getBoundingClientRect().top - P[2].getBoundingClientRect().top + (r.offsetHeight - 44) / 2;
  const scrim = document.createElement('div'); scrim.className = 'cm-scrim';
  const lift = document.createElement('div'); lift.className = 'cm-lift c-personal'; lift.style.top = top + 'px';
  lift.innerHTML = '<i></i><span>리스본 항공권 예매</span>';
  const menu = document.createElement('div'); menu.className = 'cmenu'; menu.setAttribute('role', 'menu'); menu.style.top = (top - 316) + 'px';
  const it = (ic, t, cls) => '<button role="menuitem"' + (cls ? ' class="' + cls + '"' : '') + '><svg class="ic"><use href="#i-' + ic + '"/></svg>' + t + '</button>';
  menu.innerHTML = it('checkc', '완료로 표시') + it('pen', '편집') + it('sun', '내일로 옮기기') + it('calg', '날짜 선택…') + it('dup', '복제') + '<hr>' + it('trash', '삭제', 'bad');
  P[2].append(scrim, lift, menu); await shot('24-context-menu', 2); scrim.remove(); lift.remove(); menu.remove();
  // 07 work filter, 마테오 done (toast still up)
  L.view.querySelector('[data-filter="work"]').click(); await wait(400);
  A.toggleTask(L, byName('마테오 메일 답장').id); await wait(1200);
  L.view.querySelector('.filters').scrollLeft = 0; await shot('07-tasks-filter-done', 2);
  { const m = byName('마테오 메일 답장'); m.done = false; m.sortDone = false; A.syncAll(L); L.view.querySelector('[data-filter="all"]').click(); await wait(300); }
  // 08–12 new event sheet and its panels
  A.openSheet(T, null, {instant: true}); await wait(300); await shot('08-sheet-new-event', 0);
  for (const [k, name] of [['date', '09-sheet-date'], ['time', '10-sheet-time'], ['cat', '11-sheet-category-icon'], ['alert', '12-sheet-alert']]) {
    A.setPanel(T, k); await wait(450); await shot(name, 0); A.setPanel(T, k); await wait(100);
  }
  // 11b the icon sheet (from the category panel's 아이콘 row); 12b weekly, 10 times
  A.setPanel(T, 'cat'); await wait(300); A.openIconSheet(T); await wait(200); await shot('11b-icon-sheet', 0);
  A.closeIconSheet(T); A.setPanel(T, 'cat'); await wait(100);
  A.update(T, d => { d.rep = {f: 'w', end: 'count', n: 10}; }, false); A.setPanel(T, 'repeat'); await wait(450);
  await shot('12b-sheet-repeat', 0); A.setPanel(T, 'repeat'); A.update(T, d => { d.rep = null; }, false); await wait(100);
  A.closeSheet(T); await wait(500);
  // 13 new task without a date
  A.openSheet(T, null, {instant: true, draft: {kind: 'task', day: null, alert: null}}); await wait(200);
  A.setPanel(T, 'date'); await wait(450); await shot('13-sheet-new-task-nodate', 0); A.closeSheet(T); await wait(500);
  // 14–15 edit an event, then close with changes
  A.openSheet(T, byName('집중 작업').id, {instant: true}); await wait(300); await shot('14-edit-event', 0);
  A.update(T, d => { d.alert = 30; }, false); A.requestClose(T); await wait(400); await shot('15-edit-discard', 0);
  A.closeSheet(T); await wait(500);
  // 16–17 edit a task, delete it (마테오 open again, as in the capture)
  // 16–17 as captured: Today scrolled to its end (tasks card closed)
  T.view.scrollTop = T.view.scrollHeight;
  A.openSheet(T, byName('리스본 항공권 예매').id, {instant: true}); await wait(300); await shot('16-edit-task', 0);
  A.remove(T); await wait(700); await shot('17-toast-deleted', 0);
  P[0].querySelectorAll('.toast').forEach(t => t.remove());
  T.view.scrollTop = 0;
  // 18–20 settings, its bottom, categories
  A.showPage(T, 3); await wait(500); await shot('18-settings', 0);
  // scrolled until 시간 표시 is the first row under the top fade (as captured)
  { const row = T.view.querySelectorAll('.sgrp')[1].children[1]; T.view.scrollTop = row.getBoundingClientRect().top - T.view.getBoundingClientRect().top - 49; } P[0].classList.add('scrolled');
  await shot('19-settings-bottom', 0); T.view.scrollTop = 0; P[0].classList.remove('scrolled');
  A.showPage(T, 4); await wait(500); await shot('20-categories-manager', 0);
  // 21–22 onboarding
  A.showPage(T, 5); await wait(500); await shot('21-onboarding-1', 0);
  A.showPage(T, 6); await wait(500); await shot('22-onboarding-2', 0);
  return out;
};
