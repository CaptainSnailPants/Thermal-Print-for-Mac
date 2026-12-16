#!/bin/sh
# Builds "Thermal Print.app" without Xcode (Command Line Tools are enough).
# "./build.sh test" runs the self-tests. "./build.sh release" builds for both Apple silicon and Intel
# and packs the app as ThermalPrint.zip for a GitHub release.
set -e
cd "$(dirname "$0")"
CACHE="${TMPDIR:-/tmp}/tinyprint-swift-cache"

if [ "$1" = "test" ]; then
    swiftc -module-cache-path "$CACHE" Sources/Protocol.swift Sources/Dither.swift Tests/main.swift -o "$CACHE-selftest"
    "$CACHE-selftest"
    swiftc -module-cache-path "$CACHE" Sources/Protocol.swift Sources/Dither.swift Sources/Renderer.swift Sources/Model.swift Sources/Printer.swift \
        Tests/model/main.swift -o "$CACHE-modeltest"
    "$CACHE-modeltest"
    exit 0
fi

APP="Thermal Print.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
if [ "$1" = "release" ]; then
    for arch in arm64 x86_64; do
        swiftc -O -parse-as-library -module-cache-path "$CACHE" -target $arch-apple-macos14 \
            Sources/*.swift -o "$CACHE-$arch"
    done
    lipo -create "$CACHE-arm64" "$CACHE-x86_64" -output "$APP/Contents/MacOS/ThermalPrint"
else
    swiftc -O -parse-as-library -module-cache-path "$CACHE" -target arm64-apple-macos14 \
        Sources/*.swift -o "$APP/Contents/MacOS/ThermalPrint"
fi
cp Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources" && cp Icon/AppIcon.icns "$APP/Contents/Resources/"  # made by Icon/build_icon.sh
codesign --force --sign - "$APP"  # ad-hoc signature, so macOS remembers the Bluetooth permission
echo "Built: $(pwd)/$APP"
if [ "$1" = "release" ]; then
    rm -f ThermalPrint.zip
    ditto -c -k --keepParent "$APP" ThermalPrint.zip  # ditto keeps the signature and attributes
    echo "Packed: $(pwd)/ThermalPrint.zip"
fi
