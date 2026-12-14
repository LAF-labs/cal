#!/usr/bin/env python3
"""Builds the three store-material pages on the "Calendar & Tasks v2 전체 화면" canvas.

    python3 -I tools/appstore-shots/canvas_pages.py <root> <live canvas.json>

Pages (added after the existing ones; launch page untouched):
  store-icons  "앱 아이콘 후보"        IC-*.dc.html  overview + one board per icon option
  store-copy   "스토어 문구"          ST-*.dc.html  one text board per locale (from docs/appstore/listings/)
  store-shots  "스토어 스크린샷 시안"  SS-*.dc.html  overview + KO and EN 6.9" sets
Images are the /_blob urls in tools/appstore-shots/canvas-blobs.json (upload_asset, see the README there).
Writes <root>/project/<board>.dc.html and <root>/project/canvas.json (the live index + these pages/boards; every
other entry kept). Publish with publish_files, patch mode, ≤ 15 files a call, canvas.json last.
"""
import html, json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import listings

ROOT = listings.ROOT
BLOBS = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "canvas-blobs.json")))
ICONS = json.load(open(os.path.join(ROOT, "docs/appstore/icon-candidates/v2/icons.json"), encoding="utf-8"))
PAGES = [{"id": "store-icons", "name": "앱 아이콘 후보"}, {"id": "store-copy", "name": "스토어 문구"},
         {"id": "store-shots", "name": "스토어 스크린샷 시안"}]
e = html.escape

BG, FG, MUTED, DIM, LINE, CARD, SUN = "#0A0A0B", "#F5F5F7", "#B4B4BA", "#8E8E96", "#2A2A2E", "#18181B", "#F2C94C"
FONT_LINK = {
    "ko": "Noto+Sans+KR", "ja": "Noto+Sans+JP", "zh-Hans": "Noto+Sans+SC", "zh-Hant": "Noto+Sans+TC",
}
FONT_STACK = {
    "ja": "'Noto Sans JP', 'Noto Sans KR', sans-serif", "zh-Hans": "'Noto Sans SC', 'Noto Sans KR', sans-serif",
    "zh-Hant": "'Noto Sans TC', 'Noto Sans KR', sans-serif",
}


def head(title, extra_fonts=()):
    fams = ["Noto+Sans+KR"] + [f for f in extra_fonts if f != "Noto+Sans+KR"]
    q = "&amp;".join(f"family={f}:wght@400..800" for f in fams)
    return f"""<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<title>{e(title)}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?{q}&amp;display=swap" rel="stylesheet">
<style>
body{{margin:0;background:{BG}}}
a{{color:{SUN}}}a:hover{{color:#FFE08A}}
</style>
</helmet>
"""


def tail(w, h):
    return f"""</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{
  renderVals() {{
    return {{}};
  }}
}}
</script>
</body>
</html>
"""


def root_div(w, h, font="'Noto Sans KR', -apple-system, sans-serif", pad="48px 56px", gap=28):
    return (f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: {pad}; display: flex; '
            f'flex-direction: column; gap: {gap}px; background: {BG}; font-family: {font}">\n')


def h1(t, size=40):
    return f'<h1 style="margin: 0; font-size: {size}px; line-height: {round(size*1.3)}px; font-weight: 700; color: {FG}">{e(t)}</h1>\n'


def p(t, size=19, color=MUTED, weight=400, extra=""):
    return f'<p style="margin: 0; font-size: {size}px; line-height: {round(size*1.5)}px; font-weight: {weight}; color: {color}{extra}">{e(t)}</p>\n'


# --------------------------------------------------------------------------------------------- icons page

