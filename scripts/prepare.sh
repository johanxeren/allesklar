#!/usr/bin/env bash
# Builds the Rust core for iPhone and simulator, generates the Swift bindings
# and creates ios/PhotoCleaner.xcodeproj. Needs macOS with Xcode and Rust.
set -euo pipefail
cd "$(dirname "$0")/.."

export IPHONEOS_DEPLOYMENT_TARGET=17.0
out=ios/Generated
# The simulator runs with the architecture of the Mac.
case "$(uname -m)" in
  arm64) simulator_target=aarch64-apple-ios-sim ;;
  *) simulator_target=x86_64-apple-ios ;;
esac
device=target/aarch64-apple-ios/release/libcleaner_core.a
simulator=target/$simulator_target/release/libcleaner_core.a

rustup target add aarch64-apple-ios "$simulator_target"
cargo build --locked --release -p cleaner-core \
  --target aarch64-apple-ios --target "$simulator_target"

rm -rf "$out"
mkdir -p "$out/Swift" "$out/Headers"
cargo run --locked -p bindgen -- "$device" "$out/Swift" --swift-sources
cargo run --locked -p bindgen -- "$device" "$out/Headers" --headers
cargo run --locked -p bindgen -- "$device" "$out/Headers" \
  --modulemap --module-name cleaner_coreFFI --modulemap-filename module.modulemap

xcodebuild -create-xcframework \
  -library "$device" -headers "$out/Headers" \
  -library "$simulator" -headers "$out/Headers" \
  -output "$out/CleanerCore.xcframework"

# The finished program is used because Homebrew compiles it for many minutes
# on Intel Macs.
version=2.49.1
checksum=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
tool=target/xcodegen-$version
if [[ ! -d $tool ]]; then
  mkdir -p "$tool.part"
  curl -sSfL --retry 3 -o "$tool.zip" \
    "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
  echo "$checksum  $tool.zip" | shasum -a 256 -c -
  unzip -qo "$tool.zip" -d "$tool.part"
  mv "$tool.part" "$tool"
fi
"$tool/xcodegen/bin/xcodegen" generate --spec ios/project.yml
