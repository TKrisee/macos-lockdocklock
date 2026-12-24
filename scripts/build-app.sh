#!/bin/bash
# Builds build/LockDockLock.app.
#
# macOS ties the Accessibility permission to the app's signature, so signing
# with a real certificate keeps the permission across rebuilds. Set
# SIGN_IDENTITY to choose one; "-" signs ad hoc.
#
# RELEASE=1 makes a build for distribution: for Apple silicon and Intel, signed
# with a Developer ID certificate and a secure timestamp, ready to notarize.
set -euo pipefail
cd "$(dirname "$0")/.."

app=build/LockDockLock.app

find_identity() {
    security find-identity -v -p codesigning | awk -v kind="$1" 'index($0, "\"" kind) { print $2; exit }'
}
identity=${SIGN_IDENTITY:-$(find_identity "Developer ID Application")}
build=(-c release)
timestamp=--timestamp=none
if [ -n "${RELEASE:-}" ]; then
    if [ -z "$identity" ]; then
        echo "A release build needs a Developer ID Application certificate." >&2
        exit 1
    fi
    build+=(--arch arm64 --arch x86_64)
    timestamp=--timestamp
fi
identity=${identity:-$(find_identity "Apple Development")}
identity=${identity:--}

swift build "${build[@]}"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build "${build[@]}" --show-bin-path)/LockDockLock" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --options runtime "$timestamp" --sign "$identity" "$app"

if [ "$identity" = "-" ]; then
    echo "Signed ad hoc: you will have to grant Accessibility again after every build."
fi
echo "Built $app"