def icon_overview():
    w, h = 2010, 900
    s = head("아이콘 후보 · 한눈에 비교") + root_div(w, h)
    s += '<div style="display: flex; flex-direction: column; gap: 10px">\n'
    s += h1("앱 아이콘 후보 6종 — 한눈에 비교", 44)
    s += p("실제 홈 화면 크기(62pt)로 6개 후보를 나란히 놓고, 아래 줄에는 캘린더·할 일 앱에 흔한 색(흰+빨강, 빨강, 초록, 파랑)을 대신하는 단색 타일을 두었어요. 다른 앱 아이콘을 그린 게 아니라 색만 흉내 낸 자리표시예요.", 19)
    s += p("고르는 기준: ① 글자·숫자 없이 어느 나라에서나 읽힐 것 ② 흰·빨강·파랑·초록 아이콘 사이에서 튈 것 ③ 스포트라이트·설정 같은 아주 작은 크기에서도 형태가 남을 것 ④ 앱 안의 해(오늘)·구슬(일정)과 이어질 것.", 19)
    s += '</div>\n<div style="display: flex; gap: 30px">\n'
    for mode, label in (("light", "라이트 홈 화면"), ("dark", "다크 홈 화면"), ("tinted", "틴트(호박색) 홈 화면")):
        s += (f'<figure style="margin: 0; display: flex; flex-direction: column; gap: 10px">\n'
              f'<img src="{BLOBS["home-all-" + mode]}" alt="{label}: 후보 1–6과 흔한 색의 자리표시 아이콘" style="display: block; width: 630px; height: 270px; border-radius: 20px">\n'
              f'<figcaption style="font-size: 16px; line-height: 22px; color: {DIM}">{label} · 위: 후보 1–6 · 아래: 흔한 색 자리표시</figcaption>\n</figure>\n')
    s += '</div>\n'
    s += p("추천: 1번(해와 구슬)을 기본 아이콘으로, 출시 후 App Store 제품 페이지 A/B 테스트로 2번(노란 바탕 하루 고리)과 비교. 조사한 상위 캘린더·할 일 아이콘 28개 중 노란 바탕이나 검정 바탕+노랑은 하나도 없었어요. 3번(달력 종이)·6번(체크)은 흔한 모양이라 차별성이 약해요.", 19, "#E8D9A8")
    s += p("각 후보 보드에는 1024px 원본(기본·다크·틴트)과 홈 화면 3종(라이트·다크·틴트, 실제 크기)이 있어요. 원하는 번호를 댓글로 남겨 주세요. 섞기(예: 2의 모양 + 1의 바탕)도 가능해요. 고른 안은 Icon Composer로 리퀴드 글래스 층을 나눠 다시 만들어요.", 18, DIM)
    s += '</div>\n' + tail(w, h)
    return w, h, s


def icon_board(opt):
    n, slug = opt["n"], opt["slug"]
    w, h = 1240, 900
    s = head(f"아이콘 후보 {n} · {opt['ko']}") + root_div(w, h, gap=24)
    s += '<div style="display: flex; flex-direction: column; gap: 8px">\n'
    s += (f'<h1 style="margin: 0; font-size: 38px; line-height: 50px; font-weight: 700; color: {FG}">'
          f'<span style="display: inline-block; width: 50px; height: 50px; border-radius: 25px; background: {SUN}; color: #141413; '
          f'text-align: center; font-size: 28px; margin-right: 14px; vertical-align: 2px">{n}</span>{e(opt["ko"])} '
          f'<span style="color: {DIM}; font-weight: 500; font-size: 26px">{e(opt["en"])}</span></h1>\n')
    s += p(opt["why"], 20, "#DCDCE0")
    s += '</div>\n<div style="display: flex; gap: 40px">\n'
    for face, label in (("any", "기본 · 라이트 (App Store에도 이 그림)"), ("dark", "다크"), ("tinted", "틴트 (iOS가 색을 입힘)")):
        s += (f'<figure style="margin: 0; display: flex; flex-direction: column; gap: 10px; width: 340px">\n'
              f'<img src="{BLOBS[f"{n}-{slug}-{face}"]}" alt="후보 {n} {label}, 1024px" style="display: block; width: 340px; height: 340px; border-radius: 76px">\n'
              f'<figcaption style="font-size: 16px; line-height: 22px; color: {MUTED}">{label} · 1024 × 1024</figcaption>\n</figure>\n')
    s += '</div>\n<figure style="margin: 0; display: flex; flex-direction: column; gap: 10px">\n'
    s += (f'<img src="{BLOBS[f"home-{n}-{slug}"]}" alt="후보 {n}을 라이트·다크·틴트 홈 화면에 실제 크기로 놓은 모습" '
          f'style="display: block; width: 1140px; height: 256px; border-radius: 18px">\n'
          f'<figcaption style="font-size: 16px; line-height: 22px; color: {MUTED}">홈 화면 실제 크기(62pt) · 라이트 / 다크 / 틴트 · 둘째 칸이 Cal, 나머지는 흔한 색 자리표시</figcaption>\n</figure>\n')
    s += '</div>\n' + tail(w, h)
    return w, h, s


