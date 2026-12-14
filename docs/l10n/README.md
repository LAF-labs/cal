# Localization

Cal ships in 10 languages: en, ko, ja, zh-Hans, zh-Hant, es (Latin American neutral), fr, de, pt-BR and it.
No code branches on a language. Every word lives in a String Catalog (`*.xcstrings`), and sentence order
lives in per-language templates inside those catalogs.

- Terms every screen shares: [glossary.md](glossary.md).
- The weather copy bank (`docs/weather-copy.md`) stays English/Korean for v1. The weather *sentence* is a
  template (`headline.weather.*` in `CalEngine/Resources/Today.xcstrings`) and already exists in all 10 languages.

## Where strings live

| Catalog | Read through |
|---|---|
| `CalCore/Resources/Formatter.xcstrings` | `CalFormatter.strings`: durations, relative days, counts, greetings, alert labels, date ranges |
| `CalCore/Resources/Categories.xcstrings`, `Samples.xcstrings` | category names, sample data |
| `CalData/Resources/Data.xcstrings` | errors, sync labels, morning-summary notification |
| `CalEngine/Resources/Today.xcstrings` | `TodayCopy`: headline templates, toasts |
| `CalEngine/Resources/Calendar.xcstrings` | `CalendarCopy`: day sentences |
| `CalEngine/Resources/Settings.xcstrings` | `Copy` (`clock.copy`): Settings and onboarding |
| `CalEngine/Resources/Localizable.xcstrings` | editor (`L`) |
| `CalEngine/Resources/Tasks.xcstrings` | `TasksCopy` (follows the app's language) |
| `Feature*/Resources/Localizable.xcstrings` | SwiftUI `Text("…")` literals in the feature modules |
| `App/Localizable.xcstrings`, `App/InfoPlist.xcstrings` | tab titles, notices, permission prompts, app name |

`Localizer` (`CalCore/Localization.swift`) looks a key up in the locale's `.lproj`. A missing key falls back
to English, then to the key itself. Plurals use the catalog's plural variations for that locale
(`%lld` arguments).

## Template syntax

Templates are ordinary catalog values with a few marks:

- `{name}`: a named slot, filled by `Localizer.template(key, ["name": value])`. Each language puts slots
  wherever its grammar needs them. Every language must use the same slots as English
  (`tools/l10n/l10n.py check`). The one exception is the headline day phrases (`headline.day.*`), which may
  use any of `{weekday}{date}{d}{m}` or none ("모레", "après-demain").
- `*text*`: strong text in a headline sentence. Unmarked text is muted. Parsed by `SentenceTemplate`.
- In a headline, a `{slot}` is a bead (a coloured count chip). Text glued to the slot with no space
  becomes the bead's suffix: Korean `{events},` keeps the comma on the bead.
- Korean particles after a variable are written as markers, `을(를) 이(가) 은(는) 과(와) (으)로`.
  `Hangul.resolveParticles` picks the right form from the preceding syllable at run time
  ("‘회의’을(를) 내일(으)로 옮겼어요" → "‘회의’를 내일로 옮겼어요"). Other languages never use them.
- A value may be empty only when its catalog comment says "Leave EMPTY" (the Korean `and`).

Month titles come from the locale's `yMMMM` pattern (`CalFormatter.monthTitleParts`), and times, week
start and 12/24 h come from the locale. Don't hard-code these.

## Fonts

Pretendard covers Latin and Hangul in every language. CJK glyphs follow the app's language
(`CalFont.scriptLanguage`):
- Japanese uses Pretendard JP, then Hiragino Sans.
- Simplified Chinese uses PingFang SC.
- Traditional Chinese uses PingFang TC (PingFang HK in Hong Kong and Macau).

See `CalDesign/Resources/Fonts/FONTS.md`.

## Tools

```bash
python3 -I tools/l10n/l10n.py check            # every key in every language, placeholders and slots match
python3 -I tools/l10n/l10n.py stats            # counts per catalog and language
python3 -I tools/l10n/l10n.py export out.json  # every translatable string with its comment
python3 -I tools/l10n/l10n.py merge in.json    # {"lang": "ja", "strings": {"<catalog path>|<key>": value}}
```

A merge value is a string, or a plural dict (`{"one": …, "other": …}`). The tool writes catalogs in
Xcode's own layout, so Xcode doesn't reformat them on the next build.

## Tests

- `CalEngineTests/CopySnapshotTests`, `CalDataTests/CopySnapshotTests`: every generated string for
  en_US, en_GB and ko_KR is pinned byte for byte (`Snapshots/*.txt`). Re-record with `RECORD_COPY=1`
  only for an intended copy change.
- `CalEngineTests/LocalizationTests`: every catalog is complete in all 10 languages. Every language's
  templates render to plain text, with no leftover `{` `}` `*` or Korean markers, and every count appears.
- `CalDesignTests/CJKFontTests`: CJK fonts per language and line heights.

## Adding a string

1. Add the English text in code (`l("…")`, `copy("…")`, `Text("…")`) and build. Xcode adds the key.
2. Fill in Korean and a comment that says where the string appears and what each placeholder is.
3. Fill in the other 8 languages, keeping glossary terms, or leave them for a translator:
   `export`, translate, then `merge`.
4. Run `check`. It fails CI while any language is missing.
