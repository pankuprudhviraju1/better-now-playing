#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-release}
[[ "$mode" == release || "$mode" == debug ]] || exit 64
swift build -c "$mode" --product BetterNowPlaying
swift build -c "$mode" --product BetterNowPlayingHost
bin="$(swift build -c "$mode" --show-bin-path)"
out="$PWD/dist"
mkdir -p "$out" .build/AppIcon.iconset
swift Scripts/Icon.swift "$PWD/.build/AppIcon.iconset"
stage="$(mktemp -d "$out/.stage.XXXXXX")"
app="$stage/BetterNowPlaying.app"
mkdir -p "$app/Contents/"{Helpers,MacOS,Resources}
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$app/Contents/"
cp "$bin/BetterNowPlaying" "$app/Contents/MacOS/"
cp "$bin/BetterNowPlayingHost" "$app/Contents/Helpers/"
codesign --force --sign - "$app/Contents/Helpers/BetterNowPlayingHost"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ -e "$out/BetterNowPlaying.app" ]]; then
    mv "$out/BetterNowPlaying.app" "$stage/previous.app"
fi
mv "$app" "$out/"
rm -rf "$stage"
echo "Built $out/BetterNowPlaying.app"