# --------------------------------------------------------------------------------------------- copy page

LOCALE_KO = {
    "en-US": ("영어 (미국) · 마스터", "미국·영국·캐나다·호주 + 현지화 없는 모든 나라"),
    "en-GB": ("영어 (영국)", "영국 + 한국·중국·대만·홍콩·독일·프랑스·스페인·멕시코·브라질·이탈리아에서 영어 키워드로 색인"),
    "ko": ("한국어", "대한민국 (미국 스토어에서도 색인)"),
    "ja": ("일본어", "일본"),
    "zh-Hans": ("중국어 간체", "중국 본토·싱가포르·말레이시아"),
    "zh-Hant": ("중국어 번체", "대만·홍콩·마카오"),
    "es-MX": ("스페인어 (멕시코)", "멕시코·중남미 (미국 스토어에서도 색인)"),
    "es-ES": ("스페인어 (스페인)", "스페인"),
    "fr": ("프랑스어", "프랑스·벨기에·스위스"),
    "de": ("독일어", "독일·오스트리아·스위스"),
    "pt-BR": ("포르투갈어 (브라질)", "브라질"),
    "it": ("이탈리아어", "이탈리아"),
}
ORDER = ["en-US", "en-GB", "ko", "ja", "zh-Hans", "zh-Hant", "es-MX", "es-ES", "fr", "de", "pt-BR", "it"]


def text_px(t, size):
    return sum(size if ord(c) > 0x2E80 else size * 0.56 for c in t)


def lines(t, size, width):
    return max(1, math.ceil(text_px(t, size) / width))


def memo(locale):
    for line in open(os.path.join(listings.LISTINGS, f"{locale}.md"), encoding="utf-8"):
        if line.startswith("검토 메모:"):
            return line.split(":", 1)[1].strip()
    return ""


