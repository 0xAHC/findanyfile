#!/bin/sh
# Builds build/findanyfile.app. SIGN_ID picks a signing identity; the default is ad hoc.
set -eu
cd "$(dirname "$0")"
app=build/findanyfile.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
blood build findanyfile.main --release -o "$app/Contents/MacOS/findanyfile"
cp mac/Info.plist "$app/Contents/Info.plist"
cp mac/Assets.car mac/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign "${SIGN_ID:--}" "$app"
codesign --verify --strict "$app"
echo "built $app"
