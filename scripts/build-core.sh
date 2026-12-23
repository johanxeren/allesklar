#!/usr/bin/env bash
# Builds the Rust core for iPhone and simulator and generates the Swift
# bindings into ios/Generated. Needs macOS with Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."

export IPHONEOS_DEPLOYMENT_TARGET=17.0
out=ios/Generated
device=target/aarch64-apple-ios/release/libcleaner_core.a
simulator=target/aarch64-apple-ios-sim/release/libcleaner_core.a

rustup target add aarch64-apple-ios aarch64-apple-ios-sim
cargo build --locked --release -p cleaner-core \
  --target aarch64-apple-ios --target aarch64-apple-ios-sim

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
