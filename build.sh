#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="build/MicMutter.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" Sources/*.swift -o "build/MicMutter-$arch"
done
lipo -create build/MicMutter-arm64 build/MicMutter-x86_64 -output "$APP/Contents/MacOS/MicMutter"

swift Tools/make-icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"

case "${1:-}" in
install)
    pkill -x MicMutter || true
    rm -rf /Applications/MicMutter.app
    cp -R "$APP" /Applications/
    open /Applications/MicMutter.app
    echo "Installed to /Applications/MicMutter.app"
    ;;
dist)
    mkdir -p "build/Mic Mutter"
    cp -R "$APP" "build/Mic Mutter/"
    cp INSTALL.txt "build/Mic Mutter/How to install.txt"
    ditto -c -k --keepParent "build/Mic Mutter" build/MicMutter.zip
    echo "Packed build/MicMutter.zip"
    ;;
esac
