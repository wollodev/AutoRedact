#!/bin/bash
# Builds the macOS app into ./build/AutoRedact.app. Requires Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
if ! xcodebuild -project AutoRedact.xcodeproj -scheme AutoRedact -configuration Release \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData build > build/xcodebuild.log 2>&1; then
    grep -E "error" build/xcodebuild.log || tail -20 build/xcodebuild.log
    echo "Build failed. Full log: build/xcodebuild.log"
    exit 1
fi

rm -rf build/AutoRedact.app
cp -R build/DerivedData/Build/Products/Release/AutoRedact.app build/AutoRedact.app
echo "Built build/AutoRedact.app"
