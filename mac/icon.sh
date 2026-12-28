#!/bin/sh
# Regenerates mac/AppIcon.icns from mac/AppIcon.svg. Needs rsvg-convert (brew install librsvg).
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
set="$tmp/AppIcon.iconset"
mkdir "$set"
for s in 16 32 128 256 512; do
    rsvg-convert -w "$s" -h "$s" AppIcon.svg -o "$set/icon_${s}x${s}.png"
    rsvg-convert -w $((s * 2)) -h $((s * 2)) AppIcon.svg -o "$set/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$set" -o AppIcon.icns
