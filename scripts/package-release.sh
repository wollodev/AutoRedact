#!/bin/bash
# Builds the release files into ./dist: the macOS app as a disk image and the command-line tools as a zip.
# Usage: scripts/package-release.sh <version> [build-number]
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?Usage: scripts/package-release.sh <version> [build-number]}"
BUILD="${2:-1}"
rm -rf dist build/release
mkdir -p dist build/release/dmg build/release/tools

echo "Building AutoRedact.app $VERSION ($BUILD), universal"
if ! xcodebuild -project AutoRedact.xcodeproj -scheme AutoRedact -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath build/release/DerivedData \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" build > build/release/xcodebuild.log 2>&1; then
    grep -E "error" build/release/xcodebuild.log || tail -30 build/release/xcodebuild.log
    exit 1
fi
cp -R build/release/DerivedData/Build/Products/Release/AutoRedact.app build/release/dmg/
ln -s /Applications build/release/dmg/Applications
hdiutil create -volname "AutoRedact" -srcfolder build/release/dmg -ov -format UDZO "dist/AutoRedact-$VERSION.dmg" > /dev/null

echo "Building command-line tools, universal"
swift build -c release --arch arm64 --arch x86_64 --product autoredact-cli > /dev/null
swift build -c release --arch arm64 --arch x86_64 --product autoredact-mcp > /dev/null
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
cp "$BIN/autoredact-cli" "$BIN/autoredact-mcp" build/release/tools/
# The name model lives in this bundle and must stay next to the tools.
cp -R "$BIN/AutoRedact_AutoRedactCore.bundle" build/release/tools/
codesign --force --sign - build/release/tools/autoredact-cli build/release/tools/autoredact-mcp
ditto -c -k build/release/tools "dist/autoredact-tools-$VERSION-macos.zip"

(cd dist && shasum -a 256 * > SHA256SUMS.txt)
ls -lh dist