def copy_board(locale):
    d = listings.load(locale)
    w = 980
    inner = w - 112
    font = FONT_STACK.get(locale, "'Noto Sans KR', -apple-system, sans-serif")
    title, stores = LOCALE_KO[locale]
    H = 48 * 2
    body = ""

    def label(t, count=None):
        nonlocal H
        H += 24 + 8
        c = f' <span style="color: {DIM}; font-weight: 500">· {e(count)}</span>' if count else ""
        return f'<h2 style="margin: 0; font-size: 15px; line-height: 22px; font-weight: 700; letter-spacing: .04em; color: {SUN}">{e(t)}{c}</h2>\n'

    def para(t, size=19, color=FG, weight=400):
        nonlocal H
        lh = round(size * 1.5)
        H += lines(t, size, inner) * lh
        return (f'<p style="margin: 0; font-size: {size}px; line-height: {lh}px; font-weight: {weight}; color: {color}; '
                f'white-space: pre-wrap; overflow-wrap: anywhere">{e(t)}</p>\n')

    def section(lbl, count, content):
        nonlocal H
        H += 26  # gap between sections
        return f'<section style="display: flex; flex-direction: column; gap: 8px">\n{label(lbl, count)}{content}</section>\n'

    body += '<div style="display: flex; flex-direction: column; gap: 6px">\n'
    body += f'<h1 style="margin: 0; font-size: 34px; line-height: 44px; font-weight: 700; color: {FG}; font-family: \'Noto Sans KR\', sans-serif">{e(title)} <span style="color: {DIM}; font-size: 22px; font-weight: 500">{e(locale)}</span></h1>\n'
    H += 44 + 6
    body += f'<p style="margin: 0; font-size: 16px; line-height: 24px; color: {DIM}; font-family: \'Noto Sans KR\', sans-serif">스토어: {e(stores)}</p>\n'
    H += 24
    m = memo(locale)
    if m:
        body += f'<p style="margin: 6px 0 0; font-size: 17px; line-height: 26px; color: #E8D9A8; font-family: \'Noto Sans KR\', sans-serif">검토 메모 — {e(m)}</p>\n'
        H += 6 + lines(m, 17, inner) * 26
    body += '</div>\n'

    body += section("이름", f"{len(d['name'])}/30자", para(d["name"], 24, FG, 700))
    body += section("부제", f"{len(d['subtitle'])}/30자", para(d["subtitle"], 21, FG, 500))
    body += section("프로모션 텍스트", f"{len(d['promo'])}/170자", para(d["promo"]))
    kw = d["keywords"]
    body += section("키워드", f"{len(kw.encode())}/100바이트", para(kw.replace(",", ", "), 18, "#DCDCE0"))
    desc = ""
    for line in d["description"].split("\n"):
        if not line.strip():
            desc += '<div style="height: 10px"></div>\n'
            H += 10
        else:
            is_head = line.isupper() or line.startswith(("■", "【", "◆")) or (locale == "ko" and len(line) < 16 and not line.endswith(("요.", "다.")))
            desc += para(line, 18, FG if is_head else "#DCDCE0", 700 if is_head else 400)
    body += section("설명", f"{len(d['description'])}/4000자", desc)
    body += section("이번 버전의 새로운 기능", None, para(d["whatsnew"], 18, "#DCDCE0"))
    rows = ""
    for c in d["captions"]:
        hl = c["head"].replace(" / ", " ")
        rows += ('<tr>'
                 f'<th scope="row" style="text-align: left; vertical-align: top; padding: 8px 10px 8px 0; width: 40px; font-size: 16px; line-height: 24px; color: {DIM}; border-bottom: 1px solid {LINE}">{c["n"]}</th>'
                 f'<td style="vertical-align: top; padding: 8px 10px; font-size: 18px; line-height: 26px; font-weight: 700; color: {FG}; border-bottom: 1px solid {LINE}">{e(hl)}</td>'
                 f'<td style="vertical-align: top; padding: 8px 0 8px 10px; font-size: 16px; line-height: 24px; color: {MUTED}; border-bottom: 1px solid {LINE}">{e(c["sub"])}</td>'
                 '</tr>\n')
        H += max(lines(hl, 18, inner * 0.45) * 26, lines(c["sub"], 16, inner * 0.5) * 24) + 17
    table = (f'<table style="width: 100%; border-collapse: collapse"><caption style="text-align: left; font-size: 14px; line-height: 20px; color: {DIM}; padding-bottom: 6px">'
             '스크린샷 문구 — 1·2번은 이것만 보고도 설치하고 싶어야 하는 장</caption>\n<tbody>\n' + rows + '</tbody>\n</table>\n')
    H += 26
    body += section("스크린샷 문구", None, table)
    h = int(H * 1.06) + 60
    fonts = [FONT_LINK.get(locale, "Noto+Sans+KR")]
    s = head(f"스토어 문구 · {title}", fonts) + root_div(w, h, font, gap=0).replace("gap: 0px", "gap: 26px") + body + '</div>\n' + tail(w, h)
    return w, h, s


