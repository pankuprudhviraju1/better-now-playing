#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
qa="$PWD/.build/Integration"
mkdir -p "$qa/Contents/"{Helpers,MacOS}
mkdir -p dist
swiftc -D BNP_INTEGRATION -emit-module -emit-library -static -module-name Shared Sources/Shared/*.swift -emit-module-path "$qa/Shared.swiftmodule" -o "$qa/libShared.a"
swiftc -I "$qa" -L "$qa" -lShared Sources/Bridge/main.swift -o "$qa/Contents/Helpers/BetterNowPlayingHost"
swiftc -D BNP_INTEGRATION -I "$qa" -L "$qa" -lShared Sources/Controller/{BridgeServer,PlayerModel,PlayerView,Scrubber,ShortsControls}.swift Tests/Integration/main.swift -o "$qa/Contents/MacOS/BetterNowPlaying"
ffmpeg -loglevel error -y -f lavfi -i testsrc2=size=320x180:duration=12:rate=12 -an -vcodec libvpx -b:v 180k "$qa/video.webm"
node Tests/Integration/brave.js "$@"
