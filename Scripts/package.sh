#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-}" != "--built" ]]; then Scripts/build.sh; fi
codesign --verify --deep --strict dist/BetterNowPlaying.app
out="$PWD/dist"
stage="$(mktemp -d "$out/.package.XXXXXX")"
root="$stage/BetterNowPlaying"
mkdir -p "$root"
for entry in .gitignore Package.swift README.md LICENSE Docs Extension Resources Scripts Sources Tests; do
    ditto --norsrc --noextattr "$entry" "$root/$entry"
done
find "$root" -name .DS_Store -type f -delete
archive() {
    local name="$1"
    ditto -c -k --norsrc --noextattr --keepParent "$root" "$stage/$name.zip"
    unzip -tq "$stage/$name.zip"
    mv -f "$stage/$name.zip" "$out/"
}
archive BetterNowPlaying-source
mkdir -p "$root/dist"
ditto --norsrc --noextattr "$out/BetterNowPlaying.app" "$root/dist/BetterNowPlaying.app"
codesign --verify --deep --strict "$root/dist/BetterNowPlaying.app"
archive "BetterNowPlaying-macOS-$(uname -m)"
rm -rf "$stage"
echo "Archives ready in $out"
