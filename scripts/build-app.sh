#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

swift build -c release --product PortTown
app="dist/Port Town.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/PortTown" "$app/Contents/MacOS/PortTown"
cp scripts/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "Built $PWD/$app"

if [ "${1:-}" = "--open" ]; then open "$app"; fi
