#!/bin/zsh
# One command for the App Store screenshot set: (optionally) capture the app, then frame it with each locale's captions.
#
#   tools/appstore-shots/make.sh                                  # en-US + ko, 6.9", from the existing captures
#   tools/appstore-shots/make.sh --locales all --sizes "6.9 6.5"  # every listing in docs/appstore/listings/
#   tools/appstore-shots/make.sh --capture --sizes "6.9 6.5"      # recapture first (one headless sim per size)
#
# Captions: docs/appstore/listings/<locale>.md › Screenshot captions. Captures: the app in each locale's own
# language and region (tools/appstore-shots/locales.py); an uncaptured locale falls back to en-US and is reported.
# Output: docs/appstore/screenshots/framed/.
set -euo pipefail
ROOT=${0:A:h:h:h}
LOCALES="en-US ko"; SIZES="6.9"; CAPTURE=0
while (( $# )); do
  case $1 in
    --locales) LOCALES=$2; shift 2 ;;
    --sizes)   SIZES=$2; shift 2 ;;
    --capture) CAPTURE=1; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
python3 -I "$ROOT/tools/appstore-shots/check_listings.py" $([[ $LOCALES == all ]] || echo ${=LOCALES})
if (( CAPTURE )); then
  "$ROOT/tools/appstore-shots/capture.sh" --sizes "$SIZES" --locales "$LOCALES"
fi
python3 -I "$ROOT/tools/appstore-shots/frames.py" --locales "$LOCALES" --sizes "$SIZES"
