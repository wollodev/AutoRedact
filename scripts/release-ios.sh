#!/bin/bash
# Builds the app for iPhone and iPad as the App Store wants it, and sends it to App Store Connect.
# Usage: scripts/release-ios.sh [--upload] [build-number]
#
# Without --upload the result is build/ios/export/Caviardo.ipa, signed for the App Store, and
# nothing leaves this Mac but what signing needs. With --upload the build goes to App Store Connect,
# where it shows up under TestFlight after a few minutes and can be chosen for a version of the app.
#
# It needs what a build for a device needs, and a little more:
#   - Config/Local.xcconfig with the team, see Config/Signing.xcconfig
#   - the Apple account of that team in Xcode (Settings > Accounts), with the right to sign for
#     distribution. Xcode registers the app's bundle ID and makes the certificate and the profile itself.
#   - for --upload: the app in App Store Connect, created once by hand with the bundle ID below
#
# The version is MARKETING_VERSION from the project. The build number must grow with every upload of
# the same version; it is the number of commits unless you pass one.
set -euo pipefail
cd "$(dirname "$0")/.."

DESTINATION=export
BUILD=""
for argument in "$@"; do
    case "$argument" in
        --upload) DESTINATION=upload ;;
        *[!0-9]*|"") echo "Usage: scripts/release-ios.sh [--upload] [build-number]"; exit 1 ;;
        *) BUILD="$argument" ;;
    esac
done
BUILD="${BUILD:-$(git rev-list --count HEAD)}"

if ! grep -q "^DEVELOPMENT_TEAM" Config/Local.xcconfig 2> /dev/null; then
    echo "No team in Config/Local.xcconfig. See Config/Signing.xcconfig."
    exit 1
fi

OUT=build/ios
ARCHIVE="$OUT/Caviardo.xcarchive"
rm -rf "$ARCHIVE" "$OUT/export"
mkdir -p "$OUT"

# Shows what went wrong without the thousands of lines xcodebuild writes on the way.
run() {
    local log="$1"; shift
    if ! "$@" > "$log" 2>&1; then
        grep -E "error|rror:" "$log" | sort -u || tail -30 "$log"
        echo "The full log is in $log"
        exit 1
    fi
}

echo "Archiving Caviardo for iOS, build $BUILD"
run "$OUT/archive.log" xcodebuild archive -project Caviardo.xcodeproj -scheme Caviardo \
    -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$OUT/DerivedData" \
    -archivePath "$ARCHIVE" -allowProvisioningUpdates CURRENT_PROJECT_VERSION="$BUILD"

APP="$ARCHIVE/Products/Applications/Caviardo.app"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Info.plist")"
BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw "$APP/Info.plist")"

# The archive is signed for development. Exporting signs it again for the App Store, with a
# certificate and a profile that Xcode manages for the team.
cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>app-store-connect</string>
    <key>destination</key><string>$DESTINATION</string>
    <key>signingStyle</key><string>automatic</string>
    <key>manageAppVersionAndBuildNumber</key><false/>
    <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST

if [ "$DESTINATION" = upload ]; then
    echo "Uploading $BUNDLE_ID $VERSION ($BUILD) to App Store Connect"
else
    echo "Exporting $BUNDLE_ID $VERSION ($BUILD) for the App Store"
fi
run "$OUT/export.log" xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
    -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates

if [ "$DESTINATION" = upload ]; then
    echo "Uploaded. The build appears under TestFlight in App Store Connect once Apple has processed it."
else
    ls -lh "$OUT/export"
fi
