#!/bin/sh
# Compiles mac/AppIcon.icon (SVG layers, editable in Icon Composer) into the files the app ships:
# Assets.car for macOS 26 and later, AppIcon.icns for earlier ones, and the README's AppIcon.png.
# Needs Xcode 26 or newer.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun actool AppIcon.icon --compile "$tmp" --app-icon AppIcon --platform macosx \
    --minimum-deployment-target 13.0 --output-partial-info-plist "$tmp/partial.plist" \
    --errors --warnings --output-format human-readable-text
cp "$tmp/Assets.car" "$tmp/AppIcon.icns" .
# Not `xcrun ictool`, which is another tool.
"$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" AppIcon.icon --export-image \
    --output-file "$PWD/AppIcon.png" --platform macOS \
    --rendition Default --width 256 --height 256 --scale 2 >/dev/null
