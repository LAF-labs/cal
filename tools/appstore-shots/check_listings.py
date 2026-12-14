#!/usr/bin/env python3
"""Checks every docs/appstore/listings/<locale>.md against App Store Connect limits.

    python3 -I tools/appstore-shots/check_listings.py [locale …]

Name / subtitle ≤ 30 characters, promotional text ≤ 170, description ≤ 4000, what's new ≤ 4000, keywords ≤ 100
UTF-8 bytes, no spaces after commas, no duplicate keywords, no keyword that repeats a word of the name or subtitle
(App Store already indexes those), six screenshot captions. Exits 1 on any failure.
"""
import re, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import listings

LIMITS = {"name": 30, "subtitle": 30, "promo": 170, "description": 4000, "whatsnew": 4000}


def words(s):
    # Latin words, and for CJK/Hangul every run of letters (matches how a repeat would waste bytes).
    return {w.lower() for w in re.findall(r"[\w'-]+", s or "") if len(w) > 1}


def check(loc):
    d = listings.load(loc)
    problems, info = [], []
    for k, lim in LIMITS.items():
        v = d.get(k)
        if v is None:
            problems.append(f"missing {k}")
            continue
        n = len(v)
        (problems if n > lim else info).append(f"{k} {n}/{lim}")
    kw = d.get("keywords") or ""
    b = len(kw.encode("utf-8"))
    (problems if b > 100 else info).append(f"keywords {b}/100 bytes")
    if ", " in kw:
        problems.append("keywords: space after comma wastes bytes")
    items = [k.strip() for k in kw.split(",") if k.strip()]
    dup = {k for k in items if items.count(k) > 1}
    if dup:
        problems.append(f"keywords repeated: {sorted(dup)}")
    title_words = words(d.get("name")) | words(d.get("subtitle"))
    for k in items:
        if k.lower() in title_words:
            problems.append(f"keyword '{k}' is already in name/subtitle")
        elif not k.isascii() and k in ((d.get("name") or "") + (d.get("subtitle") or "")):
            problems.append(f"keyword '{k}' appears inside the name/subtitle")
    if len(d["captions"]) != 6:
        problems.append(f"{len(d['captions'])} screenshot captions (want 6)")
    for c in d["captions"]:
        if len(c["head"].replace(" / ", " ")) > 32:
            info.append(f"caption {c['n']} headline is long ({len(c['head'])})")
    return problems, info


def main():
    locs = sys.argv[1:] or listings.locales()
    bad = 0
    for loc in locs:
        problems, info = check(loc)
        status = "FAIL" if problems else "ok  "
        print(f"{status} {loc:8} " + " · ".join(info))
        for p in problems:
            print(f"       ✗ {p}")
        bad += bool(problems)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