def copy_overview():
    w, h = 980, 1240
    s = head("스토어 문구 · 원칙과 결정") + root_div(w, h, gap=22)
    s += h1("스토어 문구 — 12개 언어 초안", 40)
    s += p("영어를 마스터로 쓰고, 나머지는 번역이 아니라 그 나라 사람이 쓴 것처럼 다시 썼어요. 각 보드에서 줄마다 댓글을 달 수 있어요.", 19, "#DCDCE0")
    items = [
        ("원칙", "혜택 먼저, 짧게, 사실만. '최고', '1위' 같은 증명할 수 없는 말, 다른 앱 이름, 앱에 없는 기능(음력·공휴일·주차 번호·위젯)은 쓰지 않았어요."),
        ("시장별 조정", "독일·프랑스는 개인정보를 설명 맨 앞에. 일본·중국어는 짧은 구절과 기호 머리말. 중남미와 스페인, 간체와 번체는 어휘를 따로 골랐어요."),
        ("키워드", "이름·부제에 이미 있는 단어는 빼고, 앱스토어 자동완성에 실제로 뜨는 그 나라 검색어로 100바이트 안을 채웠어요(한·중·일 글자는 3바이트). 영국판(en-GB)은 11개 나라에서 영어 키워드 칸이 하나 더 생기는 효과라 미국판과 다른 단어로 채웠어요."),
        ("앱 언어 (12-14 결정 반영)", "앱이 10개 언어(영·한·일·중 간체·번체·스페인어·프·독·포르투갈어(브라질)·이탈리아어)로 현지화돼서, 설명 끝을 '그 나라 말 포함 10개 언어 지원'으로 바꿨어요. 스페인어는 앱의 중립 스페인어 하나에 스토어만 멕시코·스페인 두 판. 화면 이름·버튼 용어는 앱 번역을 따라 맞춰요(docs/appstore/terminology.md)."),
        ("결정 필요 ② 날씨 문구", "설명·첫 스크린샷에 '날씨'를 넣었어요(오늘 화면 날씨 헤드라인 기준). 날씨가 출시 범위에서 빠지면 그 구절을 지워요. 중국 본토판은 WeatherKit 제공 여부 확인 전이라 이미 뺐어요."),
        ("결정 필요 ④ 중국 본토", "중국 본토 스토어는 ICP 등록 번호가 있어야 올릴 수 있어요. 등록할지, v1에서는 중국 본토를 빼고 대만·홍콩(번체)만 낼지 정해 주세요."),
        ("결정 필요 ③ 이름", "'Cal — Calendar & Tasks'가 이미 쓰이고 있으면 'Cal: Calendar & Tasks' → 'Cal — Day Planner' 순으로 대체해요. 홈 화면 이름은 그대로 'Cal'."),
    ]
    for t, d in items:
        s += (f'<section style="display: flex; flex-direction: column; gap: 4px">\n'
              f'<h2 style="margin: 0; font-size: 20px; line-height: 28px; font-weight: 700; color: {SUN}">{e(t)}</h2>\n' + p(d, 18, "#DCDCE0") + '</section>\n')
    s += p("파일: docs/appstore/listings/<언어>.md · 검사: python3 -I tools/appstore-shots/check_listings.py (길이·바이트·중복)", 15, DIM)
    s += '</div>\n' + tail(w, h)
    return w, h, s


# --------------------------------------------------------------------------------------------- shots page

