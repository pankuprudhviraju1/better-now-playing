#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-}" != "--built" ]]; then Scripts/build.sh; fi
codesign --verify --deep --strict dist/LionPlay.app
out="$PWD/dist"
stage="$(mktemp -d "$out/.package.XXXXXX")"
root="$stage/LionPlay"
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
archive LionPlay-source
mkdir -p "$root/dist"
ditto --norsrc --noextattr "$out/LionPlay.app" "$root/dist/LionPlay.app"
codesign --verify --deep --strict "$root/dist/LionPlay.app"
archive "LionPlay-macOS-$(uname -m)"
rm -rf "$stage"
echo "Archives ready in $out"
