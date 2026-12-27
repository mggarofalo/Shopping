#!/usr/bin/env bash
# Archive Milk & Bananas (Release) and export a signed App Store .ipa on this Mac, from any shell
# (including a Rex agent shell). Doesn't upload: scripts/upload.sh does.
#
#   scripts/archive.sh                      build number <yyyymmddhhmm> (UTC), so it never repeats
#   BUILD_NUMBER=42 scripts/archive.sh
#
# Output: build/testflight/<build number>/{MilkAndBananas.xcarchive,export/MilkAndBananas.ipa}.
# Needs: the Apple Distribution identity in the build-signing keychain (skill: build-signing) and the
# App Store profiles in ~/.config/milkandbananas. Which ones depends on the project (docs/apple-account.md):
#   appstore.mobileprovision        the app, while it declares no entitlements
#   appstore-app.mobileprovision    the app, once a target sets CODE_SIGN_ENTITLEMENTS (iCloud, push, share links)
#   appstore-watch.mobileprovision  the Watch app, once a target uses $(WATCH_PROVISIONING_PROFILE)
# Signing settings are passed here, not kept in the project file. The one exception: the app target's
# Release PROVISIONING_PROFILE_SPECIFIER is $(APP_PROVISIONING_PROFILE), because a profile passed on the
# command line reaches every target and a package's resource bundle refuses one.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "${1:-}" != --signed ]; then
    exec build-signing run "$0" --signed   # codesign only works in the session build-signing provides
fi

bundle_id=com.mggarofalo.milkandbananas
watch_bundle_id=$bundle_id.watchkitapp
profiles="$HOME/.config/milkandbananas"
project=Shopping.xcodeproj/project.pbxproj
profile="$profiles/appstore.mobileprovision"
if grep -q CODE_SIGN_ENTITLEMENTS "$project"; then profile="$profiles/appstore-app.mobileprovision"; fi
build="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
work="$PWD/build/testflight/$build"
archive="$work/MilkAndBananas.xcarchive"
app="$archive/Products/Applications/MilkAndBananas.app"

profile_name="$(build-signing install-profile "$profile")"
team="$(openssl smime -inform der -verify -noverify -in "$profile" 2>/dev/null |
    plutil -extract TeamIdentifier.0 raw -)"
keychain="$(build-signing keychain)"
watch_setting=() watch_export=""
if grep -q WATCH_PROVISIONING_PROFILE "$project"; then
    watch_profile_name="$(build-signing install-profile "$profiles/appstore-watch.mobileprovision")"
    watch_setting=("WATCH_PROVISIONING_PROFILE=$watch_profile_name")
    watch_export="<key>$watch_bundle_id</key><string>$watch_profile_name</string>"
fi

mkdir -p "$work"
xcodebuild archive \
    -project Shopping.xcodeproj -scheme Shopping -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" \
    CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$team" \
    CODE_SIGN_IDENTITY="Apple Distribution" APP_PROVISIONING_PROFILE="$profile_name" \
    OTHER_CODE_SIGN_FLAGS="--keychain $keychain" \
    CURRENT_PROJECT_VERSION="$build" ${watch_setting[@]+"${watch_setting[@]}"}

# Refuse to export the wrong thing.
info() { plutil -extract "$1" raw "$app/Info.plist"; }
[ "$(info CFBundleIdentifier)" = "$bundle_id" ] || { echo "archive: wrong bundle ID $(info CFBundleIdentifier)" >&2; exit 1; }
[ "$(info CFBundleVersion)" = "$build" ] || { echo "archive: wrong build number $(info CFBundleVersion)" >&2; exit 1; }
if find "$app" -iname '*fixture*' | grep -q . || grep -rqa 'ShoppingFixtures' "$app"; then
    echo "archive: the Release app contains fixtures" >&2; exit 1
fi

cat > "$work/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key>
  <dict><key>$bundle_id</key><string>$profile_name</string>$watch_export</dict>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>testFlightInternalTestingOnly</key><true/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST

# Xcode copies with /usr/bin/rsync, which starts its other end as whatever `rsync` comes first on PATH;
# Homebrew's rsync 3.x rejects --extended-attributes and the export fails with "Copy failed".
PATH="/usr/bin:$PATH" xcodebuild -exportArchive \
    -archivePath "$archive" -exportOptionsPlist "$work/ExportOptions.plist" -exportPath "$work/export"

echo "Exported $(info CFBundleShortVersionString) ($build), internal TestFlight only: $work/export/MilkAndBananas.ipa"
