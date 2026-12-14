"""Korean real-app artboards for the Design canvas (page "app").
usage: python3 -I build_ko.py <snaps_dir> <out_project_dir> <css_url> '<json: [[snapName, stem, title, refUrl], ...]>'
Writes <stem>.dc.html (the editable screen, 402x874, linking css_url, sprite inlined) and, when refUrl is given,
<stem>-ref.dc.html (the real app's capture as an <img>, 402x874).
Snaps named L-* (taken with class "light" on .phone) get light page/wrapper colours.
With --compare <dir> instead of an out_project_dir, writes plain side-by-side pages (snapshot | capture) for checking."""
import json, os, re, sys
here = os.path.dirname(os.path.abspath(__file__))
sprite = re.sub(r' vid="\d+"', '', open(os.path.join(here, 'sprite-ko.svg')).read())
FONTS = 'https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400..700&amp;display=swap'

def phone(snaps, snap):
    return open(os.path.join(snaps, snap + '.html')).read()

def artboard(title, body, head='', light=False):
    return f'''<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
{head}</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="{FONTS}" rel="stylesheet">
<style>
body{{margin:0;background:{'#E8E6E0' if light else '#0A0A0B'}}}
</style>
</helmet>
{body}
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
    snaps = sys.argv[1]
    if sys.argv[2] == '--compare':
        out, items = sys.argv[3], json.loads(sys.argv[4])
        os.makedirs(out, exist_ok=True)
        for snap, stem, title, ref in items:
            if not os.path.exists(os.path.join(snaps, snap + '.html')):
                continue
            html = f'''<!doctype html><html lang="ko"><head><meta charset="utf-8"><link rel="stylesheet" href="app-ko.css">
<style>body{{margin:0;background:#0A0A0B;display:flex;gap:24px;padding:16px}} .box{{width:402px;height:874px;position:relative;overflow:hidden;border-radius:56px;background:#18181A;flex:none}} img{{width:402px;height:874px;border-radius:56px;flex:none}}</style></head>
<body><div class="box">{sprite}{phone(snaps, snap)}</div><img src="{ref}"></body></html>'''
            open(os.path.join(out, stem + '.html'), 'w').write(html)
        sys.exit()
    out, css, items = sys.argv[2], sys.argv[3], json.loads(sys.argv[4])
    os.makedirs(out, exist_ok=True)
    for snap, stem, title, ref in items:
        light = snap.startswith('L-')  # light snaps (class "light" on .phone) get light page + wrapper colours
        wbg = '#F4F2ED' if light else '#18181A'
        ph = phone(snaps, snap).replace('{{', '{ {').replace('}}', '} }')
        body = (f'<div style="width: 402px; height: 874px; position: relative; overflow: hidden; border-radius: 56px; background: {wbg}">\n'
                + sprite + '\n' + ph + '\n</div>')
        open(os.path.join(out, stem + '.dc.html'), 'w').write(artboard(title, body, f'<link rel="stylesheet" href="{css}">\n', light))
        print('wrote', stem)
        if ref:
            rb = (f'<div style="width: 402px; height: 874px; position: relative; overflow: hidden; border-radius: 56px; background: {wbg}">\n'
                  f'<img src="{ref}" alt="실제 앱 캡처: {title}" style="display: block; width: 402px; height: 874px">\n</div>')
            open(os.path.join(out, stem + '-ref.dc.html'), 'w').write(artboard('참고: 실제 앱 캡처', rb, '', light))
            print('wrote', stem + '-ref')
