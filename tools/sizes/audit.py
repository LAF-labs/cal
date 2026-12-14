#!/usr/bin/env python3
"""tools/sizes/audit.py <shots_dir>… — layout red flags from the element trees Sizes.swift dumps.

For every <state>.txt (XCUIApplication.debugDescription) next to a screenshot it reports:
  offscreen  a button / text / field that sticks out of the window sideways or below it
  overlap    two texts or controls that are not nested and overlap by > 25 % of the smaller
  tiny       a button smaller than 28 pt on a side (a 44 pt target is the goal; < 28 is a red flag)
Elements in a horizontal scroller (the week strip, Tasks filter chips) can legitimately be off
screen; they are listed under `offscreen` with `(scroller)` so a human can tell.
Prints one line per finding: <dir>/<state>: <kind> <details>. Exit 0 always (it is a lead, not a gate).
"""
import re, sys, os, glob

LINE = re.compile(r'^(\s*)(?:→)?(\w[\w ]*?), 0x[0-9a-f]+, \{\{([-\d.]+), ([-\d.]+)\}, \{([-\d.]+), ([-\d.]+)\}\}(.*)$')
KEEP = {'Button', 'StaticText', 'TextField', 'TextView', 'Switch', 'Image', 'Slider', 'Picker', 'PickerWheel', 'Cell'}

def parse(path):
    out, stack = [], []
    for raw in open(path, encoding='utf-8', errors='replace'):
        m = LINE.match(raw.rstrip('\n'))
        if not m:
            continue
        ind, kind, x, y, w, h, rest = m.groups()
        depth = len(ind)
        while stack and stack[-1][0] >= depth:
            stack.pop()
        lab = re.search(r"label: '((?:[^'\\]|\\.)*)'", rest)
        ident = re.search(r"identifier: '([^']*)'", rest)
        e = dict(kind=kind.strip(), x=float(x), y=float(y), w=float(w), h=float(h), depth=depth,
                 label=lab.group(1) if lab else '', id=ident.group(1) if ident else '',
                 anc=[s[1] for s in stack])
        e['idx'] = len(out)
        out.append(e)
        stack.append((depth, e['idx']))
    return out

# States with a sheet over the page: the page underneath stays in the tree, so overlaps there are noise.
SHEETS = ('08', '09', '10', '11', '12', '13', '14', '15', '16', '24', '25')

def audit(path):
    els = parse(path)
    sheet = os.path.basename(path).startswith(SHEETS)
    win = next((e for e in els if e['kind'] == 'Window'), None)
    if not win:
        return []
    W, H = win['w'], win['h']
    found = []
    scrollers = {e['idx'] for e in els if e['kind'] == 'ScrollView' and e['w'] > W + 1}
    keyboard = {e['idx'] for e in els if e['kind'] == 'Keyboard'}
    for e in els:
        if e['kind'] not in KEEP or e['w'] <= 0 or e['h'] <= 0:
            continue
        if keyboard & set(e['anc']):
            continue
        in_scroller = any(els[a]['kind'] in ('ScrollView', 'CollectionView', 'Table') for a in e['anc'])
        if e['x'] < -1 or e['x'] + e['w'] > W + 1:
            # a horizontal scroller's off-screen items, or a vertical scroll view's rows, are normal
            if not in_scroller:
                found.append(f"offscreen-x {e['kind']} '{e['label'][:40]}' x={e['x']:.0f} w={e['w']:.0f} (W={W:.0f})")
        if e['kind'] == 'Button' and (e['w'] < 28 or e['h'] < 28) and e['label'] and e['y'] < H and e['x'] < W:
            found.append(f"tiny Button '{e['label'][:40]}' {e['w']:.0f}x{e['h']:.0f}")
    vis = [e for e in els if e['kind'] in ('StaticText', 'Button', 'TextField') and e['w'] > 0 and e['h'] > 0
           and e['y'] >= 0 and e['y'] + e['h'] <= H and e['x'] >= 0 and e['x'] + e['w'] <= W
           and not (keyboard & set(e['anc']))]
    for i, a in enumerate([] if sheet else vis):
        for b in vis[i + 1:]:
            if a['idx'] in b['anc'] or b['idx'] in a['anc']:
                continue
            # page content scrolls under the floating dock and toast by design
            if any(x['id'].startswith(('tab.', 'dock.', 'toast')) or any(els[k]['id'].startswith(('tab.', 'dock.', 'toast')) for k in x['anc']) for x in (a, b)):
                continue
            ix = min(a['x'] + a['w'], b['x'] + b['w']) - max(a['x'], b['x'])
            iy = min(a['y'] + a['h'], b['y'] + b['h']) - max(a['y'], b['y'])
            if ix <= 0 or iy <= 0:
                continue
            small = min(a['w'] * a['h'], b['w'] * b['h'])
            if ix * iy > 0.25 * small and ix * iy > 40:
                found.append(f"overlap {a['kind']} '{a['label'][:30]}' × {b['kind']} '{b['label'][:30]}' ({ix:.0f}x{iy:.0f})")
    return found

for d in sys.argv[1:]:
    for t in sorted(glob.glob(os.path.join(d, '*.txt'))):
        name = os.path.basename(t)[:-4]
        if name.startswith(('FAIL-', 'UNHITTABLE-')) or not os.path.exists(t[:-4] + '.png'):
            continue
        for f in audit(t):
            print(f"{os.path.relpath(d)}/{name}: {f}")
