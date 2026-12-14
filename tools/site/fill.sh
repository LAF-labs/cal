#!/bin/zsh
# Fills the site and app placeholders in one go:
#
#   tools/site/fill.sh EMAIL "LEGAL NAME" GITHUB_USER
#
#   CONTACT_EMAIL  → EMAIL        site/privacy/index.html, site/support/index.html
#   LEGAL_NAME     → LEGAL NAME   site/index.html, site/privacy/index.html, site/support/index.html,
#                                 docs/appstore/store-listing.md (Copyright)
#   <GITHUB_USER>  → GITHUB_USER  Packages/CalKit/Sources/FeatureSettings/SettingsView.swift (SettingsLinks),
#                                 docs/appstore/store-listing.md, docs/appstore/app-review-answers.md,
#                                 docs/appstore/CHECKLIST.md
#
# Safe to run once; it refuses if a placeholder is already gone, and lists anything left over.
set -euo pipefail
ROOT=${0:A:h:h:h}
(( $# == 3 )) || { echo "usage: $0 EMAIL \"LEGAL NAME\" GITHUB_USER" >&2; exit 2; }
EMAIL=$1 NAME=$2 USER_=$3

[[ $EMAIL == *@*.* && $EMAIL != *[[:space:]\|\&\\]* ]] || { echo "not an email: $EMAIL" >&2; exit 2; }
[[ $USER_ =~ '^[A-Za-z0-9-]+$' ]] || { echo "not a GitHub user name: $USER_" >&2; exit 2; }
[[ -n $NAME && $NAME != *[\|\&\\]* ]] || { echo "legal name must not be empty or contain | & \\" >&2; exit 2; }
USER_=${USER_:l}   # GitHub Pages hosts are lower case

cd "$ROOT"
email_files=(site/privacy/index.html site/support/index.html)
name_files=(site/index.html site/privacy/index.html site/support/index.html docs/appstore/store-listing.md)
user_files=(Packages/CalKit/Sources/FeatureSettings/SettingsView.swift docs/appstore/store-listing.md
            docs/appstore/app-review-answers.md docs/appstore/CHECKLIST.md)

grep -q CONTACT_EMAIL $email_files || { echo "CONTACT_EMAIL already replaced" >&2; exit 1; }

sed -i '' "s|CONTACT_EMAIL|$EMAIL|g" $email_files
sed -i '' "s|LEGAL_NAME|$NAME|g" $name_files
sed -i '' "s|<GITHUB_USER>|$USER_|g" $user_files

# CHECKLIST.md names the placeholders in its instructions, so it isn't checked here.
left=$(grep -ln 'CONTACT_EMAIL\|LEGAL_NAME\|<GITHUB_USER>' site/**/*.html Packages/CalKit/Sources/FeatureSettings/*.swift docs/appstore/store-listing.md docs/appstore/app-review-answers.md 2>/dev/null || true)
if [[ -n $left ]]; then echo "still has placeholders:"; echo "$left"; exit 1; fi
echo "done: https://$USER_.github.io/cal/ (support/, privacy/), contact $EMAIL, © 2026 $NAME"
echo "next: rebuild the app (SettingsLinks changed), push site/ — see docs/appstore/CHECKLIST.md § E"
