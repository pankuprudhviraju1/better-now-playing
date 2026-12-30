#!/bin/bash
set -euo pipefail
app="$HOME/Applications/LionPlay.app"
support="$HOME/Library/Application Support/LionPlay"
prior="$HOME/Library/Application Support/BetterNowPlaying"
if [[ ! -f "$support/.installed" && -f "$prior/.installed" ]]; then support="$prior"; fi
manifest="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.betternowplaying.bridge.json"
[[ -f "$support/.installed" ]] || { echo "No script installation found."; exit 1; }
if [[ -f "$manifest" && "$(plutil -extract path raw "$manifest")" == "$app/Contents/Helpers/LionPlayHost" ]]; then
    rm "$manifest"
fi
if [[ -d "$app" && "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == org.betternowplaying.app ]]; then
    rm -rf "$app"
fi
rm -rf "$support/Extension"
rm "$support/.installed"
rmdir "$support" 2>/dev/null || true
defaults delete org.betternowplaying.app hideIcon 2>/dev/null || true
defaults delete org.betternowplaying.app compactIcon 2>/dev/null || true
defaults delete org.betternowplaying.app hideShortsControls 2>/dev/null || true
echo "Removed LionPlay. Remove its extension from brave://extensions if still listed."
