"""Wrap static phone snapshots into Design-canvas .dc.html artboards.
usage: python3 -I build_artboards.py <snaps_dir> <out_project_dir> <css_blob_url> '<json: [[snapName, stem, title], ...]>'
Each artboard is 402x874, links the uploaded stylesheet (css_blob_url, from upload_asset), inlines sprite.svg."""
import json, os, re, sys
snaps, out, css, items = sys.argv[1], sys.argv[2], sys.argv[3], json.loads(sys.argv[4])
here = os.path.dirname(os.path.abspath(__file__))
sprite = re.sub(r' vid="\d+"', '', open(os.path.join(here, 'sprite.svg')).read())
os.makedirs(out, exist_ok=True)
for snap, stem, title in items:
    ph = open(os.path.join(snaps, snap + '.html')).read().replace('{{', '{ {').replace('}}', '} }')
    html = f'''<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
<link rel="stylesheet" href="{css}">
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Wix+Madefor+Display:wght@400..800&amp;family=Wix+Madefor+Text:wght@400..800&amp;display=swap" rel="stylesheet">
<style>
body{{margin:0;background:#0A0A0B}}
</style>
</helmet>
<div style="width: 402px; height: 874px; position: relative; overflow: hidden; border-radius: 56px; background: #18181A">
{sprite}
{ph}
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
    open(os.path.join(out, stem + '.dc.html'), 'w').write(html)
    print('wrote', stem)
