#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-release}
[[ "$mode" == release || "$mode" == debug || "$mode" == universal ]] || exit 64
out="$PWD/dist"
mkdir -p "$out" .build/AppIcon.iconset
stage="$(mktemp -d "$out/.stage.XXXXXX")"
app="$stage/LionPlay.app"
mkdir -p "$app/Contents/"{Helpers,MacOS,Resources/Extension}
program="$app/Contents/MacOS/LionPlay"
helper="$app/Contents/Helpers/LionPlayHost"

if [[ "$mode" == universal ]]; then
    # Build both slices using the SDK from Xcode or the Command Line Tools.
    sdk="$(xcrun --sdk macosx --show-sdk-path)"
    for arch in arm64 x86_64; do
        build="$stage/$arch"
        mkdir -p "$build"
        options=(-O -whole-module-optimization -swift-version 5 -sdk "$sdk" -target "$arch-apple-macosx13.0" -file-prefix-map "$PWD"=.)
        xcrun swiftc "${options[@]}" -emit-module -emit-library -static -module-name Shared \
            Sources/Shared/*.swift -emit-module-path "$build/Shared.swiftmodule" -o "$build/libShared.a"
        xcrun swiftc "${options[@]}" -I "$build" -L "$build" -lShared -module-name Controller \
            Sources/Controller/*.swift -o "$build/LionPlay"
        xcrun swiftc "${options[@]}" -I "$build" -L "$build" -lShared -module-name Bridge \
            Sources/Bridge/*.swift -o "$build/LionPlayHost"
    done
    for target in "$program" "$helper"; do
        file="$(basename "$target")"
        xcrun lipo -create "$stage/arm64/$file" "$stage/x86_64/$file" -output "$target"
        xcrun lipo "$target" -verify_arch arm64
        xcrun lipo "$target" -verify_arch x86_64
    done
else
    swift build -c "$mode" --product LionPlay
    swift build -c "$mode" --product LionPlayHost
    bin="$(swift build -c "$mode" --show-bin-path)"
    cp "$bin/LionPlay" "$program"
    cp "$bin/LionPlayHost" "$helper"
fi

swift Scripts/Icon.swift "$PWD/.build/AppIcon.iconset"
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp .build/LionTemplate.png "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/org.betternowplaying.bridge.json LICENSE "$app/Contents/Resources/"
cp Extension/{player.js,reels.js,worker.js,manifest.json,icon16.png,icon32.png,icon48.png,icon128.png} "$app/Contents/Resources/Extension/"
codesign --force --sign - "$helper"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ -e "$out/LionPlay.app" ]]; then
    mv "$out/LionPlay.app" "$stage/previous.app"
fi
mv "$app" "$out/"
rm -rf "$stage"
echo "Built $out/LionPlay.app"
