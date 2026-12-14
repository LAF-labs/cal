#!/bin/zsh
# The whole App Store product page in one command, ready for tools/appstore-shots/upload.sh. Uploads nothing.
#
#   tools/appstore-shots/release.sh                    # capture every store locale, frame, export metadata
#   tools/appstore-shots/release.sh --sizes "6.9 6.5"  # other App Store sizes (default "6.9 6.3")
#   tools/appstore-shots/release.sh --no-capture       # reuse the raw captures already on disk
#
# 1. check_listings.py  2. capture.sh --locales all (one headless sim per size, deleted after; the app in each
# locale's own language and region)  3. frames.py --locales all  4. export_metadata.py --stage-shots
# Output: docs/appstore/metadata/, docs/appstore/deliver/, docs/appstore/screenshots/upload/<asc-locale>/.
set -euo pipefail
ROOT=${0:A:h:h:h}
T=$ROOT/tools/appstore-shots
SIZES="6.9 6.3"; CAPTURE=1
while (( $# )); do
  case $1 in
    --sizes) SIZES=$2; shift 2 ;;
    --no-capture) CAPTURE=0; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
python3 -I "$T/check_listings.py"
(( CAPTURE )) && "$T/capture.sh" --locales all --sizes "$SIZES"
python3 -I "$T/frames.py" --locales all --sizes "$SIZES" --strict
python3 -I "$T/export_metadata.py" --stage-shots "$SIZES"
