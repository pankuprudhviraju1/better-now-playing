#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
if [[ "${1:-}" != "--built" ]]; then Scripts/build.sh; fi
app="$HOME/Applications/LionPlay.app"
support="$HOME/Library/Application Support/LionPlay"
prior="$HOME/Library/Application Support/BetterNowPlaying"
if [[ ! -f "$support/.installed" && -f "$prior/.installed" ]]; then support="$prior"; fi
# Brave for macOS overrides Chromium's per-user host path to Google/Chrome.
hosts="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
name=org.betternowplaying.bridge
codesign --verify --deep --strict dist/LionPlay.app
mkdir -p "$HOME/Applications" "$support" "$hosts"
if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != org.betternowplaying.app ]]; then
    echo "A different app already exists at $app" >&2
    exit 1
fi
if [[ -e "$support/Extension" && ! -f "$support/.installed" ]]; then
    echo "Unrecognized Extension folder in $support" >&2
    exit 1
fi
template="dist/LionPlay.app/Contents/Resources/$name.json"
if [[ -f "$hosts/$name.json" ]] && {
    [[ "$(plutil -extract name raw "$hosts/$name.json")" != "$name" ]] ||
    [[ "$(plutil -extract allowed_origins json -o - "$hosts/$name.json")" != "$(plutil -extract allowed_origins json -o - "$template")" ]]
}; then
    echo "Unknown native host file at $hosts/$name.json" >&2
    exit 1
fi
stage="$(mktemp -d "$support/.install.XXXXXX")"
ditto dist/LionPlay.app "$stage/LionPlay.app"
ditto "$stage/LionPlay.app/Contents/Resources/Extension" "$stage/Extension"
cp "$stage/LionPlay.app/Contents/Resources/$name.json" "$stage/$name.json"
plutil -replace path -string "$app/Contents/Helpers/LionPlayHost" "$stage/$name.json"
plutil -convert json "$stage/$name.json"
codesign --verify --deep --strict "$stage/LionPlay.app"
if [[ -e "$app" ]]; then mv "$app" "$stage/previous.app"; fi
if [[ -e "$support/Extension" ]]; then mv "$support/Extension" "$stage/previous-extension"; fi
mv "$stage/LionPlay.app" "$app"
mv "$stage/Extension" "$support/Extension"
mv "$stage/$name.json" "$hosts/"
touch "$support/.installed"
rm -rf "$stage"
echo "Installed $app"
if [[ -d "$HOME/Applications/BetterNowPlaying.app" ]]; then
    echo "Quit BetterNowPlaying and move the old app out of ~/Applications. Keep the extension installed."
fi
echo "For a new Brave profile, enable Developer mode at brave://extensions and load:"
echo "$support/Extension"
echo "On updates click Reload on the extension. Approve Instagram access if asked. Refresh a player tab only if it is missing."
