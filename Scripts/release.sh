#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-}" != "--built" ]]; then Scripts/build.sh universal; fi
app="$PWD/dist/LionPlay.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
[[ "$version" == "$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)" ]]
image="LionPlay-macOS-universal.dmg"
out="$PWD/dist"
work="$(mktemp -d "$out/.release.XXXXXX")"
mount="$work/volume"
mkdir "$work/image" "$mount"
cleanup() {
    if [[ -e "$mount/LionPlay.app" ]]; then
        hdiutil detach "$mount" -quiet || return 1
    fi
    rm -rf "$work"
}
trap cleanup EXIT
codesign --verify --deep --strict "$app"
for target in "$app/Contents/MacOS/LionPlay" "$app/Contents/Helpers/LionPlayHost"; do
    xcrun lipo "$target" -verify_arch arm64
    xcrun lipo "$target" -verify_arch x86_64
done
[[ -s "$app/Contents/Resources/AppIcon.icns" && -s "$app/Contents/Resources/LionTemplate.png" ]]
# The Mac build and Brave extension have independent release numbers.
[[ "$(plutil -extract manifest_version raw Extension/manifest.json)" == 3 ]]
[[ -n "$(plutil -extract version raw Extension/manifest.json)" ]]
for file in player.js reels.js worker.js manifest.json icon16.png icon32.png icon48.png icon128.png; do
    cmp "Extension/$file" "$app/Contents/Resources/Extension/$file"
done
cmp Resources/org.betternowplaying.bridge.json "$app/Contents/Resources/org.betternowplaying.bridge.json"
ditto --norsrc --noextattr "$app" "$work/image/LionPlay.app"
ln -s /Applications "$work/image/Applications"
cp Resources/Install.txt "$work/image/Install.txt"
hdiutil create -volname "LionPlay $version" -fs HFS+ -format UDZO -srcfolder "$work/image" "$work/$image" -quiet
hdiutil verify "$work/$image" -quiet
hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$work/$image" -quiet
[[ "$(readlink "$mount/Applications")" == /Applications ]]
codesign --verify --deep --strict "$mount/LionPlay.app"
swift run CoreChecks "$mount/LionPlay.app"
hdiutil detach "$mount" -quiet
mv -f "$work/$image" "$out/$image"
(cd "$out" && shasum -a 256 "$image" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
echo "Ready for v$version at $out/$image"
