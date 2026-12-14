Pretendard (variable, weight axis 45–930, default 400), SIL Open Font License 1.1 (OFL.txt = the release's LICENSE.txt).
Used for every language: Latin, Hangul (all 11,172 syllables), digits (tabular via `tnum`) and symbols.
Source: the official release github.com/orioncactus/pretendard/releases/tag/v1.3.9, Pretendard-1.3.9.zip
(SHA-256 04be351a74d6bf7d60c480a3087e51d185485d35a52023142af1df19eb8c428a), file public/variable/PretendardVariable.ttf,
downloaded 2026-12-14, unmodified. SHA-256 3090ccde0442bb347aa7685d9ba8b17436a60682df6e8f92a9a670de14056e22, 6,739,336 bytes.
The variable font covers every weight the app uses (400, 500, 600, 700), so no static files are bundled.

`CalFonts.register()` registers every .ttf/.otf in this bundle (at launch, or on first `CalFont` use).
`CalFont` makes each weight from the `wght` axis and cascades to the system font at the same weight for
the few glyphs Pretendard lacks. Without the file it falls back to the system font entirely.
The app's Licenses page (FeatureSettings › AboutPages) must keep crediting the font and showing OFL.txt.

Pretendard JP (variable, same axis), SIL Open Font License 1.1 (OFL-PretendardJP.txt = that release's LICENSE.txt;
same text as OFL.txt except the Reserved Font Name "Pretendard JP"). Used only when the app runs in Japanese:
Pretendard's Latin and Hangul outlines unchanged (checked glyph by glyph) plus kana and 7,138 kanji, same vertical
metrics (1.193 em line). Source: the official release github.com/orioncactus/pretendard/releases/tag/v1.3.9,
PretendardJP-1.3.9.zip (106,031,565 bytes, SHA-256 8dab678c371a1530106ca643b76b2b80d47653d5ba670b01265b48e4c6615d63), file public/variable/PretendardJPVariable.ttf,
downloaded 2026-12-14, unmodified. SHA-256 bc1d77db0f3cb9c20986b8939aa8a28d5216552d777d082955da22f420535cbb,
13,087,888 bytes. Deleting the file is safe: Japanese then uses Pretendard with Hiragino Sans for kana and kanji.

CJK (owner, 2026-12-14). `CalFont.scriptLanguage` (the app's language) picks the font for kana and Han,
so a shared character gets that language's glyph form: Japanese → Pretendard JP, then Hiragino Sans;
Simplified Chinese → PingFang SC; Traditional → PingFang TC (PingFang HK in Hong Kong and Macau).
Pretendard JP is registered only in Japanese. The base font sets the line height, so mixed Latin + CJK
lines keep the designed height and one baseline (CalDesignTests › CJKFontTests).
