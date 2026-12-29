#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swift run IconMaker "$work/PortTown.iconset"
iconutil -c icns "$work/PortTown.iconset" -o scripts/PortTown.icns
echo "Made scripts/PortTown.icns"
