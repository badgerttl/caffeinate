#!/bin/sh
set -eu

cd "$(dirname "$0")"
app="$(pwd)/dist/Caffeinate.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
mkdir -p .build/module-cache
cp Info.plist "$app/Contents/Info.plist"
export CLANG_MODULE_CACHE_PATH="$(pwd)/.build/module-cache"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
if [ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]; then
    sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi
swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" -sdk "$sdk" -framework AppKit -framework ServiceManagement Sources/CaffeinateMenuBar/ActivityState.swift Sources/CaffeinateMenuBar/App.swift -o "$app/Contents/MacOS/CaffeinateMenuBar"
swiftc -sdk "$sdk" -framework AppKit Sources/CaffeinateMenuBar/GenerateIcon.swift -o .build/generate-icon
.build/generate-icon .build/AppIcon-1024.png
iconset=.build/AppIcon.iconset
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -s format png -z "$size" "$size" .build/AppIcon-1024.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -s format png -z "$double" "$double" .build/AppIcon-1024.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
python3 scripts/make_icns.py "$iconset" "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
echo "Built $app"
