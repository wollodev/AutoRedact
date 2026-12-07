#!/bin/bash
# Builds the release files into ./dist: the macOS app as a disk image and the command-line tools as a zip.
# Usage: scripts/package-release.sh <version> [build-number]
#
# Signing and notarization happen when the environment provides what they need, as the Release
# workflow does. Without it (on your own Mac) the files are signed ad hoc, as before.
#   SIGNING_IDENTITY   a Developer ID Application identity in the keychain, by name or fingerprint
#   NOTARY_KEY_FILE    an App Store Connect API key (.p8), with NOTARY_KEY_ID and NOTARY_ISSUER_ID
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?Usage: scripts/package-release.sh <version> [build-number]}"
BUILD="${2:-1}"
rm -rf dist build/release
mkdir -p dist build/release/dmg build/release/tools

# Signs with the Developer ID where there is one: hardened runtime and a secure timestamp, as
# notarization requires. Otherwise ad hoc, which lets the files run on this Mac only without warnings.
sign() {
    if [ -n "${SIGNING_IDENTITY:-}" ]; then
        codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$@"
    else
        codesign --force --options runtime --sign - "$@"
    fi
}

# Sends a file to Apple's notary service and waits for the verdict. Prints Apple's log if it is refused.
notarize() {
    echo "Notarizing $1"
    local result id status
    result="$(xcrun notarytool submit "$1" --key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID" \
        --issuer "$NOTARY_ISSUER_ID" --wait --output-format json)"
    id="$(echo "$result" | /usr/bin/python3 -c 'import json, sys; print(json.load(sys.stdin).get("id", ""))')"
    status="$(echo "$result" | /usr/bin/python3 -c 'import json, sys; print(json.load(sys.stdin).get("status", ""))')"
    if [ "$status" != "Accepted" ]; then
        echo "Notarization of $1 ended with: ${status:-no answer}"
        [ -n "$id" ] && xcrun notarytool log "$id" --key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" || true
        exit 1
    fi
}

echo "Building AutoRedact.app $VERSION ($BUILD), universal"
if ! xcodebuild -project AutoRedact.xcodeproj -scheme AutoRedact -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath build/release/DerivedData \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" build > build/release/xcodebuild.log 2>&1; then
    grep -E "error" build/release/xcodebuild.log || tail -30 build/release/xcodebuild.log
    exit 1
fi
cp -R build/release/DerivedData/Build/Products/Release/AutoRedact.app build/release/dmg/
sign build/release/dmg/AutoRedact.app
codesign --verify --strict --deep build/release/dmg/AutoRedact.app
ln -s /Applications build/release/dmg/Applications
hdiutil create -volname "AutoRedact" -srcfolder build/release/dmg -ov -format UDZO "dist/AutoRedact-$VERSION.dmg" > /dev/null
if [ -n "${SIGNING_IDENTITY:-}" ]; then
    codesign --force --timestamp --sign "$SIGNING_IDENTITY" "dist/AutoRedact-$VERSION.dmg"
fi

echo "Building command-line tools, universal"
swift build -c release --arch arm64 --arch x86_64 --product autoredact-cli > /dev/null
swift build -c release --arch arm64 --arch x86_64 --product autoredact-mcp > /dev/null
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
cp "$BIN/autoredact-cli" "$BIN/autoredact-mcp" build/release/tools/
# The model lives in this bundle and must stay next to the tools.
cp -R "$BIN/AutoRedact_AutoRedactCore.bundle" build/release/tools/
sign build/release/tools/autoredact-cli build/release/tools/autoredact-mcp
ditto -c -k build/release/tools "dist/autoredact-tools-$VERSION-macos.zip"

if [ -n "${SIGNING_IDENTITY:-}" ] && [ -n "${NOTARY_KEY_FILE:-}" ]; then
    notarize "dist/AutoRedact-$VERSION.dmg"
    # The ticket travels with the disk image, so the app also opens on a Mac that is offline.
    xcrun stapler staple "dist/AutoRedact-$VERSION.dmg"
    # A zip cannot carry a ticket; macOS looks the tools up online when they first run.
    notarize "dist/autoredact-tools-$VERSION-macos.zip"
    touch build/release/notarized
else
    echo "Not notarized: no signing identity or no notarization key in the environment."
fi

(cd dist && shasum -a 256 * > SHA256SUMS.txt)
ls -lh dist
