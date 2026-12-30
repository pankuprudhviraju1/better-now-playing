<p align="center">
  <img src="Docs/LionPlay.png" width="136" height="136" alt="LionPlay icon">
</p>
<h1 align="center">LionPlay</h1>
<p align="center">
  Control YouTube, YouTube Music and Instagram Reels in Brave from the macOS menu bar.<br>
  <a href="https://github.com/pankuprudhviraju1/lionplay/releases/latest/download/LionPlay-macOS-universal.dmg"><strong>Download LionPlay for Mac</strong></a> · <a href="https://github.com/pankuprudhviraju1/lionplay/releases/latest">Release notes and checksum</a>
</p>

Loop a video, switch Shorts or Reels in Picture in Picture, or click the artwork to return to the exact tab that’s playing. LionPlay finds it even if you moved the tab to another window. Playback controls and metadata stay on your Mac.

### What the menu bar shows

<img src="Docs/Playback.png" width="276" alt="LionPlay while playing on the left, with animated bars, and while paused on the right, with six dots">

| State | LionPlay |
| --- | --- |
| Playing | Thumbnail and six animated bars tinted from the artwork |
| Paused | Same thumbnail with six still dots |
| Private | Glasses instead of a thumbnail, with the same bars or dots |
| No player | Compact lion icon |

Click the indicator to open the player. To keep the lion icon at all times, turn off **… → Show Artwork & Waveform**. The bars indicate playback without listening to your audio. **Reduce Motion** keeps the bars still.

## Install on macOS

The universal disk image includes the app, Brave extension and native helper. It targets macOS 13 or later on Apple silicon and Intel. You need Brave Browser. No Terminal, Xcode or source build is required.

1. Open the downloaded DMG and drag **LionPlay** to **Applications**.
2. Eject the disk image. Open LionPlay from Applications. A lion icon appears in the menu bar.
3. Follow the one-time Brave setup below.

