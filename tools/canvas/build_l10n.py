"""Page "다국어 점검" (id l10n) of the Design canvas: Today, Calendar, Tasks, editor and Settings in all 10 languages,
dark, iPhone 17 Pro (6.3"). One row per language, one capture board per screen.
usage: python3 -I build_l10n.py <blobs.json> <live canvas.json> <out project dir>
blobs.json maps "<lang>-<n>" (e.g. "ja-1") to an uploaded asset url. Writes L10N-<lang>-<n>.dc.html boards and the merged
canvas.json (page l10n first, launch on it; every other page untouched). Captures: ko-shots/Tests/L10nShots.swift."""
import json, os, sys

LANGS = [("en", "English"), ("ko", "한국어"), ("ja", "日本語"), ("zh-Hans", "简体中文"), ("zh-Hant", "繁體中文"),
         ("es", "Español (América Latina)"), ("fr", "Français"), ("de", "Deutsch"), ("pt-BR", "Português (Brasil)"),
         ("it", "Italiano")]
SCREENS = [(1, "오늘"), (2, "캘린더"), (3, "할 일"), (4, "새 항목"), (5, "설정")]
ROW, COL, TOP = 1274, 482, 260

def board(title, url, lang):
    return f'''<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<style>
body{{margin:0;background:#0A0A0B}}
</style>
</helmet>
<div style="width: 402px; height: 874px; position: relative; overflow: hidden; border-radius: 56px; background: #18181A">
<img src="{url}" alt="실제 앱 캡처: {title}" style="display: block; width: 402px; height: 874px">
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":402,"height":874}}}}'>
class Component extends DCLogic {{
  renderVals() {{
    return {{}};
  }}
}}
</script>
</body>
</html>
'''

if __name__ == '__main__':
    blobs, live, out = json.load(open(sys.argv[1])), json.load(open(sys.argv[2])), sys.argv[3]
    os.makedirs(out, exist_ok=True)
    canvas = dict(live)
    canvas['pages'] = [{"id": "l10n", "name": "다국어 점검"}] + [p for p in live['pages'] if p['id'] != 'l10n']
    canvas['launch'] = {"view": "canvas", "page": "l10n"}
    boards = {k: v for k, v in live['boards'].items() if v.get('page') != 'l10n'}
    notes = {k: v for k, v in live['notes'].items() if v.get('page') != 'l10n'}
    order = [k for k in live['order'] if k in boards]
    notes['l10n-intro'] = {"x": COL * len(SCREENS) + 40, "y": TOP, "w": 560, "size": "m", "fill": "gray", "page": "l10n",
                           "text": "10개 언어 · 다크 · iPhone 17 Pro (6.3\") · 샘플 데이터, 2026-12-08 15:20. "
                                   "날짜·시간·주 시작은 각 언어의 기본 지역 형식(en_US, ko_KR, ja_JP, zh_CN, zh_TW, es_MX, fr_FR, de_DE, pt_BR, it_IT)을 따릅니다. "
                                   "한국어·영어 외 8개 언어는 원어민 검토 전입니다(docs/l10n/review.md). "
                                   "375pt(iPhone SE)에서도 10개 언어 모두 잘림 없음을 확인했습니다. 확인 중 바꾼 것: "
                                   "포르투갈어 '일정'을 compromisso → evento(달력 문장의 점이 사라지던 문제), "
                                   "독일어 '기본 알림'을 Erinnerung으로(375pt에서 단어 중간 줄바꿈), "
                                   "중·일 캘린더 이름 구분자를 '、'로."}
    for r, (lang, name) in enumerate(LANGS):
        notes[f'l10n-row-{lang}'] = {"x": 0, "y": r * ROW, "text": f"{name} ({lang})", "kind": "title1",
                                     "maxW": COL * len(SCREENS) - 80, "page": "l10n"}
        for c, (n, screen) in enumerate(SCREENS):
            key = f"{lang}-{n}"
            if key not in blobs:
                continue
            stem = f"L10N-{lang}-{n}.dc.html"
            title = f"{name} · {screen}"
            open(os.path.join(out, stem), 'w').write(board(title, blobs[key], lang))
            boards[stem] = {"x": c * COL, "y": r * ROW + TOP, "w": 402, "h": 874, "title": title, "radius": 56, "page": "l10n"}
            order.append(stem)
    canvas['boards'], canvas['notes'], canvas['order'] = boards, notes, order
    json.dump(canvas, open(os.path.join(out, 'canvas.json'), 'w'), ensure_ascii=False, indent=1)
    print(len([b for b in boards.values() if b.get('page') == 'l10n']), 'boards on page l10n')
