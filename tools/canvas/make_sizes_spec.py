#!/usr/bin/env python3
"""Writes sizes-spec.json for build_sizes.py (the "기기 크기별 점검" page). Image keys are
"<device dir>/<combo>/<shot>" under the size sweep's output (tools/sizes/sweep.sh)."""
import json, sys

KEY = [("01-today", "오늘"), ("03-calendar", "캘린더"), ("06-tasks", "할 일"),
       ("25-editor-keyboard", "편집 + 키보드"), ("11b-icon-sheet", "아이콘 시트"), ("18-settings", "설정")]
SIZES = [  # id, dir, heading, points, corner radius (share of width)
    ("se", "se2", "iPhone SE (2·3세대) · 375×667 pt · 홈 버튼", (375, 667), 0.0),
    ("mini", "mini", "iPhone 13 mini · 5.4\" · 375×812 pt", (375, 812), 0.12),
    ("i13", "i13", "iPhone 13·14 · 6.1\" 노치 · 390×844 pt", (390, 844), 0.12),
    ("i16", "i16", "iPhone 16 · 6.1\" Dynamic Island · 393×852 pt", (393, 852), 0.13),
    ("pro", "pro", "iPhone 17 Pro · 6.3\" · 402×874 pt", (402, 874), 0.13),
    ("i11", "i11", "iPhone 11 · 6.1\" LCD · 414×896 pt", (414, 896), 0.1),
    ("air", "air", "iPhone Air · 6.5\" · 420×912 pt", (420, 912), 0.13),
    ("i14plus", "i14plus", "iPhone 14 Plus · 6.7\" 노치 · 428×926 pt", (428, 926), 0.12),
    ("plus", "plus", "iPhone 16 Plus · 6.7\" · 430×932 pt", (430, 932), 0.13),
    ("promax", "promax", "iPhone 17 Pro Max · 6.9\" · 440×956 pt", (440, 956), 0.13),
]
PT = {s[1]: (s[3], s[4]) for s in SIZES}
PT["se"] = PT["se2"]   # earlier SE captures (XXXL, light)


def row(id, key_dir, head, shots, desc=None, tag=None, newline=True, tag_color=None):
    dev = key_dir.split("/")[0]
    pt, rad = PT[dev]
    r = {"kind": "row", "id": id, "head": head, "pt": pt, "radius": rad, "newline": newline,
         "shots": [{"img": s[0] if "/" in s[0] else f"{key_dir}/{s[0]}", "label": s[1], **({"note": s[2]} if len(s) > 2 else {})} for s in shots]}
    if desc: r["desc"] = desc
    if tag: r["tag"] = tag
    if tag_color: r["tag_color"] = tag_color
    return r


FIXES = [
    {"n": "1", "t": "(이전 온보딩) 키보드가 ‘계속’·‘건너뛰기’를 가림 → 고쳤다가, 새 온보딩으로 대체",
     "d": "이름 입력 화면에서 고쳤는데, 승인된 새 4단계 온보딩에는 입력 칸이 없어 지금은 해당 없어요. 버튼이 화면 안에서 눌리는지는 UI 테스트로 계속 확인해요."},
    {"n": "2", "t": "빈 제목에서 키보드 ✓를 누르면 ‘새 일정’ 안내 글자가 사라짐 → 그대로 유지",
     "d": "모든 기종. ✓는 입력만 마치고, 제목 칸에 빈 줄이 들어가지 않아요."},
    {"n": "3", "t": "할 일 날짜 패널: ‘12월 2026년’이 ‘2026 / 년’으로 줄바꿈 → 한 줄",
     "d": "SE·mini + 손쉬운 사용 큰 글자(AX3). 한 줄에 안 들어가면 글자가 조금 작아져요."},
    {"n": "✓", "t": "문제없음 확인",
     "d": "탭 섬·+ 버튼과 홈 표시줄/홈 버튼 · 주간 줄·월 달력 폭 · 칩 줄바꿈 · 아이콘 시트 5칸 · 설정 행 · 짧은 화면의 시트 높이(스크롤) · 키보드와 입력 칸 · 24시간제."},
    {"n": "T", "t": "회귀 테스트",
     "d": "단위 테스트(제목 ✓ 처리, 주간 줄 폭) + UI 테스트 9개를 가장 작은 SE와 가장 큰 Pro Max에서 실행."},
]
QUESTIONS = [
    {"n": "1", "t": "삭제 토스트의 제목이 잘려요",
     "d": "좁은 화면·큰 글자에서 ‘리스본…’ 삭제했어요처럼 잘려요. 두 줄까지 보여 줄까요, 지금처럼 둘까요?"},
    {"n": "2", "t": "SE(홈 버튼)에서 탭 섬 아래·옆으로 목록이 비쳐요",
     "d": "아래 여백이 좁아 카드 글자가 섬 밑과 + 옆으로 보여요. 아래쪽 흐림을 더 진하게·길게 할까요?"},
    {"n": "3", "t": "가장 큰 글자(AX3)에서 설정 행의 ›·값이 혼자 다음 줄로 내려가요",
     "d": "읽을 수는 있어요. 그대로 둘까요, 값과 ›를 제목 아래 한 줄로 정리할까요?"},
    {"n": "4", "t": "SE 캘린더는 월 달력이 화면 대부분이라 일정이 한 개쯤만 보여요",
     "d": "작은 화면에서만 달력 칸을 조금 줄일까요, 스크롤로 충분할까요?"},
    {"n": "✓", "t": "(해결됨) 온보딩 중 위치 권한 알림",
     "d": "이제 앱이 스스로 위치를 묻지 않아요. ‘오늘’의 ‘내 위치 날씨 보기’나 설정 › 날씨의 ‘지금 허용’을 누를 때만 물어요 (보드 13 승인)."},
]


