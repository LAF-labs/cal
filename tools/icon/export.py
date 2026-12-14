#!/usr/bin/env python3
"""Export-ready app icons for every candidate in tools/icon/icons.py, so the owner's pick drops straight in.

    python3 -I tools/icon/export.py            # after: python3 -I tools/icon/icons.py (renders the 1024s)

Per candidate, docs/appstore/icon-candidates/v2/export/<n>-<slug>/:
  AppIcon.appiconset/     Xcode single-size set: 1024 any + dark + tinted (same Contents.json as the app's)
  AppStore-1024.png       App Store Connect marketing icon (opaque, no alpha)
  sizes/Icon-<pt>@<s>x.png  every classic iPhone/iPad/Spotlight/Settings/Notification size, for docs, web,
                          press kit or an older Xcode that wants explicit sizes
To use one in the app: tools/icon/use.sh <n>  (copies its AppIcon.appiconset over App/Assets.xcassets/AppIcon).
Liquid Glass layers (Icon Composer .icon) are made from the chosen design afterwards.
"""
import json, os, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "docs/appstore/icon-candidates/v2")
OUT = os.path.join(SRC, "export")
APP_SET = os.path.join(ROOT, "App/Assets.xcassets/AppIcon.appiconset/Contents.json")

# (points, scales) — iPhone, iPad, Spotlight, Settings, Notifications.
SIZES = [(20, (1, 2, 3)), (29, (1, 2, 3)), (40, (1, 2, 3)), (60, (2, 3)), (76, (1, 2)), (83.5, (2,)), (1024, (1,))]


def px(pt, s):
    return int(round(pt * s))


def sips(src, dst, size):
    subprocess.run(["sips", "-z", str(size), str(size), src, "--out", dst], check=True, capture_output=True)


def has_alpha(path):
    out = subprocess.run(["sips", "-g", "hasAlpha", path], capture_output=True, text=True).stdout
    return "hasAlpha: yes" in out


def main():
    meta = json.load(open(os.path.join(SRC, "icons.json")))
    options = meta if isinstance(meta, list) else meta.get("options", meta)
    contents = json.load(open(APP_SET))
    shutil.rmtree(OUT, ignore_errors=True)
    done = []
    for i, o in enumerate(options, 1):
        slug = o["slug"] if isinstance(o, dict) else o
        n = o.get("n", i) if isinstance(o, dict) else i
        name = f"{n}-{slug}"
        base = os.path.join(SRC, name)
        srcs = {k: f"{base}-{k}.png" for k in ("any", "dark", "tinted")}
        for k, p in srcs.items():
            if not os.path.exists(p):
                sys.exit(f"missing {p} — run tools/icon/icons.py first")
        d = os.path.join(OUT, name)
        iset = os.path.join(d, "AppIcon.appiconset")
        os.makedirs(iset)
        for img in contents["images"]:
            kind = "any"
            for ap in img.get("appearances", []):
                kind = ap["value"]
            shutil.copyfile(srcs[kind], os.path.join(iset, img["filename"]))
        json.dump(contents, open(os.path.join(iset, "Contents.json"), "w"), indent=2)
        shutil.copyfile(srcs["any"], os.path.join(d, "AppStore-1024.png"))
        if has_alpha(os.path.join(d, "AppStore-1024.png")):
            sys.exit(f"{name}: App Store icon has an alpha channel")
        os.makedirs(os.path.join(d, "sizes"))
        for pt, scales in SIZES:
            for s in scales:
                label = f"{pt:g}"
                sips(srcs["any"], os.path.join(d, "sizes", f"Icon-{label}@{s}x.png"), px(pt, s))
        done.append(name)
    print(f"exported {len(done)} candidates → {os.path.relpath(OUT, ROOT)}: " + ", ".join(done))


if __name__ == "__main__":
    main()