> **First launch** — This build is ad hoc signed and has not been notarized by Apple. macOS may block it. If you have verified the download and trust its source, see [Apple’s guidance on opening an app](https://support.apple.com/en-us/102445) for the per-app **Open Anyway** option in System Settings → Privacy & Security. Leave Gatekeeper enabled. Managed Macs may restrict this option.

**Updating LionPlay?** Quit the app, replace it in the same folder and open it. Go to `brave://extensions/`, click **Reload** on LionPlay and confirm version **1.4.0**. Review the new access to `www.instagram.com` and enable the extension if Brave asks. Refresh an existing Reels tab once if needed.

### Upgrading from BetterNowPlaying

Quit BetterNowPlaying before opening LionPlay. Move the old app out of Applications and keep your existing Brave extension installed. In `brave://extensions/`, click **Reload** on the BetterNowPlaying card. It should now read **LionPlay 1.4.0**. Your shortcuts and **Allow in Private** choice stay with the same extension. Check **Open at Login** if you used it before.

LionPlay keeps the existing `~/Library/Application Support/BetterNowPlaying/Extension` folder for upgrades. Use **Copy Folder Path** if you need to connect another profile.

## Connect Brave once

1. Click the lion icon in the menu bar. If needed, choose **Set up extension…**, then **Copy Folder Path**.
2. In Brave, go to `brave://extensions/`. Turn on **Developer mode** and click **Load unpacked**.
3. Press **Shift–Command–G**, paste the folder path and press Return. Click **Select**. You can also enter the path directly.

   ```text
   ~/Library/Application Support/LionPlay/Extension
   ```

4. Confirm that **LionPlay** is enabled. The extension ID is `fkmmhhpihfmebddgpgfgkjbnjmnolchg`. Repeat the browser step for each additional regular profile.
5. Start a video in Brave. Click the thumbnail and bars in the menu bar to control it. If a tab was still loading during installation, refresh that tab once.

### Private windows (optional)

In the same Brave profile, open `brave://extensions/` → **LionPlay** → **Details** and turn on **Allow in Private**. Return to your video. If you just updated the app, click **Reload** on the extension card first.

Brave keeps this off by default. Its switch also covers Tor windows. While enabled, private YouTube, YouTube Music and Reels players appear alongside regular ones with a **Private** label. Anyone viewing the menu bar popup can see their titles and thumbnails. Closing the player or revoking access removes it from the controller. LionPlay keeps no viewing history.

## Instagram Reels in Picture in Picture (beta)

1. Open the [Reels feed](https://www.instagram.com/reels/) in Brave and start a Reel.
2. Click **PiP** near the upper-left corner of the video. Keep the Instagram tab open.
3. Use **↓** for the next Reel and **↑** to go back. Move the pointer over the floating video for play, pause and sound controls. Click the video to toggle playback.

The same floating window follows the visible player as you scroll. A standalone Reel may have no neighbors. Use the full feed to switch videos. Leaving Reels or closing its tab ends PiP. LionPlay uses a generic Reel label and tile in the menu bar. The feature requires Brave’s Document Picture in Picture support. Instagram’s layout, background playback restrictions and login requirements can affect it.

## YouTube Shorts in Picture in Picture

Play a Short in Brave and open its video in **Picture in Picture** (PiP). Two round buttons appear beside the floating video. **↑** goes to the previous Short and **↓** advances to the next one. You can keep typing in your other app. The arrows move to the left when there is no room on the right, dim when YouTube has no video in that direction and disappear when you leave Shorts PiP. If the browser window position becomes unavailable, look halfway down the right edge of the display. The arrows reattach automatically.

- Turn the floating controls on or off with **… → Show Shorts & Reels Arrows in PiP**. The menu bar player also shows up and down arrows for the selected Short or Reel.
- Optionally assign shortcuts under LionPlay at `brave://extensions/shortcuts`. Choose **Global** if offered to use them outside Brave. No keys are assigned by default.

## Use the controller

Click the playback indicator or lion icon to open or close the popup. You can also dismiss it by clicking anywhere outside it, including the empty space in the menu bar.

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

LionPlay has access to top-level HTTPS pages on `www.youtube.com`, `m.youtube.com`, `music.youtube.com` and `www.instagram.com`. Instagram can open Reels without a page reload, so the extension checks the current path on that host. It handles playback only on Reel routes. The PiP window draws from the existing video. No Instagram captions, usernames, media URLs or frames are sent to the Mac helper. Private windows require [explicit access](#private-windows-optional). Third-party embeds are excluded. The extension uses native messaging, a reconnect alarm and scripting scoped to the same four hosts to attach to already-open pages. It requests no access to browser history, cookies or all websites.

For YouTube, the controller reads media metadata, playback state and a small thumbnail from already decoded pixels. It never requests thumbnail URLs or sends data to a server. A generic tile appears if pixels are unavailable or protected. Metadata is kept in memory. A user gesture in Brave may be necessary before a new video can play. YouTube Music queue repeat and the current HTML media element’s loop setting can be independent.

## Build from source

Developers can use Swift 5.9 or newer and Apple's Command Line Tools or Xcode. Open `Package.swift` in Xcode to edit the project. To install from a checkout, run the following commands and then [connect Brave](#connect-brave-once).

```sh
git clone https://github.com/pankuprudhviraju1/lionplay.git
cd lionplay
Scripts/install.sh
open "$HOME/Applications/LionPlay.app"
```

`Scripts/build.sh` builds for the current Mac in `dist/LionPlay.app`. Use `Scripts/install.sh --built` to install it. `Scripts/package.sh` creates local source and build archives. `Scripts/release.sh` compiles both Mac architectures, verifies the bundled helper, mounts and checks the disk image and creates `dist/SHA256SUMS.txt`. The script uses ad hoc signatures. Developer ID distribution and Apple notarization require a separate signing process.

To regenerate the extension icons and README artwork from `Resources/LionMark.png`, run `swift Scripts/Icon.swift "$PWD/.build/AppIcon.iconset" --export-brand`. The build generates the macOS icon and menu bar template automatically.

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
Scripts/integration.sh --reels
Scripts/integration.sh --reels --private
```

The test suite uses Node.js 18+ and Swift. Integration checks additionally use FFmpeg and a graphical Mac with Brave. The live run opens a public YouTube video in a muted, temporary profile. See the [testing guide](Docs/Testing.md) for exact scope, limitations and the manual checklist.

## Update or uninstall

**Update a downloaded app** by quitting LionPlay, replacing the existing app in the same Applications folder and launching it again. Reload the extension at `brave://extensions/` when its version changes. Keep just one installed copy.

**Uninstall a downloaded app** by turning off **Open at Login**, quitting LionPlay and removing the extension in each Brave profile. Move LionPlay from Applications to the Trash. Use Shift–Command–G in Finder to remove these two per-user items if present.

- `~/Library/Application Support/LionPlay` (or `~/Library/Application Support/BetterNowPlaying` if you upgraded)
- `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.betternowplaying.bridge.json`

Leave other files in NativeMessagingHosts alone. Brave uses the Chrome compatibility directory on macOS.

**Source installations** use `Scripts/install.sh` to update and `Scripts/uninstall.sh` to uninstall. Quit the app first. Turn off **Open at Login** and remove the extension before uninstalling. The installer manages the extension copy, so edit the project’s `Extension/` directory when developing.

[Architecture and protocol](Docs/Architecture.md) · [Troubleshooting](Docs/Troubleshooting.md) · [MIT license](LICENSE)
