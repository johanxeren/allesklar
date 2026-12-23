#!/usr/bin/env bash
# Builds build/Allesklar-unsigned.ipa. Needs macOS with Xcode and Rust.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/prepare.sh

xcodebuild build -quiet -project ios/PhotoCleaner.xcodeproj -scheme PhotoCleaner \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO

rm -rf build/Payload build/Allesklar-unsigned.ipa
mkdir build/Payload
cp -R build/Build/Products/Release-iphoneos/PhotoCleaner.app build/Payload/
cd build && zip -qry Allesklar-unsigned.ipa Payload
