#!/usr/bin/env bash
# Upload an .ipa made by scripts/archive.sh to App Store Connect (TestFlight).
#
#   scripts/upload.sh build/testflight/<build number>/export/MilkAndBananas.ipa
#
# Needs: the app record for com.mggarofalo.milkandbananas in App Store Connect, and this Mac's
# App Store Connect API key: ASC_KEY_ID and ASC_ISSUER_ID in the environment or in
# ~/.config/plumb/signing.env, with the key at ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8,
# where altool looks for it. Prints none of them.
set -euo pipefail

ipa="${1:?usage: scripts/upload.sh <ipa>}"
env_file="$HOME/.config/plumb/signing.env"
ASC_KEY_ID="${ASC_KEY_ID:-$(sed -n 's/^ASC_KEY_ID=//p' "$env_file")}"
ASC_ISSUER_ID="${ASC_ISSUER_ID:-$(sed -n 's/^ASC_ISSUER_ID=//p' "$env_file")}"
: "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}"

xcrun altool --upload-app --type ios --file "$ipa" --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
echo "Uploaded $ipa. Processing takes a few minutes; the build then appears under TestFlight."
