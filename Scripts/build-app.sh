#!/usr/bin/env bash
# Build a signed Debug app to RUN — launch, demo, screenshots. slipway's
# `make build-*` is the unsigned compile check, and an unsigned app has no
# entitlements: no keychain (the share identity) and no sandbox container.
#   Usage: build-app.sh <ios|macos>
# Lands in .build-xcode/Build/Products/Debug[-iphonesimulator]/.
set -euo pipefail
cd "$(dirname "$0")/.."

case "${1:-}" in
    ios) scheme="Donpa-iOS"; destination="generic/platform=iOS Simulator" ;;
    macos) scheme="Donpa-macOS"; destination="platform=macOS" ;;
    *) echo "usage: build-app.sh <ios|macos>" >&2; exit 2 ;;
esac

build() {
    xcodebuild -project Donpa.xcodeproj -scheme "$scheme" -destination "$destination" \
        -derivedDataPath .build-xcode -configuration Debug build
}

echo "Building ${scheme}…"
build >/dev/null 2>&1 || {
    echo "build failed; re-running with full output:" >&2
    build
    exit 1
}
