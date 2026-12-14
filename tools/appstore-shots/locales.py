#!/usr/bin/env python3
"""Store locale -> how the app is launched for its screenshots. One table for capture.sh and frames.py.

    python3 -I tools/appstore-shots/locales.py list                 # store locales that have a launch row
    python3 -I tools/appstore-shots/locales.py env <store-locale>   # shell lines: APPLE_LANG, APPLE_LOCALE, LABELS

Each store locale is captured in the app's own language and region (AppleLanguages + AppleLocale), so a German
listing shows the German UI with a Monday-first week and 24 h times, a U.S. one English with Sunday-first and AM/PM.
The app ships en, ko, ja, zh-Hans, zh-Hant, es (neutral), fr, de, pt-BR, it (docs/l10n/); es-MX/es-ES and
en-US/en-GB differ only by region (week start, date and time formats).

LABELS: the few visible button labels the UI test taps (AppStoreShots.swift), looked up in the app's String
Catalogs for that language. A string with no translation yet is shown by the app under its English key, so the
English key is the right fallback.
"""
import glob, json, os, shlex, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# store locale: (AppleLanguages, AppleLocale)
LAUNCH = {
    "en-US": ("en", "en_US"),
    "en-GB": ("en-GB", "en_GB"),
    "ko": ("ko", "ko_KR"),
    "ja": ("ja", "ja_JP"),
    "zh-Hans": ("zh-Hans", "zh_CN"),
    "zh-Hant": ("zh-Hant", "zh_TW"),
    "es-MX": ("es-MX", "es_MX"),
    "es-ES": ("es-ES", "es_ES"),
    "fr": ("fr", "fr_FR"),
    "de": ("de", "de_DE"),
    "pt-BR": ("pt-BR", "pt_BR"),
    "it": ("it", "it_IT"),
}

# Labels the UI test looks for, by String Catalog key (= the English text).
LABEL_KEYS = ["Time", "Category and icon", "Category", "Icon"]


def catalog_chain(apple_lang):
    """Catalog languages to try, most specific first: es-MX -> es-MX, es · en-GB -> en-GB, en · pt-BR -> pt-BR, pt."""
    chain = [apple_lang]
    if "-" in apple_lang and not apple_lang.startswith("zh-"):
        chain.append(apple_lang.split("-")[0])
    return chain


def labels(store_locale):
    chain = catalog_chain(LAUNCH[store_locale][0])
    files = sorted(glob.glob(os.path.join(ROOT, "Packages/CalKit/Sources/*/Resources/*.xcstrings"))
                   + glob.glob(os.path.join(ROOT, "App/*.xcstrings")))
    # CalEngine's Localizable holds the editor's labels; search it first.
    files.sort(key=lambda f: 0 if f.endswith("CalEngine/Resources/Localizable.xcstrings") else 1)
    out = {}
    for key in LABEL_KEYS:
        out[key] = key
        for f in files:
            entry = json.load(open(f, encoding="utf-8"))["strings"].get(key)
            if not entry:
                continue
            locs = entry.get("localizations", {})
            for lang in chain:
                value = locs.get(lang, {}).get("stringUnit", {}).get("value")
                if value:
                    out[key] = value
                    break
            break
    return out


def capture_dir(shots, store_locale, size):
    """Raw captures for a store locale: its own if captured, else the same language's other region, else en-US.
    Returns (path, used_locale)."""
    base = store_locale.split("-")[0]
    order = [store_locale] + [l for l in LAUNCH if l != store_locale and l.split("-")[0] == base] + ["en-US"]
    for loc in order:
        d = os.path.join(shots, loc, f"{size}in")
        if os.path.isdir(d) and glob.glob(os.path.join(d, "*.png")):
            return d, loc
    return os.path.join(shots, store_locale, f"{size}in"), store_locale


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "list":
        print(" ".join(LAUNCH))
    elif cmd == "env":
        loc = sys.argv[2]
        if loc not in LAUNCH:
            sys.exit(f"no launch row for store locale {loc!r} (tools/appstore-shots/locales.py)")
        lang, region = LAUNCH[loc]
        print(f"APPLE_LANG={shlex.quote(lang)}")
        print(f"APPLE_LOCALE={shlex.quote(region)}")
        print(f"LABELS={shlex.quote(json.dumps(labels(loc), ensure_ascii=False))}")
    else:
        sys.exit(__doc__)
