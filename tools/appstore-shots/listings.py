#!/usr/bin/env python3
"""Reads docs/appstore/listings/<locale>.md (the store copy) — used by check_listings.py and frames.py.

A listing file has `## Name`, `## Subtitle`, `## Promotional text`, `## Description`, `## Keywords`,
`## What's New`, each followed by one fenced block, and `## Screenshot captions`, a table
`| # | Screen | Headline | Line 2 |`. A headline may hold a manual line break written as ` / `.
"""
import os, re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LISTINGS = os.path.join(ROOT, "docs/appstore/listings")

FIELDS = {"Name": "name", "Subtitle": "subtitle", "Promotional text": "promo", "Description": "description",
          "Keywords": "keywords", "What's New": "whatsnew"}


def locales():
    return sorted(f[:-3] for f in os.listdir(LISTINGS) if f.endswith(".md") and not f.startswith("_"))


def load(locale):
    text = open(os.path.join(LISTINGS, f"{locale}.md"), encoding="utf-8").read()
    out = {"locale": locale, "captions": []}
    for title, key in FIELDS.items():
        m = re.search(r"^## " + re.escape(title) + r"\s*\n```[^\n]*\n(.*?)\n```", text, re.S | re.M)
        out[key] = m.group(1) if m else None
    m = re.search(r"^## Screenshot captions\s*\n(.*?)(?:\n## |\Z)", text, re.S | re.M)
    if m:
        for line in m.group(1).splitlines():
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) >= 4 and cells[0].isdigit():
                out["captions"].append({"n": int(cells[0]), "screen": cells[1], "head": cells[2], "sub": cells[3]})
    return out
