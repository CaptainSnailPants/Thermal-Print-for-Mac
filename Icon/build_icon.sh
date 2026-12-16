#!/bin/sh
# Makes Icon/AppIcon.icns from Icon/main.swift. Only run it when the icon changes; build.sh copies the finished file.
set -e
cd "$(dirname "$0")/.."
CACHE="${TMPDIR:-/tmp}/tinyprint-swift-cache"
swiftc -module-cache-path "$CACHE" Sources/Protocol.swift Sources/Dither.swift Icon/main.swift -o "$CACHE-icon"
"$CACHE-icon" Icon/icon_1024.png Icon/AppIcon.icns
echo "Made: $(pwd)/Icon/AppIcon.icns"
