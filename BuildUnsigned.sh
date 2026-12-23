#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild -version
command -v xcodegen || brew install xcodegen
if ! command -v rustup; then brew install rustup; export PATH="$(brew --prefix rustup)/bin:$PATH"; fi
export RUSTUP_TOOLCHAIN=1.95.0
rustup toolchain install 1.95.0 --profile minimal
rustup target add aarch64-apple-ios --toolchain 1.95.0
export PATH="$(rustup which cargo | xargs dirname):$PATH"
FLIGHT_FETCH_LOCKED=1 bash Tools/prepare.sh
xcodebuild -project build/TestFlight/src/MobileDive.xcodeproj -scheme MobileDive -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$PWD/products" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
mkdir -p Payload
ditto products/Build/Products/Release-iphoneos/MobileDive.app Payload/DiveOffline.app
ditto -c -k --keepParent Payload DiveOffline-unsigned.ipa
unzip -tq DiveOffline-unsigned.ipa
