#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

swift build -c release --product PortTown
app="dist/Port Town.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/PortTown" "$app/Contents/MacOS/PortTown"
strip -S -x "$app/Contents/MacOS/PortTown"
cp scripts/Info.plist "$app/Contents/Info.plist"
cp scripts/PortTown.icns "$app/Contents/Resources/PortTown.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
zip="dist/Port-Town-$version.zip"
rm -f "$zip"
ditto -c -k --norsrc --keepParent "$app" "$zip"
echo "Built $PWD/$app"
echo "Built $PWD/$zip"

if [ "${1:-}" = "--open" ]; then open "$app"; fi
