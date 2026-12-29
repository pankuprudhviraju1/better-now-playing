#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
if [[ "${1:-}" != "--built" ]]; then Scripts/build.sh; fi
app="$HOME/Applications/BetterNowPlaying.app"
support="$HOME/Library/Application Support/BetterNowPlaying"
# Brave for macOS overrides Chromium's per-user host path to Google/Chrome.
hosts="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
name=org.betternowplaying.bridge
codesign --verify --deep --strict dist/BetterNowPlaying.app
mkdir -p "$HOME/Applications" "$support" "$hosts"
if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != org.betternowplaying.app ]]; then
    echo "A different app already exists at $app" >&2
    exit 1
fi
if [[ -e "$support/Extension" && ! -f "$support/.installed" ]]; then
    echo "Unrecognized Extension folder in $support" >&2
    exit 1
fi
if [[ -f "$hosts/$name.json" && "$(plutil -extract name raw "$hosts/$name.json")" != "$name" ]]; then
    echo "Unknown native host file at $hosts/$name.json" >&2
    exit 1
fi
stage="$(mktemp -d "$support/.install.XXXXXX")"
ditto dist/BetterNowPlaying.app "$stage/BetterNowPlaying.app"
ditto Extension "$stage/Extension"
cp "Resources/$name.json" "$stage/$name.json"
plutil -replace path -string "$app/Contents/Helpers/BetterNowPlayingHost" "$stage/$name.json"
plutil -convert json "$stage/$name.json"
codesign --verify --deep --strict "$stage/BetterNowPlaying.app"
if [[ -e "$app" ]]; then mv "$app" "$stage/previous.app"; fi
if [[ -e "$support/Extension" ]]; then mv "$support/Extension" "$stage/previous-extension"; fi
mv "$stage/BetterNowPlaying.app" "$app"
mv "$stage/Extension" "$support/Extension"
mv "$stage/$name.json" "$hosts/"
touch "$support/.installed"
rm -rf "$stage"
echo "Installed $app"
echo "In brave://extensions, enable Developer mode, then Load unpacked and choose:"
echo "$support/Extension"
echo "On updates click Reload on the extension. Refresh a YouTube tab only if it is missing."