def main(out):
    sections = []
    sections.append({"id": "sz-top", "title": None, "boards": [
        {"kind": "text", "id": "00-summary", "head": "기기 크기별 점검 · 고친 것", "title": "요약 · 고친 것과 확인 범위", "w": 1400, "h": 1120,
         "desc": ["iOS 26이 지원하는 iPhone 10종(375–440 pt)에서 26개 화면을 한국어·영어, 다크·라이트로 찍어 확인했어요.",
                  "SE와 Pro Max에서는 큰 글자(XXXL)·가장 큰 글자(AX3)·24시간제도 확인했어요. 이 페이지의 화면은 모두 고친 뒤예요."],
         "items": FIXES, "newline": False},
        {"kind": "text", "id": "01-questions", "head": "정해 주세요 · 디자인 질문", "title": "디자인 질문 (결정 필요)", "w": 1400, "h": 1120, "badge": "#7FB2FF",
         "desc": ["버그가 아니라 모양을 바꾸는 일이라 손대지 않았어요. 근거 화면은 맨 아래 줄에 있어요."],
         "items": QUESTIONS, "newline": False}]})
    sections.append({"id": "sz-rows", "title": "크기별 주요 화면 · 한국어 · 다크",
                     "boards": [row(i, f"{d}/ko-dark", h, KEY) for i, d, h, _, _ in SIZES]})
    special = [
        row("se-ax3", "se2/ko-dark-ax3", "SE · 가장 큰 글자 (AX3)", [("01-today", "오늘"), ("03-calendar", "캘린더"), ("06-tasks", "할 일"), ("25-editor-keyboard", "편집 + 키보드"), ("13-sheet-new-task-nodate", "할 일 날짜 패널"), ("19-settings-bottom", "설정 아래쪽")], tag="AX3"),
        row("se-xxxl", "se/ko-dark-xxxl", "SE · 큰 글자 (XXXL)", [("01-today", "오늘"), ("06-tasks", "할 일"), ("17-toast-deleted", "삭제 토스트"), ("25-editor-keyboard", "편집 + 키보드"), ("11b-icon-sheet", "아이콘 시트"), ("18-settings", "설정")], tag="XXXL"),
        row("promax-ax3", "promax/ko-dark-ax3", "Pro Max · 가장 큰 글자 (AX3)", [("01-today", "오늘"), ("03-calendar", "캘린더"), ("06-tasks", "할 일"), ("25-editor-keyboard", "편집 + 키보드"), ("13-sheet-new-task-nodate", "할 일 날짜 패널"), ("18-settings", "설정")], tag="AX3"),
        row("promax-xxxl", "promax/ko-dark-xxxl", "Pro Max · 큰 글자 (XXXL)", [("01-today", "오늘"), ("06-tasks", "할 일"), ("17-toast-deleted", "삭제 토스트"), ("25-editor-keyboard", "편집 + 키보드"), ("11b-icon-sheet", "아이콘 시트"), ("18-settings", "설정")], tag="XXXL"),
        row("se-en-h24", "se2/en-dark-h24", "SE · English · 24시간제", [("01-today", "Today"), ("03-calendar", "Calendar"), ("10-sheet-time", "시간 패널"), ("25-editor-keyboard", "편집 + 키보드"), ("17-toast-deleted", "삭제 토스트"), ("18-settings", "Settings")], tag="EN · 24h"),
        row("promax-ko-h24", "promax/ko-dark-h24", "Pro Max · 한국어 · 24시간제", [("01-today", "오늘"), ("03-calendar", "캘린더"), ("10-sheet-time", "시간 패널"), ("25-editor-keyboard", "편집 + 키보드"), ("14-edit-event", "일정 편집"), ("18-settings", "설정")], tag="24h"),
        row("promax-en", "promax/en-dark", "Pro Max · English · 다크", KEY, tag="EN"),
        row("promax-en-light", "promax/en-light", "Pro Max · English · 라이트", KEY, tag="EN · 라이트"),
        row("se-ko-light", "se/ko-light", "SE · 한국어 · 라이트", KEY, tag="라이트"),
        row("i16-en-light", "i16/en-light", "iPhone 16 · English · 라이트", KEY, tag="EN · 라이트"),
        row("mini-en-light", "mini/en-light", "iPhone 13 mini · English · 라이트", KEY, tag="EN · 라이트"),
    ]
    sections.append({"id": "sz-special", "title": "특수 조건 · 큰 글자 · 24시간제 · 영어 · 라이트", "boards": special})
    sections.append({"id": "sz-fixes", "title": "고친 곳 · 이전과 이후 (SE)", "boards": [
        row("fix-onboarding", "se2/ko-dark", "1 · (이전 온보딩) 버튼이 키보드에 가려짐 · 새 온보딩으로 대체됨", [
            ("se2/ko-dark-preonb/UNHITTABLE-onboarding", "이전 · 계정 삭제 뒤", "계속·건너뛰기가 키보드 밑"),
            ("se2/ko-dark/21b-onboarding-keyboard", "이후 · 계정 삭제 뒤", "키보드 위에 보여요"),
            ("se2/ko-dark/27-onboarding-live", "이후 · 처음 실행")], tag="대체됨", tag_color="#9A9AA2"),
        row("fix-title", "se2/ko-dark", "2 · 빈 제목에서 ✓", [
            ("se2/ko-dark/28-return-empty-title", "이후 · ✓를 눌러도 ‘새 일정’ 유지")], tag="고침", tag_color="#7ED69B", newline=False),
        row("fix-header", "se2/ko-dark-ax3", "3 · 날짜 패널 머리글 (AX3)", [
            ("se/ko-dark-ax3/13-sheet-new-task-nodate", "이전", "‘2026 / 년’ 줄바꿈"),
            ("se2/ko-dark-ax3/13-sheet-new-task-nodate", "이후", "한 줄")], tag="고침", tag_color="#7ED69B", newline=False),
    ]})
    sections.append({"id": "sz-evidence", "title": "디자인 질문의 근거 화면", "boards": [
        row("q1-toast", "se/ko-dark-xxxl", "질문 1 · 토스트 제목 잘림", [
            ("se/ko-dark-xxxl/17-toast-deleted", "SE · XXXL"), ("se2/en-dark-h24/17-toast-deleted", "SE · English")], tag="질문 1", tag_color="#7FB2FF"),
        row("q2-dock", "se2/ko-dark", "질문 2 · 탭 섬 주변 비침 (SE)", [
            ("se2/ko-dark/01-today", "오늘"), ("se2/ko-dark/06-tasks", "할 일")], tag="질문 2", tag_color="#7FB2FF", newline=False),
        row("q3-ax3", "se2/ko-dark-ax3", "질문 3 · AX3 설정 행", [
            ("se2/ko-dark-ax3/19-settings-bottom", "SE · AX3"), ("promax/ko-dark-ax3/19-settings-bottom", "Pro Max · AX3")], tag="질문 3", tag_color="#7FB2FF"),
        row("q4-calendar", "se2/ko-dark", "질문 4 · SE 캘린더", [
            ("se2/ko-dark/03-calendar", "SE"), ("promax/ko-dark/03-calendar", "Pro Max (비교)")], tag="질문 4", tag_color="#7FB2FF", newline=False),
    ]})
    json.dump({"sections": sections}, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    keys = sorted({s["img"] for sec in sections for b in sec["boards"] if b["kind"] == "row" for s in b["shots"]})
    print("\n".join(keys))


if __name__ == "__main__":
    main(sys.argv[1])
