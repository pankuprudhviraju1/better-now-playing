# Troubleshooting

## Installing the download

Open the DMG and drag the app into Applications. Eject the disk image and launch the installed app. If macOS says the developer cannot be verified, review the [release notes](https://github.com/pankuprudhviraju1/lionplay/releases/latest) and [Apple’s guidance](https://support.apple.com/en-us/102445). Approval can be restricted by an administrator. Keep macOS security protections enabled. If macOS reports damage, malware or a revoked signature, stop and discard the download.

If the app cannot prepare Brave support, check that your account can write to its Application Support directory. Back up any unrelated files before resolving a conflict in the extension folder or native host registration. Quit other copies of the app. Reopen the installed app and reload the extension in Brave.

## Brave still shows BetterNowPlaying

Quit the old app and open LionPlay. On `brave://extensions/`, enable **Developer mode** and click **Reload** on the old card. The same card should now show the lion and the name LionPlay. Leave the existing extension installed to preserve its settings. If you need to load it again, use **Copy Folder Path** in the app. Upgrades retain the old folder name.

## The lion icon is missing

With a player open, look for the dark capsule with artwork and six bars or dots. Click it and turn off **… → Show Artwork & Waveform** to keep the compact lion. Apple’s **Live Activities → Now Playing** setting is separate. In **System Settings → Menu Bar → Menu Bar Controls**, check that **LionPlay** is enabled.

Open LionPlay from Applications or Spotlight. The source installer uses `~/Applications`. The app lives in the menu bar, so it has no Dock window. Opening a running copy again restores an icon hidden in the app’s settings. If the menu bar is crowded, make room beside the camera housing or check the macOS menu bar settings.

## The popup says “Brave is offline” or “Connect Brave”

1. Launch stable Brave Browser. Open `brave://extensions/` in the same profile as the video and make sure LionPlay is enabled. Use **Load unpacked** with the installed `Extension` directory if the card is absent.
2. Confirm that the ID is `fkmmhhpihfmebddgpgfgkjbnjmnolchg`. A different ID cannot use the registered host. Keep the public key from the repository’s manifest when developing locally.
3. Run the following checks. The first command should print the absolute path to the helper inside the installed bundle. The next two commands should exit successfully.

   ```sh
   manifest="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.betternowplaying.bridge.json"
   plutil -extract path raw "$manifest"
   test -x "$(plutil -extract path raw "$manifest")"
   helper="$(plutil -extract path raw "$manifest")"
   codesign --verify --deep --strict "${helper%/Contents/Helpers/LionPlayHost}"
   ```

4. If a file is missing, quit the app, launch the installed copy to restore it, then reload only LionPlay in Brave. Allow a few seconds for the connection. The extension has a longer retry delay after repeated failures.
5. For technical diagnostics, open the extension’s service worker inspector from its card and inspect `connectionError`. A missing host points to the registration or executable path. A forbidden host points to an ID mismatch or managed policy. The host expects framed data on stdin, so launching it manually without the correct extension origin will fail.

Brave for macOS uses a [Chrome compatibility path](https://github.com/brave/brave-core/blob/master/app/brave_main_delegate.cc). The app does not require a running copy of Chrome. If your Mac is managed, follow the organization’s extension policy. No security settings need to be disabled.

## The popup says “Nothing playing”

The connection is working. Start a video in a regular Brave tab on www.youtube.com, music.youtube.com or www.instagram.com/reels/. Allow the extension access to the corresponding site. Wait for the actual player to load after ads. If the page was discarded, still loading or had site access withheld during installation, visit it and refresh once. The controller ignores third-party embeds.

## Private videos are missing

1. Open `brave://extensions/` in the regular window for the same profile. If you updated the Mac app, launch it and click **Reload** on LionPlay. Verify the extension shows version 1.2.0 or newer.
2. Select **Details** → **Allow in Private**. This is optional and is off by default. Brave’s switch also covers Tor windows. Titles and thumbnails will be visible in the macOS popup while open.
3. Return to the private player. If a different video is pinned, open the stack menu and pick the **Private** entry or **Automatic**. If the player still does not appear, reload just the extension with Developer mode on. Refresh a missing video tab only if needed.

To stop showing private players, turn off **Allow in Private**. LionPlay does not save a history of closed players.

## Instagram Reels (beta)

Check that LionPlay and its Brave extension are both at least 1.4.0. After an upgrade, launch the new app, reload the extension, review the Instagram permission and open [Reels](https://www.instagram.com/reels/) in Brave. Sign in if Instagram asks. Use the **PiP** button on the video itself. If you opened a Reel from a message, try the full feed. A single post may have no adjacent videos.

If the floating video pauses, move the pointer over it and press **Play**. If the site suspends playback, start the Reel in its original tab. Closing or reloading that tab ends PiP. The button requires Document Picture in Picture and an eligible video. A site layout change can affect whether LionPlay recognizes the scrolling feed.

## Shorts arrows are missing

Start a video at `www.youtube.com/shorts/…` in Brave’s **Picture in Picture** window. Check **… → Show Shorts & Reels Arrows in PiP** and the extension version at `brave://extensions/`. In a private window, also check **Allow in Private**.

If macOS stops reporting the PiP window position, look for the two buttons halfway down the right edge of the display. They reattach when LionPlay locates the window.

A dim arrow indicates YouTube has no available action in that direction. For instance, the first Short can have no previous video. Close competing PiP windows if the controller cannot identify the source. If the browser or site changes its player implementation, check the menu bar player and re-enter video PiP. Shortcuts are optional and require manual assignment at `brave://extensions/shortcuts`.

## The wrong source is displayed

The stack menu lists open players, including paused ones. Choose the desired entry to pin it. The two numbers are window ID and tab ID, which distinguish identical titles. Choose **Automatic** to follow the most recently started player again. A browser restart creates new IDs and clears pins. A closed tab will never be reopened to satisfy a stale click.

## A command does nothing

- Start playback once on the site if Brave is blocking autoplay. A new tab may require a user gesture even when other tabs are already playing.
- Previous and Next depend on enabled controls in the website’s player. Try a normal playlist with more than one item. A site update may change button selectors.
- Live broadcasts without a finite duration cannot be scrubbed. YouTube can also restrict seeking during ads or buffering.
- Repeat controls the current HTML media element. A playlist or YouTube Music’s queue repeat setting may behave independently. If a new track replaces the element, check the green icon again.
- If the tab closed, was discarded or navigated while the popup was open, choose the new source. If the connection stopped responding, reload the extension and reopen the menu app.

## Artwork is a generic tile

A readable video frame or cover must already be available in the tab. Protected streams, cross-origin images, audio-only tracks and dark opening frames may prevent a usable capture. The extension never downloads a substitute. This does not prevent playback control.

## Login or startup issues

Use the installed bundle. macOS can require approval in System Settings → General → Login Items. When moving the app or changing its signature, disable login before updating and re-enable it afterward. If a second app copy is running, quit the extra copy and reopen the installed one. For a fresh build, confirm that `xcode-select -p` and `swift --version` work before running the installer.