def shots_set(locale, label):
    d = listings.load(locale)
    fw, fh, gap = 330, 717, 26
    w = 56 * 2 + 6 * fw + 5 * gap
    h = 48 * 2 + 50 + 20 + fh + 76 + 10
    font = FONT_STACK.get(locale, "'Noto Sans KR', -apple-system, sans-serif")
    s = head(f"스크린샷 시안 · {label}") + root_div(w, h, gap=20)
    s += h1(f"{label} · 6.9\" (1320 × 2868) · 6장", 36)
    s += '<div style="display: flex; gap: 26px">\n'
    key = {"en-US": "en-US", "ko": "ko"}[locale]
    for c in d["captions"]:
        name = f"{c['n']:02d}-{c['screen']}"
        role = "단독으로 설치를 이끌어야 하는 장" if c["n"] <= 2 else {"tasks": "할 일", "editor": "추가·편집", "icons": "아이콘", "light": "라이트 + 개인정보"}[c["screen"]]
        s += (f'<figure style="margin: 0; width: {fw}px; display: flex; flex-direction: column; gap: 10px">\n'
              f'<img src="{BLOBS[f"shot-{key}-{name}"]}" alt="{e(c["head"].replace(" / ", " "))} — {e(c["sub"])}" style="display: block; width: {fw}px; height: {fh}px; border-radius: 14px">\n'
              f'<figcaption style="font-size: 15px; line-height: 22px; color: {MUTED}"><strong style="color: {FG}">{c["n"]}</strong> · {e(role)}</figcaption>\n</figure>\n')
    s += '</div>\n</div>\n' + tail(w, h)
    return w, h, s


def shots_overview():
    w, h = 2222, 600
    s = head("스크린샷 시안 · 설명") + root_div(w, h, gap=18)
    s += h1("스토어 스크린샷 시안 — 한국어·영어", 42)
    cols = [
        ("구성", ["6장, 모두 실제 앱 캡처(샘플 데이터, 9:41). 위에 짧은 헤드라인 + 한 줄 설명, 아래에 앱 화면.",
                  "1–2장은 '이것만 보고도 설치' — 오늘 화면(날씨·일정·할 일), 캘린더 한 달.",
                  "3–5장은 할 일, 추가·편집 시트, 아이콘 고르기. 6장은 라이트 모드로 '개인정보 보호'."]),
        ("디자인", ["앱과 같은 따뜻한 검정 바탕, 위쪽에 해 빛 번짐, 헤드라인 위에 카테고리 색 구슬 4개. 아이폰 베젤은 그리지 않음(애플 규정상 공식 베젤만 허용) — 둥근 화면 카드.",
                    "글꼴은 앱과 같은 Pretendard(일본어·중국어는 시스템 고딕). 긴 문구는 두 줄 안에서 자동으로 작아져요.",
                    "알파 채널 없는 PNG, 정확히 1320 × 2868. 애플이 이제 6.3\"(1206 × 2622)를 필수로 표시해 그 세트도 함께 만들어요. 6.5\"도 같은 명령."]),
        ("결정 필요", ["1장 헤드라인: 지금 '오늘 하루를 한눈에'. 날씨를 앞세울지(예: '오늘 날씨와 할 일을 한눈에') 골라 주세요.",
                       "6장: 라이트 모드 화면 + '처음부터 개인정보 보호'. 개인정보 대신 '라이트도 다크도'로 갈 수도 있어요.",
                       "다른 10개 언어는 승인 후, 앱 번역이 들어오면 그 나라 말·지역 설정(예: 독일 = 월요일 시작, 24시간)으로 찍은 화면에 현지 문구를 올려 한 명령으로 만들어요."]),
    ]
    s += '<div style="display: flex; gap: 48px">\n'
    for t, ls in cols:
        s += f'<section style="flex: 1; display: flex; flex-direction: column; gap: 10px">\n<h2 style="margin: 0; font-size: 22px; line-height: 30px; font-weight: 700; color: {SUN}">{e(t)}</h2>\n'
        for l in ls:
            s += p("• " + l, 18, "#DCDCE0")
        s += '</section>\n'
    s += '</div>\n'
    s += p("만들기: tools/appstore-shots/make.sh --locales \"en-US ko\" --sizes \"6.9 6.5\" (--capture 로 다시 찍기) · 문구는 docs/appstore/listings/<언어>.md 의 '스크린샷 문구' 표에서 읽어요.", 15, DIM)
    s += '</div>\n' + tail(w, h)
    return w, h, s


