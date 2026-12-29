#!/bin/bash
set -euo pipefail
app="$HOME/Applications/BetterNowPlaying.app"
support="$HOME/Library/Application Support/BetterNowPlaying"
manifest="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.betternowplaying.bridge.json"
[[ -f "$support/.installed" ]] || { echo "No script installation found."; exit 1; }
if [[ -f "$manifest" && "$(plutil -extract path raw "$manifest")" == "$app/Contents/Helpers/BetterNowPlayingHost" ]]; then
    rm "$manifest"
fi
if [[ -d "$app" && "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == org.betternowplaying.app ]]; then
    rm -rf "$app"
fi
rm -rf "$support/Extension"
rm "$support/.installed"
rmdir "$support" 2>/dev/null || true
defaults delete org.betternowplaying.app hideIcon 2>/dev/null || true
echo "Removed BetterNowPlaying. Remove its extension from brave://extensions if still listed."
