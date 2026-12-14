#!/bin/zsh
# Put the chosen icon candidate into the app: tools/icon/use.sh <n>   (n = 1–6, see "앱 아이콘 후보" on the canvas)
# Copies docs/appstore/icon-candidates/v2/export/<n>-*/AppIcon.appiconset over App/Assets.xcassets/AppIcon.appiconset.
# This changes the app target: the app owner runs it once the owner has picked.
set -euo pipefail
ROOT=${0:A:h:h:h}
n=${1:?usage: tools/icon/use.sh <n>}
src=( $ROOT/docs/appstore/icon-candidates/v2/export/${n}-*/AppIcon.appiconset(N) )
(( ${#src} == 1 )) || { echo "no export for candidate $n — run tools/icon/icons.py and tools/icon/export.py"; exit 1; }
dst=$ROOT/App/Assets.xcassets/AppIcon.appiconset
cp "$src[1]"/*.png "$src[1]"/Contents.json "$dst"/
echo "AppIcon ← ${src[1]:h:t}"
