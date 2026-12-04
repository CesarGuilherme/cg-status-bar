#!/bin/bash
# Builds macos/build/CGStatusBar.app from the SwiftPM release binary.
# Signed for this Mac: enough for SMAppService login items.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
bins="$(swift build -c release --show-bin-path)"
bin="$bins/CGStatusBar"
app="build/CGStatusBar.app"

rm -rf "$app" build/AppIcon.iconset
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/CGStatusBar"
cp Resources/Info.plist "$app/Contents/Info.plist"
# Translations and the Claude mark: Bundle.module looks for this bundle in Contents/Resources.
cp -R "$bins/CGStatusBar_CGStatusBar.bundle" "$app/Contents/Resources/"

swift scripts/make-icon.swift build/AppIcon.iconset Sources/CGStatusBar/Resources/claude.svg
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"

# A development certificate keeps the signature stable across rebuilds, so the
# Keychain "Always Allow" for the Claude Code item survives. Ad-hoc otherwise.
identity="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}"
codesign --force --sign "${identity:--}" "$app"
echo "$(pwd)/$app"
