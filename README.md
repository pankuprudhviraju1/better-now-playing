# BetterNowPlaying

A native macOS menu bar controller for YouTube and YouTube Music in Brave. Click **Repeat** to loop the current video. Click the artwork, title or artist to restore its window and select its original tab, even after moving the tab.

The app uses SwiftUI, AppKit and a Manifest V3 extension. All controller traffic stays on the Mac. There are no service accounts, dependencies to install at runtime, background daemons or external media services.

## Download for Mac

**[Download BetterNowPlaying for macOS](https://github.com/pankuprudhviraju1/better-now-playing/releases/latest/download/BetterNowPlaying-macOS-universal.dmg)** · [Release notes and checksum](https://github.com/pankuprudhviraju1/better-now-playing/releases/latest)

The universal disk image includes the app, Brave extension and native helper. It targets macOS 13 or later on Apple silicon and Intel. You need Brave Browser. No Terminal, Xcode or source build is required.

1. Open the downloaded DMG and drag **BetterNowPlaying** to **Applications**.
2. Eject the disk image. Open BetterNowPlaying from Applications. A play circle appears in the menu bar.
3. Follow the one-time Brave setup below.

> **First launch** — This build is ad hoc signed and has not been notarized by Apple. macOS may block it. If you have verified the download and trust its source, see [Apple’s guidance on opening an app](https://support.apple.com/en-us/102445) for the per-app **Open Anyway** option in System Settings → Privacy & Security. Leave Gatekeeper enabled. Managed Macs may restrict this option.

## Connect Brave once

1. Click the play circle in the menu bar. If needed, choose **Set up extension…**, then **Copy Folder Path**.
2. In Brave, go to `brave://extensions/`. Turn on **Developer mode** and click **Load unpacked**.
3. Press **Shift–Command–G**, paste the folder path and press Return. Click **Select**. You can also enter the path directly.

   ```text
   ~/Library/Application Support/BetterNowPlaying/Extension
   ```

4. Confirm that **BetterNowPlaying** is enabled. The extension ID is `fkmmhhpihfmebddgpgfgkjbnjmnolchg`. Repeat the browser step for each additional regular profile.
5. Start a video in Brave. Click the menu bar play circle to control it. If a tab was still loading during installation, refresh that tab once.

### Private windows (optional)

In the same Brave profile, open `brave://extensions/` → **BetterNowPlaying** → **Details** and turn on **Allow in Private**. Return to your video. If you just updated the app, click **Reload** on the extension card first.

Brave keeps this off by default. Its switch also covers Tor windows. While enabled, private YouTube and YouTube Music players appear alongside regular ones with a **Private** label. Anyone viewing the menu bar popup can see their titles and thumbnails. Closing the player or revoking access removes it from the controller. BetterNowPlaying keeps no viewing history.

## YouTube Shorts in Picture in Picture

Play a Short in Brave and open its video in **Picture in Picture** (PiP). Two round buttons appear beside the floating video. **↑** goes to the previous Short and **↓** advances to the next one. You can keep typing in your other app. The arrows move to the left when there is no room on the right, dim when YouTube has no video in that direction and disappear when you leave Shorts PiP.

- Turn the floating controls on or off with **… → Show Shorts Arrows in PiP**. The menu bar player also shows up and down arrows for the selected Short.
- Optionally assign shortcuts under BetterNowPlaying at `brave://extensions/shortcuts`. Choose **Global** if offered to use them outside Brave. No keys are assigned by default.
- **Upgrading** from an earlier version requires reloading BetterNowPlaying at `brave://extensions/` after launching the updated app. Check for extension version **1.1.0**.

## Use the controller

Click the play circle to open or close the popup. You can also dismiss it by clicking anywhere outside it, including the empty space in the menu bar.

| Control | What happens |
| --- | --- |
| Artwork, title or artist | Restores a minimized source window, selects its tab and asks Brave to focus that window. |
| Repeat, at far right | Sets the player’s loop flag. A green repeat-one icon means the flag is on. Click again to clear it. |
| Stack, at far left | Select a tab, or choose **Automatic** to follow the most recently started playing source. Matching titles are distinguished by window and tab IDs. |
| Time bar | Click or drag to seek. VoiceOver offers five-second adjustments. Live streams without a finite duration have no scrub control. |
| Previous and next | Invokes the page’s own available controls. A disabled button means the site has no usable control. |
| More (…) | View **Private Window Setup…**, toggle **Open at Login**, hide the icon, reveal the installed extension or quit. |

Open the app again from Spotlight or Applications to restore a hidden icon. If login approval is requested, review the entry in System Settings → General → Login Items. Login is optional and initially off.

## Scope and privacy

Only top-level HTTPS pages on `www.youtube.com`, `m.youtube.com` and `music.youtube.com` are supported. Private windows require [explicit access](#private-windows-optional). Third-party embeds are excluded. The extension uses native messaging, a reconnect alarm and scripting scoped to the same three sites to attach to already-open pages. It requests no access to browser history, cookies or all websites.

The controller reads media metadata, playback state and a small thumbnail from already decoded pixels. It never requests thumbnail URLs or sends data to a server. A generic tile appears if pixels are unavailable or protected. Metadata is kept in memory. A user gesture in Brave may be necessary before a new video can play. YouTube Music queue repeat and the current HTML media element’s loop setting can be independent.

## Build from source

Developers can use Swift 5.9 or newer and Apple's Command Line Tools or Xcode. Open `Package.swift` in Xcode to edit the project. To install from a checkout, run the following commands and then [connect Brave](#connect-brave-once).

```sh
git clone https://github.com/pankuprudhviraju1/better-now-playing.git
cd better-now-playing
Scripts/install.sh
open "$HOME/Applications/BetterNowPlaying.app"
```

`Scripts/build.sh` builds for the current Mac in `dist/BetterNowPlaying.app`. Use `Scripts/install.sh --built` to install it. `Scripts/package.sh` creates local source and build archives. `Scripts/release.sh` compiles both Mac architectures, verifies the bundled helper, mounts and checks the disk image and creates `dist/SHA256SUMS.txt`. The script uses ad hoc signatures. Developer ID distribution and Apple notarization require a separate signing process.

## Develop and test

```sh
Scripts/build.sh
Scripts/test.sh
# Native popup test on a logged-in Mac.
Scripts/test-popover.sh

# Integration tests run in separate Brave and IPC sessions.
Scripts/integration.sh
Scripts/integration.sh --live
Scripts/integration.sh --private
Scripts/integration.sh --private --live
Scripts/integration.sh --shorts
Scripts/integration.sh --shorts --live
Scripts/integration.sh --shorts --private
```

The test suite uses Node.js 18+ and Swift. Integration checks additionally use FFmpeg and a graphical Mac with Brave. The live run opens a public YouTube video in a muted, temporary profile. See the [testing guide](Docs/Testing.md) for exact scope, limitations and the manual checklist.

## Update or uninstall

**Update a downloaded app** by quitting BetterNowPlaying, replacing the existing app in the same Applications folder and launching it again. Click Reload on the extension at `brave://extensions/` after an update. Keep just one installed copy.

**Uninstall a downloaded app** by turning off **Open at Login**, quitting BetterNowPlaying and removing the extension in each Brave profile. Move BetterNowPlaying from Applications to the Trash. Use Shift–Command–G in Finder to remove these two per-user items if present.

- `~/Library/Application Support/BetterNowPlaying`
- `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.betternowplaying.bridge.json`

Leave other files in NativeMessagingHosts alone. Brave uses the Chrome compatibility directory on macOS.

**Source installations** use `Scripts/install.sh` to update and `Scripts/uninstall.sh` to uninstall. Quit the app first. Turn off **Open at Login** and remove the extension before uninstalling. The installer manages the extension copy, so edit the project’s `Extension/` directory when developing.

[Architecture and protocol](Docs/Architecture.md) · [Troubleshooting](Docs/Troubleshooting.md) · [MIT license](LICENSE)
