#!/usr/bin/env python3
"""Build the "변경안 (승인 대기)" canvas page (page id `proposal`).

    python3 -I build_proposal.py proposal-spec.json <root> <live_canvas.json>

Writes <root>/project/<file>.dc.html for every board in the spec and <root>/project/canvas.json = the live index
with the `proposal` page first, `launch.page = "proposal"`, and the spec's boards/notes added or replaced
(every other entry kept). Board kinds:
  pair   – caption + "이전 | 이후" phone images (924 × H)
  single – caption + one phone image (482 × H)
  row    – caption + any number of labelled phone images side by side
  text   – heading + numbered items or free lines (w × h from the spec)
Images are "/_blob/<id>" urls (ids in proposal-blobs.json / ko-blobs.json).
"""
import html, json, os, sys

PAGE = {"id": "proposal", "name": "변경안 (승인 대기)"}
H = 1160          # phone board height
PHONE_W, PHONE_H = 402, 874

HEAD = """<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400..700&amp;display=swap" rel="stylesheet">
<style>
body{{margin:0;background:#0A0A0B}}
.bank{{border-collapse:separate;border-spacing:0;overflow:clip}}
</style>
</helmet>
"""
TAIL = """</x-dc>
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
FONT = "font-family: 'Noto Sans KR', -apple-system, sans-serif"
e = html.escape


def caption(b):
    tag = f'<span style="display: inline-block; padding: 4px 12px; border-radius: 999px; background: #F2C94C; color: #141413; font-size: 16px; font-weight: 700; margin-right: 12px; vertical-align: 4px">{e(b["tag"])}</span>' if b.get("tag") else ""
    return (f'<h1 style="margin: 0; font-size: 30px; line-height: 40px; font-weight: 700; color: #F5F5F7">{tag}{e(b["head"])}</h1>\n'
            f'<p style="margin: 10px 0 0; font-size: 19px; line-height: 28px; color: #B4B4BA">{e(b["desc"])}</p>\n')


def phone(label, src, alt):
    return (f'<div style="display: flex; flex-direction: column; gap: 12px; width: {PHONE_W}px">\n'
            f'<p style="margin: 0; font-size: 17px; line-height: 24px; font-weight: 600; color: #D9D9DE">{e(label)}</p>\n'
            f'<img src="{src}" alt="{e(alt)}" style="display: block; width: {PHONE_W}px; height: {PHONE_H}px; border-radius: 44px; object-fit: cover; background: #18181A">\n'
            f'</div>\n')

SECTION_KO = {
    "Clear": "맑음", "Mild and lovely (clear, high 18–26 °C)": "걷기 좋은 날 (맑음, 최고 18–26 °C)", "Cloudy": "흐림",
    "Rain": "비", "Snow": "눈", "Big change from the day before (high ±7 °C / ±13 °F or more)": "전날보다 크게 바뀔 때 (최고 기온 ±7 °C 이상)",
    "Cold": "추위", "Hot": "더위",
    "Without a forecast (no permission, offline, past days, beyond the forecast)": "날씨가 없을 때 (위치 권한 없음·오프라인·지난 날·예보 범위 밖)",
}
WHEN_KO = {
    "a past day": "지난 날", "day after / later": "모레 / 그 뒤", "first snow, later": "첫눈, 그 뒤", "first snow, today": "첫눈, 오늘",
    "later, colder": "그 뒤, 더 추움", "today": "오늘", "today, 40–60 %": "오늘, 비 확률 40–60 %", "today, afternoon": "오늘, 오후",
    "today, all day": "오늘, 하루 종일", "today, bitter (low ≤ −10 °C)": "오늘, 한파 (최저 ≤ −10 °C)", "today, cold morning only": "오늘, 아침만 영하",
    "today, colder": "오늘, 더 추움", "today, evening / night": "오늘, 저녁·밤", "today, evening, nothing left": "오늘 저녁, 남은 것 없음",
    "today, events and tasks": "오늘, 일정과 할 일", "today, events only": "오늘, 일정만", "today, every task done, nothing left": "오늘, 할 일 다 끝냄",
    "today, heat wave (≥ 33 °C)": "오늘, 폭염 (≥ 33 °C)", "today, heavy (≥ 10 mm)": "오늘, 많은 비 (≥ 10 mm)", "today, in the afternoon": "오늘, 오후에",
    "today, in the evening": "오늘, 저녁에", "today, in the morning": "오늘, 아침에", "today, morning": "오늘, 아침", "today, nothing": "오늘, 아무것도 없음",
    "today, rain already over": "오늘, 비가 곧 그침", "today, tasks only": "오늘, 할 일만", "today, warmer": "오늘, 더 따뜻함", "tomorrow": "내일",
    "tomorrow / later": "내일 / 그 뒤", "tomorrow / later, nothing": "내일 / 그 뒤, 없음", "tomorrow / later, something": "내일 / 그 뒤, 있음",
    "tomorrow, colder": "내일, 더 추움", "tomorrow, timed": "내일, 시간대", "tomorrow, warmer": "내일, 더 따뜻함", "tonight": "오늘 밤",
    "tonight (low ≥ 25 °C)": "오늘 밤 (최저 ≥ 25 °C)",
}


def parse_bank(md_path):
    """[(section title, [(when, ko, en), …]), …] from the phrase-bank and no-forecast tables."""
    out, cur = [], None
    for line in open(md_path, encoding="utf-8"):
        line = line.rstrip("\n")
        if line.startswith("### ") or line.startswith("## Without"):
            cur = (line.lstrip("# ").strip(), [])
            out.append(cur)
        elif line.startswith("## "):
            cur = None
        elif cur is not None and line.startswith("| ") and not line.startswith("| When") and not line.startswith("| Situation"):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) == 3:
                cur[1].append(tuple(cells))
    return [s for s in out if s[1]]


def bank_table(title, rows, w):
    t = f'<section style="display: flex; flex-direction: column; gap: 12px">\n<h2 style="margin: 0; font-size: 26px; line-height: 34px; font-weight: 700; color: #F2C94C">{e(SECTION_KO.get(title, title))}</h2>\n'
    t += f'<table class="bank" style="width: {w}px">\n<thead><tr>'
    for label, pct in (("언제", 22), ("한국어", 41), ("English", 37)):
        t += f'<th scope="col" style="width: {pct}%; text-align: left; padding: 8px 12px; font-size: 15px; line-height: 20px; font-weight: 700; color: #8E8E96; border-bottom: 1px solid #3A3A3F">{label}</th>'
    t += '</tr></thead>\n<tbody>\n'
    for when, ko, en in rows:
        wk = WHEN_KO.get(when, when) if when else "〃"
        t += ('<tr>'
              f'<th scope="row" style="text-align: left; vertical-align: top; padding: 10px 12px; font-size: 16px; line-height: 24px; font-weight: 500; color: #A1A1A8; border-bottom: 1px solid #2A2A2E">{e(wk)}</th>'
              f'<td style="vertical-align: top; padding: 10px 12px; font-size: 19px; line-height: 27px; font-weight: 600; color: #F5F5F7; border-bottom: 1px solid #2A2A2E">{e(ko)}</td>'
              f'<td style="vertical-align: top; padding: 10px 12px; font-size: 18px; line-height: 27px; color: #D9D9DE; border-bottom: 1px solid #2A2A2E">{e(en)}</td>'
              '</tr>\n')
    t += '</tbody>\n</table>\n</section>\n'
    return t


def bank_html(b):
    w, h = b["w"], b["h"]
    sections = parse_bank(b["source"])
    col_w = (w - 128 - 64) // 2
    left = [s for s in sections if s[0] in b["left"]]
    right = [s for s in sections if s[0] not in b["left"]]
    body = f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: 56px 64px; display: flex; flex-direction: column; gap: 36px; background: #0A0A0B; {FONT}">\n'
    body += f'<div>\n<h1 style="margin: 0; font-size: 44px; line-height: 56px; font-weight: 700; color: #F5F5F7">{e(b["head"])}</h1>\n'
    for line in b.get("desc", []):
        body += f'<p style="margin: 10px 0 0; font-size: 20px; line-height: 30px; color: #B4B4BA">{e(line)}</p>\n'
    body += '</div>\n<div style="display: flex; gap: 64px; align-items: flex-start">\n'
    for col in (left, right):
        body += f'<div style="width: {col_w}px; display: flex; flex-direction: column; gap: 40px">\n'
        for title, rows in col:
            body += bank_table(title, rows, col_w)
        body += '</div>\n'
    body += '</div>\n</div>\n'
    return w, h, body


def board_html(b):
    kind = b["kind"]
    if kind in ("pair", "single"):
        w = 924 if kind == "pair" else 482
        h = b.get("h", H)
        body = f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: 40px; display: flex; flex-direction: column; gap: 28px; background: #0A0A0B; {FONT}">\n'
        body += '<div>\n' + caption(b) + '</div>\n'
        body += '<div style="display: flex; gap: 40px">\n'
        if kind == "pair":
            body += phone(b["before_label"], b["before"], b["head"] + " · 이전")
            body += phone(b["after_label"], b["after"], b["head"] + " · 이후")
        else:
            body += phone(b["after_label"], b["after"], b["head"])
        body += '</div>\n</div>\n'
        return w, h, body
    if kind == "row":
        n = len(b["phones"])
        w = 80 + n * PHONE_W + (n - 1) * 40
        h = b.get("h", H)
        body = f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: 40px; display: flex; flex-direction: column; gap: 28px; background: #0A0A0B; {FONT}">\n'
        body += '<div>\n' + caption(b) + '</div>\n'
        body += '<div style="display: flex; gap: 40px">\n'
        for label, src in b["phones"]:
            body += phone(label, src, b["head"] + " · " + label)
        body += '</div>\n</div>\n'
        return w, h, body
    if kind == "weather":
        w, h = 924, b.get("h", H)
        body = f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: 40px; display: flex; flex-direction: column; gap: 28px; background: #0A0A0B; {FONT}">\n'
        body += '<div>\n' + caption(b) + '</div>\n'
        body += '<div style="display: flex; gap: 40px">\n'
        body += phone(b["after_label"], b["after"], b["head"])
        body += f'<div style="width: {PHONE_W}px; display: flex; flex-direction: column; gap: 20px; padding-top: 36px">\n'
        for blk in b["panel"]:
            body += '<div style="padding: 24px; border-radius: 28px; background: #1C1C1E; display: flex; flex-direction: column; gap: 10px">\n'
            body += f'<p style="margin: 0; font-size: 15px; line-height: 20px; font-weight: 700; color: #F2C94C">{e(blk["label"])}</p>\n'
            for i, line in enumerate(blk.get("ko", [])):
                color = "#F5F5F7" if i == 0 else "#8E8E96"
                body += f'<p style="margin: 0; font-size: 26px; line-height: 34px; font-weight: 600; color: {color}">{e(line)}</p>\n'
            for line in blk.get("en", []):
                body += f'<p style="margin: 0; font-size: 19px; line-height: 27px; font-weight: 500; color: #C9C9CF">{e(line)}</p>\n'
            if blk.get("note"):
                body += f'<p style="margin: 0; font-size: 16px; line-height: 24px; color: #8E8E96">{e(blk["note"])}</p>\n'
            body += '</div>\n'
        body += '</div>\n</div>\n</div>\n'
        return w, h, body
    if kind == "bank":
        return bank_html(b)
    w, h = b["w"], b["h"]
    body = f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: 56px 64px; display: flex; flex-direction: column; gap: 28px; background: #0A0A0B; {FONT}">\n'
    body += f'<div>\n<h1 style="margin: 0; font-size: 44px; line-height: 56px; font-weight: 700; color: #F5F5F7">{e(b["head"])}</h1>\n'
    if b.get("desc"):
        body += f'<p style="margin: 12px 0 0; font-size: 21px; line-height: 32px; color: #B4B4BA">{e(b["desc"])}</p>\n'
    body += '</div>\n'
    if b.get("items"):
        body += '<ol style="margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 18px">\n'
        for it in b["items"]:
            body += ('<li style="display: flex; gap: 20px; align-items: flex-start">\n'
                     f'<span style="flex: none; width: 44px; height: 44px; border-radius: 22px; background: #F2C94C; color: #141413; font-size: 21px; line-height: 44px; font-weight: 700; text-align: center">{e(it["n"])}</span>\n'
                     '<div>\n'
                     f'<p style="margin: 0; font-size: 25px; line-height: 34px; font-weight: 700; color: #F5F5F7">{e(it["t"])}</p>\n'
                     f'<p style="margin: 2px 0 0; font-size: 18px; line-height: 27px; color: #B4B4BA">{e(it["d"])}</p>\n'
                     '</div>\n</li>\n')
        body += '</ol>\n'
    for sec in b.get("sections", []):
        body += f'<section style="display: flex; flex-direction: column; gap: 8px">\n<h2 style="margin: 0; font-size: 24px; line-height: 32px; font-weight: 700; color: #F2C94C">{e(sec["h"])}</h2>\n'
        for line in sec["lines"]:
            body += f'<p style="margin: 0; font-size: 19px; line-height: 28px; color: #E4E4E8">{e(line)}</p>\n'
        body += '</section>\n'
    if b.get("foot"):
        body += f'<p style="margin: 0; font-size: 17px; line-height: 26px; color: #8E8E96">{e(b["foot"])}</p>\n'
    body += '</div>\n'
    return w, h, body


def main(spec_path, root, live_path):
    spec = json.load(open(spec_path))
    canvas = json.load(open(live_path))
    proj = os.path.join(root, "project")
    os.makedirs(proj, exist_ok=True)
    pages = [p for p in canvas.get("pages", []) if p["id"] != PAGE["id"]]
    canvas["pages"] = [PAGE] + pages
    canvas["launch"] = {"view": "canvas", "page": PAGE["id"]}
    written = []
    for b in spec["boards"]:
        w, h, body = board_html(b)
        path = b["file"]
        with open(os.path.join(proj, path), "w") as f:
            f.write(HEAD.format(title=e(b["title"])) + body + TAIL.format(w=w, h=h))
        canvas["boards"][path] = {"x": b["x"], "y": b["y"], "w": w, "h": h, "title": b["title"], "page": PAGE["id"]}
        if path not in canvas["order"]:
            canvas["order"].append(path)
        written.append(path)
    for nid, n in spec.get("notes", {}).items():
        canvas["notes"][nid] = dict(n, page=PAGE["id"])
    with open(os.path.join(proj, "canvas.json"), "w") as f:
        json.dump(canvas, f, ensure_ascii=False, indent=1)
    print("\n".join(written))


if __name__ == "__main__":
    main(*sys.argv[1:4])
