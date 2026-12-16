#!/bin/sh
# Laver Icon/AppIcon.icns fra Icon/main.swift. Kør kun, når ikonet ændres; build.sh kopierer den færdige fil.
set -e
cd "$(dirname "$0")/.."
CACHE="${TMPDIR:-/tmp}/tinyprint-swift-cache"
swiftc -module-cache-path "$CACHE" Sources/Protocol.swift Sources/Dither.swift Icon/main.swift -o "$CACHE-icon"
"$CACHE-icon" Icon/icon_1024.png Icon/AppIcon.icns
echo "Lavet: $(pwd)/Icon/AppIcon.icns"