# --------------------------------------------------------------------------------------------- index

def main():
    out_root, live = sys.argv[1], sys.argv[2]
    proj = os.path.join(out_root, "project")
    os.makedirs(proj, exist_ok=True)
    idx = json.load(open(live, encoding="utf-8"))
    boards = []      # (file, page, x, y, w, h, title, html)

    w, h, s = icon_overview()
    boards.append(("IC-00-overview.dc.html", "store-icons", 0, 0, w, h, "아이콘 후보 · 한눈에 비교", s))
    y0 = h + 160
    for i, opt in enumerate(ICONS):
        w, h, s = icon_board(opt)
        x, y = (i % 2) * (w + 80), y0 + (i // 2) * (h + 120)
        boards.append((f"IC-{opt['n']}-{opt['slug']}.dc.html", "store-icons", x, y, w, h, f"아이콘 후보 {opt['n']} · {opt['ko']}", s))

    w, h, s = copy_overview()
    boards.append(("ST-00-overview.dc.html", "store-copy", 0, 0, w, h, "스토어 문구 · 원칙과 결정", s))
    x, y, rowh = w + 80, 0, h
    for i, loc in enumerate(ORDER):
        w, h, s = copy_board(loc)
        if i == 6:   # second row
            x, y = 0, max(rowh, 0) + 120
        boards.append((f"ST-{loc}.dc.html", "store-copy", x, y, w, h, f"스토어 문구 · {LOCALE_KO[loc][0]}", s))
        rowh = max(rowh, y + h) if i < 6 else rowh
        x += w + 80

    w, h, s = shots_overview()
    boards.append(("SS-00-overview.dc.html", "store-shots", 0, 0, w, h, "스크린샷 시안 · 설명", s))
    y = h + 120
    for loc, label in (("ko", "한국어"), ("en-US", "영어 (미국)")):
        w, h, s = shots_set(loc, label)
        boards.append((f"SS-{loc}.dc.html", "store-shots", 0, y, w, h, f"스크린샷 시안 · {label}", s))
        y += h + 120

    # Measured heights (content bottom + padding) from a headless render, if present: see README step 4.
    hp = os.path.join(out_root, "heights.json")
    if os.path.exists(hp):
        hm = json.load(open(hp))
        fixed = []
        for f, page, x, y, w, h, title, s in boards:
            nh = hm.get(f[:-len(".dc.html")], h)
            s = s.replace(f"height: {h}px; box-sizing", f"height: {nh}px; box-sizing", 1).replace(f'"height":{h}}}', f'"height":{nh}}}')
            fixed.append([f, page, x, y, w, nh, title, s])
        # re-flow y positions per page column so taller boards don't overlap the ones below
        for i, b in enumerate(fixed):
            above = [o for o in fixed[:i] if o[1] == b[1] and o[2] < b[2] + b[4] and b[2] < o[2] + o[4] and o[3] < b[3]]
            if above:
                b[3] = max(b[3], max(o[3] + o[5] for o in above) + 120)
        boards = [tuple(b) for b in fixed]
    pages = idx.setdefault("pages", [])
    for pg in PAGES:
        if not any(p_["id"] == pg["id"] for p_ in pages):
            pages.append(pg)
    for f, page, x, y, w, h, title, s in boards:
        open(os.path.join(proj, f), "w", encoding="utf-8").write(s)
        idx["boards"][f] = {"x": x, "y": y, "w": w, "h": h, "title": title, "page": page}
        if f not in idx["order"]:
            idx["order"].append(f)
    json.dump(idx, open(os.path.join(proj, "canvas.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("\n".join(f"{b[0]}  {b[4]}x{b[5]} @ {b[2]},{b[3]}  [{b[1]}]" for b in boards))


if __name__ == "__main__":
    main()
