#!/bin/sh
# Bygger "Thermal Print.app" uden Xcode.
# "./build.sh test" kører selvtestene. "./build.sh release" bygger til både Apple Silicon og Intel
# og pakker appen som ThermalPrint.zip til en GitHub-release.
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
mkdir -p "$APP/Contents/Resources" && cp Icon/AppIcon.icns "$APP/Contents/Resources/"  # laves af Icon/build_icon.sh
codesign --force --sign - "$APP"  # ad-hoc-signatur, så macOS husker Bluetooth-tilladelsen
echo "Bygget: $(pwd)/$APP"
if [ "$1" = "release" ]; then
    rm -f ThermalPrint.zip
    ditto -c -k --keepParent "$APP" ThermalPrint.zip  # ditto bevarer signatur og attributter
    echo "Pakket: $(pwd)/ThermalPrint.zip"
fi
