# BetterNowPlaying

A native macOS menu bar controller for YouTube and YouTube Music in Brave. Click **Repeat** to loop the current video. Click the artwork, title or artist to restore its window and select its original tab, even after moving the tab.

The app uses SwiftUI, AppKit and a Manifest V3 extension. All controller traffic stays on the Mac. There are no service accounts, dependencies to install at runtime, background daemons or external media services.

## Install from source

Use macOS 13 or newer, a recent stable Brave Browser and Swift 5.9 or newer. The build uses Apple's Command Line Tools or Xcode, including `swift`, `iconutil`, `plutil` and `codesign`. Open `Package.swift` in Xcode to edit the project. The packaging script creates the bundle used at runtime.

1. Clone the project in Terminal and run the per-user installer. If you already have the source, open its directory and start with `Scripts/install.sh`.

   ```sh
   git clone https://github.com/pankuprudhviraju1/better-now-playing.git
   cd better-now-playing
   Scripts/install.sh
   open "$HOME/Applications/BetterNowPlaying.app"
   ```

2. Open `brave://extensions/` in the profile you use for playback. Enable **Developer mode** and choose **Load unpacked**.
3. Press **Shift–Command–G** in the folder picker, paste the following path and press Return. Click **Select**.

   ```text
   ~/Library/Application Support/BetterNowPlaying/Extension
   ```

4. Confirm that **BetterNowPlaying** is on. Its extension ID should be `fkmmhhpihfmebddgpgfgkjbnjmnolchg`. Repeat the browser step for additional regular profiles if needed.
5. Start a video in Brave. Click the filled play circle in the macOS menu bar. Already loaded YouTube pages are picked up at installation when Brave permits site access. If a tab was still loading, refresh it once.

For a local build without installation, run `Scripts/build.sh`. The result is `dist/BetterNowPlaying.app`. Run `Scripts/install.sh --built` to install that build and register its native host. `Scripts/package.sh` creates a source archive and a local macOS archive with the app bundle in `dist/`. Local builds use an ad hoc signature. Rebuild from reviewed source on another Mac. Public binary releases need Developer ID signing and notarization.

## Use the controller

| Control | What happens |
| --- | --- |
| Artwork, title or artist | Restores a minimized source window, selects its tab and asks Brave to focus that window. |
| Repeat, at far right | Sets the player’s loop flag. A green repeat-one icon means the flag is on. Click again to clear it. |
| Stack, at far left | Select a tab, or choose **Automatic** to follow the most recently started playing source. Matching titles are distinguished by window and tab IDs. |
| Time bar | Click or drag to seek. VoiceOver offers five-second adjustments. Live streams without a finite duration have no scrub control. |
| Previous and next | Invokes the page’s own available controls. A disabled button means the site has no usable control. |
| More (…) | Toggle **Open at Login**, hide the icon, reveal the installed extension or quit. |

Open the app again from Spotlight or Applications to restore a hidden icon. If login approval is requested, review the entry in System Settings → General → Login Items. Login is optional and initially off.

## Scope and privacy

Only top-level HTTPS pages on `www.youtube.com`, `m.youtube.com` and `music.youtube.com` are supported. Private windows and third-party embeds are excluded. The extension uses native messaging, a reconnect alarm and scripting scoped to the same three sites to attach to already-open pages. It requests no access to browser history, cookies or all websites.

The controller reads media metadata, playback state and a small thumbnail from already decoded pixels. It never requests thumbnail URLs or sends data to a server. A generic tile appears if pixels are unavailable or protected. Metadata is kept in memory. A user gesture in Brave may be necessary before a new video can play. YouTube Music queue repeat and the current HTML media element’s loop setting can be independent.

## Develop and test

```sh
Scripts/build.sh
Scripts/test.sh
# Integration tests run in separate Brave and IPC sessions.
Scripts/integration.sh
Scripts/integration.sh --live
```

The test suite uses Node.js 18+ and Swift. Integration checks additionally use FFmpeg and a graphical Mac with Brave. The live run opens a public YouTube video in a muted, temporary profile. See the [testing guide](Docs/Testing.md) for exact scope, limitations and the manual checklist.

## Update or uninstall

For updates, quit the menu app, run `Scripts/install.sh` again and reopen the installed app. Click the refresh arrow on BetterNowPlaying at `brave://extensions/`. The installed extension directory is managed by the script, so make changes in the project’s `Extension/` directory.

To uninstall, turn off **Open at Login**, quit BetterNowPlaying, remove its extension from each Brave profile, then run `Scripts/uninstall.sh`. The script removes the installed app, its matching manifest, the managed extension copy and the icon preference. It leaves your source tree and other browser settings alone. Developer mode can be turned off if you no longer use any unpacked extensions.

[Architecture and protocol](Docs/Architecture.md) · [Troubleshooting](Docs/Troubleshooting.md) · [MIT license](LICENSE)
