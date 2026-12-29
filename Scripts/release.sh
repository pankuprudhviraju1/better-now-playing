#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-}" != "--built" ]]; then Scripts/build.sh universal; fi
app="$PWD/dist/BetterNowPlaying.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
[[ "$version" == "$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)" ]]
image="BetterNowPlaying-macOS-universal.dmg"
out="$PWD/dist"
work="$(mktemp -d "$out/.release.XXXXXX")"
mount="$work/volume"
mkdir "$work/image" "$mount"
cleanup() {
    if [[ -e "$mount/BetterNowPlaying.app" ]]; then
        hdiutil detach "$mount" -quiet || return 1
    fi
    rm -rf "$work"
}
trap cleanup EXIT
codesign --verify --deep --strict "$app"
for target in "$app/Contents/MacOS/BetterNowPlaying" "$app/Contents/Helpers/BetterNowPlayingHost"; do
    xcrun lipo "$target" -verify_arch arm64
    xcrun lipo "$target" -verify_arch x86_64
done
for file in player.js worker.js manifest.json; do
    cmp "Extension/$file" "$app/Contents/Resources/Extension/$file"
done
cmp Resources/org.betternowplaying.bridge.json "$app/Contents/Resources/org.betternowplaying.bridge.json"
ditto --norsrc --noextattr "$app" "$work/image/BetterNowPlaying.app"
ln -s /Applications "$work/image/Applications"
cp Resources/Install.txt "$work/image/Install.txt"
hdiutil create -volname "BetterNowPlaying $version" -fs HFS+ -format UDZO -srcfolder "$work/image" "$work/$image" -quiet
hdiutil verify "$work/$image" -quiet
hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$work/$image" -quiet
[[ "$(readlink "$mount/Applications")" == /Applications ]]
codesign --verify --deep --strict "$mount/BetterNowPlaying.app"
swift run CoreChecks "$mount/BetterNowPlaying.app"
hdiutil detach "$mount" -quiet
mv -f "$work/$image" "$out/$image"
(cd "$out" && shasum -a 256 "$image" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
echo "Ready for v$version at $out/$image"
