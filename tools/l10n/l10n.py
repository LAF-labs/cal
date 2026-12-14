#!/usr/bin/env python3
"""Cal's String Catalog tool (no dependencies).

    python3 -I tools/l10n/l10n.py check            every catalog has every language for every key,
                                                     with the same placeholders as English
    python3 -I tools/l10n/l10n.py export OUT.json  every entry (table, key, English, Korean, comment,
                                                     plural flag) for translators
    python3 -I tools/l10n/l10n.py merge IN.json    writes a translator's file into the catalogs:
                                                     {"lang": "ja", "strings": {"<catalog>|<key>": value}}
                                                     value = "text" or {"one": …, "other": …, "many": …}
    python3 -I tools/l10n/l10n.py stats            keys per catalog and language

Catalogs are the source of truth; this tool only reads and writes them (Xcode's own layout).
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
LANGS = ["en", "ko", "ja", "zh-Hans", "zh-Hant", "es", "fr", "de", "pt-BR", "it"]
CATALOGS = sorted(
    p for p in ROOT.glob("**/*.xcstrings")
    if not any(part in {"build", ".build", "DerivedData", "prototype"} for part in p.relative_to(ROOT).parts)
)
# Printf specifiers (with optional positions) and {named} slots must match English in every language.
SPEC = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f)")
SLOT = re.compile(r"\{[A-Za-z]+\}")
# Headline day phrases may use any of these slots, or none ("모레", "après-demain").
DAY_SLOTS = {"{weekday}", "{date}", "{d}", "{m}"}


def rel(p):
    return str(p.relative_to(ROOT))


def load(path):
    return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))


def save(path, data):
    text = json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : "))
    pathlib.Path(path).write_text(text + "\n", encoding="utf-8")


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def localization(value):
    """A string, or a dict of plural forms → the catalog's localization object."""
    if isinstance(value, dict):
        return {"variations": {"plural": {form: unit(v) for form, v in value.items()}}}
    return unit(value)


def values_of(loc):
    """All the strings in one localization (one, or one per plural form)."""
    if "stringUnit" in loc:
        return [loc["stringUnit"]["value"]]
    out = []
    for kind in loc.get("variations", {}).values():
        for v in kind.values():
            out += values_of(v)
    return out


def english(key, entry):
    loc = entry.get("localizations", {}).get("en")
    if loc:
        vals = values_of(loc)
        return vals[-1] if vals else key
    return key


def placeholders(text):
    specs = sorted(re.sub(r"\d+\$", "", s) for s in SPEC.findall(text))
    return specs, sorted(set(SLOT.findall(text)))


def check():
    problems = []
    for path in CATALOGS:
        data = load(path)
        for key, entry in data["strings"].items():
            if entry.get("shouldTranslate") is False:
                continue
            locs = entry.get("localizations", {})
            en_vals = values_of(locs["en"]) if "en" in locs else [key]
            en_specs, en_slots = placeholders(en_vals[-1])
            for lang in LANGS:
                if lang == "en" and "en" not in locs:
                    continue
                if lang not in locs:
                    problems.append(f"{rel(path)}: {key!r} has no {lang}")
                    continue
                for v in values_of(locs[lang]):
                    if not v.strip() and key.strip() and "EMPTY" not in entry.get("comment", ""):
                        problems.append(f"{rel(path)}: {key!r} [{lang}] is empty")
                    specs, slots = placeholders(v)
                    # A plural form may drop the number ("one" → "an event"), never add one.
                    if specs != en_specs and not (set(specs) <= set(en_specs) and "variations" in locs[lang]):
                        problems.append(f"{rel(path)}: {key!r} [{lang}] placeholders {specs} ≠ English {en_specs}")
                    if "Headline day phrase" in entry.get("comment", ""):
                        if not set(slots) <= DAY_SLOTS:
                            problems.append(f"{rel(path)}: {key!r} [{lang}] slots {slots} not in {sorted(DAY_SLOTS)}")
                    elif slots != en_slots:
                        problems.append(f"{rel(path)}: {key!r} [{lang}] slots {slots} ≠ English {en_slots}")
    for p in problems:
        print(p)
    print(f"{len(problems)} problem(s) in {len(CATALOGS)} catalogs")
    return 1 if problems else 0


def export(out):
    rows = []
    for path in CATALOGS:
        data = load(path)
        for key, entry in sorted(data["strings"].items()):
            if entry.get("shouldTranslate") is False:
                continue
            locs = entry.get("localizations", {})
            ko = locs.get("ko")
            rows.append({
                "id": f"{rel(path)}|{key}",
                "key": key,
                "en": values_of(locs["en"]) if "en" in locs else [key],
                "en_plural": "variations" in locs.get("en", {}),
                "ko": values_of(ko) if ko else None,
                "comment": entry.get("comment", ""),
            })
    pathlib.Path(out).write_text(json.dumps(rows, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(rows)} entries → {out}")


def merge(src):
    payload = load(src)
    lang = payload["lang"]
    assert lang in LANGS, lang
    by_catalog = {}
    for ident, value in payload["strings"].items():
        catalog, key = ident.split("|", 1)
        by_catalog.setdefault(catalog, {})[key] = value
    for catalog, entries in by_catalog.items():
        path = ROOT / catalog
        data = load(path)
        for key, value in entries.items():
            if key not in data["strings"]:
                print(f"skip (no such key): {catalog}|{key}")
                continue
            data["strings"][key].setdefault("localizations", {})[lang] = localization(value)
        save(path, data)
    print(f"merged {sum(len(e) for e in by_catalog.values())} {lang} strings")


def stats():
    for path in CATALOGS:
        data = load(path)
        counts = {l: 0 for l in LANGS}
        for entry in data["strings"].values():
            for l in entry.get("localizations", {}):
                if l in counts:
                    counts[l] += 1
        print(f"{rel(path):70} {len(data['strings']):4}  " + " ".join(f"{l}:{n}" for l, n in counts.items()))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
    if cmd == "check":
        sys.exit(check())
    elif cmd == "export":
        export(sys.argv[2])
    elif cmd == "merge":
        for f in sys.argv[2:]:
            merge(f)
    elif cmd == "stats":
        stats()
    else:
        print(__doc__)
        sys.exit(2)
