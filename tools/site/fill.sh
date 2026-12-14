#!/bin/zsh
# Fills the site placeholders in one go:
#
#   tools/site/fill.sh EMAIL "LEGAL NAME"
#
#   CONTACT_EMAIL  → EMAIL        site/privacy/index.html, site/support/index.html
#   LEGAL_NAME     → LEGAL NAME   site/index.html, site/privacy/index.html, site/support/index.html,
#                                 docs/appstore/store-listing.md (Copyright)
#
# The site URLs are fixed: https://laf-labs.github.io/cal/ (repo LAF-labs/cal), set in
# Packages/CalKit/Sources/CalEngine/Settings/SettingsModels.swift (SettingsLinks.siteRoot).
#
# Safe to run once; it refuses if a placeholder is already gone, and lists anything left over.
set -euo pipefail
ROOT=${0:A:h:h:h}
(( $# == 2 )) || { echo "usage: $0 EMAIL \"LEGAL NAME\"" >&2; exit 2; }
EMAIL=$1 NAME=$2

[[ $EMAIL == *@*.* && $EMAIL != *[[:space:]\|\&\\]* ]] || { echo "not an email: $EMAIL" >&2; exit 2; }
[[ -n $NAME && $NAME != *[\|\&\\]* ]] || { echo "legal name must not be empty or contain | & \\" >&2; exit 2; }

cd "$ROOT"
email_files=(site/privacy/index.html site/support/index.html)
name_files=(site/index.html site/privacy/index.html site/support/index.html docs/appstore/store-listing.md)

grep -q CONTACT_EMAIL $email_files || { echo "CONTACT_EMAIL already replaced" >&2; exit 1; }

sed -i '' "s|CONTACT_EMAIL|$EMAIL|g" $email_files
sed -i '' "s|LEGAL_NAME|$NAME|g" $name_files

# CHECKLIST.md names the placeholders in its instructions, so it isn't checked here.
left=$(grep -ln 'CONTACT_EMAIL\|LEGAL_NAME' site/**/*.html docs/appstore/store-listing.md 2>/dev/null || true)
if [[ -n $left ]]; then echo "still has placeholders:"; echo "$left"; exit 1; fi
echo "done: contact $EMAIL, © 2026 $NAME (site: https://laf-labs.github.io/cal/)"
echo "next: push site/ to LAF-labs/cal's Pages — see docs/appstore/CHECKLIST.md § E"
