#!/bin/zsh
# Upload the App Store product page with fastlane deliver. Run by the OWNER, signed in to App Store Connect
# (Apple ID with Admin/App Manager, or an API key in $FASTLANE_API_KEY_PATH). Nothing here runs automatically.
#
#   tools/appstore-shots/release.sh          # first: build metadata + screenshots (no upload)
#   tools/appstore-shots/upload.sh           # then: dry run (fastlane shows an HTML preview, uploads nothing)
#   tools/appstore-shots/upload.sh --go      # upload metadata, screenshots (no binary, no review)
#   Age rating is set on the web: fastlane 2.243 can't send Apple's newer required answers (socialMedia, …).
#   docs/appstore/deliver/app_rating_config.json still lists the answers to give there.
#   tools/appstore-shots/upload.sh --privacy # App Privacy answers (needs an Apple ID login; API keys can't)
#   tools/appstore-shots/upload.sh --previews  # App Previews only (docs/appstore/previews/<asc-locale>/*.mp4,
#                                              # preview_edit.py), poster frame = Today; replaces existing previews
#
# Fill in docs/appstore/metadata/copyright.txt (STORE["copyright"] in export_metadata.py) before --go.
set -euo pipefail
ROOT=${0:A:h:h:h}
cd "$ROOT"
command -v fastlane >/dev/null || { echo "fastlane not installed (brew install fastlane)"; exit 1; }
grep -q LEGAL_NAME docs/appstore/metadata/copyright.txt && { echo "copyright.txt still says LEGAL_NAME"; exit 1; }

ARGS=(--app_identifier com.laflabs.cal --platform ios
      --metadata_path docs/appstore/metadata
      --screenshots_path docs/appstore/screenshots/upload
      --skip_binary_upload true --submit_for_review false --automatic_release false
      --overwrite_screenshots true --run_precheck_before_submit false)

case ${1:-} in
  --go)      fastlane deliver "${ARGS[@]}" --force true "${@:2}" ;;   # extra flags pass through, e.g. --skip_metadata true
  --previews) fastlane deliver "${ARGS[@]}" --force true --skip_metadata true --skip_screenshots true \
               --app_previews_path docs/appstore/previews --preview_frame_time_code 00:00:03:60 \
               --overwrite_preview_videos true "${@:2}" ;;
  --privacy) fastlane run upload_app_privacy_details_to_app_store app_identifier:com.laflabs.cal \
               json_path:docs/appstore/deliver/app_privacy_details.json ;;
  *)         fastlane deliver "${ARGS[@]}" --force false ;;   # asks before upload, shows the HTML preview
esac
