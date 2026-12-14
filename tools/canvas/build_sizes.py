#!/usr/bin/env python3
"""Build the "기기 크기별 점검" canvas page (page id `sizes`).

    python3 -I build_sizes.py sizes-spec.json <blobs.json> <root> <live_canvas.json>

sizes-spec.json lists rows (one board per phone size or condition) and text boards; blobs.json maps
"<dir>/<shot>" (e.g. "se/ko-dark/01-today") to "/_blob/<id>". Writes <root>/project/SZ-*.dc.html and
<root>/project/canvas.json = the live index plus the `sizes` page (added after the first page), its boards
and notes added or replaced; every other entry is kept as it is.
"""
import html, json, os, sys

PAGE = {"id": "sizes", "name": "기기 크기별 점검"}
IMG_H = 760          # every screenshot is drawn this tall; width follows the phone's aspect ratio
PAD, GAP = 40, 32
FONT = "font-family: 'Noto Sans KR', -apple-system, sans-serif"
e = html.escape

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


def tag(text, color="#F2C94C"):
    return (f'<span style="display: inline-block; padding: 4px 12px; border-radius: 999px; background: {color}; color: #141413; '
            f'font-size: 16px; line-height: 22px; font-weight: 700; margin-right: 12px; vertical-align: 4px">{e(text)}</span>')


def row_html(r, blobs):
    pw, ph = r["pt"]
    iw = round(IMG_H * pw / ph)
    shots = r["shots"]
    w = PAD * 2 + len(shots) * iw + (len(shots) - 1) * GAP
    head_h = 40 + (10 + 28 if r.get("desc") else 0)
    h = PAD * 2 + head_h + 28 + 24 + 12 + IMG_H + (16 + 26 if any(s.get("note") for s in shots) else 0)
    body = f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: {PAD}px; display: flex; flex-direction: column; gap: 28px; background: #0A0A0B; {FONT}">\n<div>\n'
    t = tag(r["tag"], r.get("tag_color", "#F2C94C")) if r.get("tag") else ""
    body += f'<h1 style="margin: 0; font-size: 30px; line-height: 40px; font-weight: 700; color: #F5F5F7">{t}{e(r["head"])}</h1>\n'
    if r.get("desc"):
        body += f'<p style="margin: 10px 0 0; font-size: 19px; line-height: 28px; color: #B4B4BA; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{e(r["desc"])}</p>\n'
    body += f'</div>\n<div style="display: flex; gap: {GAP}px; align-items: flex-start">\n'
    for s in shots:
        src = blobs[s["img"]]
        body += (f'<figure style="margin: 0; width: {iw}px; display: flex; flex-direction: column; gap: 12px">\n'
                 f'<figcaption style="font-size: 17px; line-height: 24px; font-weight: 600; color: #D9D9DE">{e(s["label"])}</figcaption>\n'
                 f'<img src="{src}" alt="{e(r["head"] + " · " + s["label"])}" style="display: block; width: {iw}px; height: {IMG_H}px; border-radius: {round(iw * r.get("radius", 0.11))}px; object-fit: cover; background: #18181A">\n')
        if s.get("note"):
            body += f'<p style="margin: 4px 0 0; font-size: 16px; line-height: 22px; color: {s.get("note_color", "#F2C94C")}">{e(s["note"])}</p>\n'
        body += '</figure>\n'
    body += '</div>\n</div>\n'
    return w, h, body


def text_html(b):
    w, h = b["w"], b["h"]
    body = f'<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: 56px 64px; display: flex; flex-direction: column; gap: 28px; background: #0A0A0B; {FONT}">\n'
    body += f'<div>\n<h1 style="margin: 0; font-size: 44px; line-height: 56px; font-weight: 700; color: #F5F5F7">{e(b["head"])}</h1>\n'
    for line in b.get("desc", []):
        body += f'<p style="margin: 12px 0 0; font-size: 21px; line-height: 32px; color: #B4B4BA">{e(line)}</p>\n'
    body += '</div>\n'
    if b.get("items"):
        body += '<ol style="margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 18px">\n'
        for it in b["items"]:
            body += ('<li style="display: flex; gap: 20px; align-items: flex-start">\n'
                     f'<span style="flex: none; width: 44px; height: 44px; border-radius: 22px; background: {b.get("badge", "#F2C94C")}; color: #141413; font-size: 21px; line-height: 44px; font-weight: 700; text-align: center">{e(it["n"])}</span>\n'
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


def main():
    spec_path, blobs_path, root, live_path = sys.argv[1:5]
    spec = json.load(open(spec_path, encoding="utf-8"))
    blobs = json.load(open(blobs_path, encoding="utf-8"))
    live = json.load(open(live_path, encoding="utf-8"))
    os.makedirs(os.path.join(root, "project"), exist_ok=True)
    boards, notes = {}, {}
    y = 0
    for section in spec["sections"]:
        if section.get("title"):
            y += 260
            notes[section["id"]] = {"x": 0, "y": y - 260 + 20, "text": section["title"], "kind": "title1", "page": PAGE["id"]}
        x, row_h, row_w = 0, 0, 0
        for b in section["boards"]:
            if b["kind"] == "row":
                w, h, body = row_html(b, blobs)
            else:
                w, h, body = text_html(b)
            if b.get("newline") and x:
                y += row_h + 120
                x, row_h = 0, 0
            path = f'SZ-{b["id"]}.dc.html'
            with open(os.path.join(root, "project", path), "w", encoding="utf-8") as f:
                f.write(HEAD.format(title=e(b.get("title", b["head"]))) + body + TAIL.format(w=w, h=h))
            boards[path] = {"x": x, "y": y, "w": w, "h": h, "title": b.get("title", b["head"]), "page": PAGE["id"]}
            x += w + 80
            row_w = max(row_w, x - 80)
            row_h = max(row_h, h)
        if section.get("title"):
            notes[section["id"]]["maxW"] = row_w
        y += row_h + 120

    pages = [p for p in live.get("pages", []) if p["id"] != PAGE["id"]]
    pages.insert(1 if pages else 0, PAGE)
    live["pages"] = pages
    for k in [k for k, v in live["boards"].items() if v.get("page") == PAGE["id"] and k not in boards]:
        del live["boards"][k]
    live["order"] = [k for k in live["order"] if k in live["boards"] and k not in boards]
    for k in [k for k, v in live.get("notes", {}).items() if v.get("page") == PAGE["id"]]:
        del live["notes"][k]
    live["boards"].update(boards)
    live["order"] += list(boards)
    live.setdefault("notes", {}).update(notes)
    with open(os.path.join(root, "project", "canvas.json"), "w", encoding="utf-8") as f:
        json.dump(live, f, ensure_ascii=False, indent=1)
    print("\n".join(f"{k} {v['w']}x{v['h']} @{v['x']},{v['y']}" for k, v in boards.items()))


if __name__ == "__main__":
    main()
