#!/bin/bash
# Builds ConfigPad.app in this folder. Usage: ./build.sh [--install] [--zip] [--publish]
#   --install  copy into /Applications
#   --zip      make ConfigPad.zip (Apple silicon + Intel)
#   --publish  release it on GitHub; everyone's installed copy offers the update
set -euo pipefail
cd "$(dirname "$0")"
APP=ConfigPad.app
# GitHub repo whose releases installed copies check for updates ("" = this Mac only).
RELEASE_REPO="andymerritt07/configpad"

UNIVERSAL=0
for arg in "$@"; do [[ "$arg" == --zip || "$arg" == --publish ]] && UNIVERSAL=1; done

swift build -c release
BIN="$(swift build -c release --show-bin-path)/ConfigPad"
if [[ $UNIVERSAL == 1 ]]; then
    # Shared copies must run on Intel Macs too.
    swift build -c release --triple x86_64-apple-macosx13.0
    X86="$(swift build -c release --triple x86_64-apple-macosx13.0 --show-bin-path)/ConfigPad"
    UNI="$(mktemp -d)/ConfigPad"
    lipo -create "$BIN" "$X86" -output "$UNI"
    BIN="$UNI"
fi

# Version: builds are ordered by build time, so installed copies can tell when a newer one exists.
BUILD_NUM="$(date +%Y%m%d%H%M%S)"
SHORT_VERSION="1.0.$(git rev-list --count HEAD 2>/dev/null || echo 0)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ConfigPad"

ICONSET="$(mktemp -d)/AppIcon.iconset"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

PLIST="$APP/Contents/Info.plist"
cp Resources/Info.plist "$PLIST"
/usr/libexec/PlistBuddy \
    -c "Set :CFBundleShortVersionString $SHORT_VERSION" \
    -c "Set :CFBundleVersion $BUILD_NUM" \
    -c "Add :UpdateSourcePath string $(pwd)/$APP" \
    -c "Add :UpdateGitHubRepo string $RELEASE_REPO" \
    "$PLIST"

codesign --force --deep --sign - "$APP" >/dev/null
echo "Built $(pwd)/$APP ($SHORT_VERSION)"

for arg in "$@"; do
    case "$arg" in
        --install)
            rm -rf "/Applications/$APP"
            cp -R "$APP" /Applications/
            echo "Installed to /Applications/$APP" ;;
        --zip)
            rm -f ConfigPad.zip
            ditto -c -k --keepParent "$APP" ConfigPad.zip
            echo "Zipped to $(pwd)/ConfigPad.zip" ;;
        --publish)
            [[ -n "$RELEASE_REPO" ]] || { echo "Set RELEASE_REPO in build.sh first."; exit 1; }
            scripts/publish-release.sh "$APP" "$SHORT_VERSION" "$BUILD_NUM" "$RELEASE_REPO" ;;
    esac
done
