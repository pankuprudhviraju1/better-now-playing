# Verification and manual checklist

## Reproduce the tests

Run these commands from the project root. The first two need a Swift toolchain, macOS and Node.js 18 or newer. The popover test needs a logged-in Mac desktop. The Brave integration tests also require Brave Browser in /Applications, FFmpeg with libvpx, and a logged-in desktop. Leave focus alone during the window checks. The tests briefly bring their own windows forward.

```sh
Scripts/test.sh
Scripts/build.sh
Scripts/test-popover.sh
Scripts/integration.sh
Scripts/integration.sh --live
Scripts/integration.sh --private
Scripts/integration.sh --private --live
Scripts/integration.sh --shorts
Scripts/integration.sh --shorts --live
Scripts/integration.sh --shorts --private
Scripts/integration.sh --shorts --private --live
Scripts/integration.sh --reels
Scripts/integration.sh --reels --private
```

**Local checks.** `Scripts/test.sh` runs the Swift package’s CoreChecks executable and Node’s built-in test runner. The Swift checks exercise session selection, time extrapolation, ID scoping, dropped connections, framing, UTF-8 byte counts and truncated or oversized input. The installer checks cover a new profile, an upgrade from BetterNowPlaying, relocation and conflicts with unmanaged files. The browser tests verify the extension ID, host name and icon dimensions. The worker checks use simulated browser APIs to exercise tab moves, stale commands, activation order, origin filtering, native retries, snapshot replay and initial attachment. The 100-tab case simulates 20 windows with identical titles. The Swift checks run without XCTest so Command Line Tools alone suffice.

**Menu bar.** The test app uses the same status button as LionPlay. It checks the hue from a red sample, the animated or reduced-motion waveform, six stationary dots when paused, artwork delivery, and private thumbnail suppression. It renders both states under `.build/Integration/indicator-*.png`.

**Native popup.** `Scripts/test-popover.sh` opens a small AppKit window with a real popover and disables AppKit’s built-in dismissal for the test. It sends synthetic mouse events inside its own process. This checks window and screen coordinates, left and secondary presses in the menu bar area, click delivery, the icon toggle and monitor removal. The automated test cannot verify system-wide delivery from the empty menu bar. The manual check below covers that interaction.

**Browser integration.** The harness compiles the production Swift model, transport, host, server and views with a separate test socket. A small test-only AppKit entry point accepts commands over pipes and inspects state. The test uses a disposable Brave profile, an extension copy with a unique native host name, and a temporary matching registration in the user’s Chrome compatibility directory. It connects through a DevTools pipe to the new process only. Neither the test controller nor the DevTools interface ships in the app. The test removes its profile and registration on normal exit.

The default run serves silent, locally generated WebM fixtures through request interception. Real Brave decodes the videos, runs the extension, launches the host, switches tabs, restores a minimized window and changes focus. The site markup is synthetic. This lets the test exercise YouTube and YouTube Music selectors without requiring an account or live content.

**Private windows.** The `--private` run opens a private window in the disposable profile. It enables Developer mode there for the unpacked test extension. It checks that the player stays hidden before opt-in, then uses Brave’s **Allow in Private** switch. The test exercises discovery without a video reload, the private flag, playback commands, tab focus, revocation, re-enabling and closure. With local fixtures it also verifies the regular player stays independent and checks a new private YouTube Music player. Add `--live` for the public YouTube video in a private window.

**Shorts PiP.** With `--shorts`, the test enters Brave video Picture in Picture, puts another tab in front (another application for the live test) and sends presses through the two native buttons using AppKit’s `performClick`. It checks the feed URL and media identity, playing state, PiP window ID, absence of PiP exits, unchanged foreground process and cleanup. The local fixture also checks regular PiP, reopening PiP and closing the Shorts tab. It temporarily withholds window coordinates, verifies the fallback buttons and watches them reattach. macOS can assign a new native window number during recovery. The test verifies that the browser stays on the same video element and reports zero PiP exits through recovery. The native window must then stay the same across both arrow presses. Add `--private` to use a temporary private window. Add `--live` to start from a public Veritasium Short in the muted disposable profile. The second Short is chosen by YouTube. The controller renders just the arrows to `.build/Integration/arrows.png`. Layout assertions cover both screen edges and simulated secondary display coordinates.

**Instagram Reels PiP.** The `--reels` test serves a simulated feed through request interception. It starts on a non-Reel path to check isolation, then changes routes in the same document. Brave clicks the on-video PiP button. AppKit presses both arrows with another application in front. Down uses a dedicated Reel button and Up exercises the scroll fallback. The feed preloads the second video, discards the first and creates a replacement on the return trip. The test checks each player’s time, the PiP canvas dimensions for two different aspect ratios, the native window ID, focus, pause and play, unavailable directions, closing and reopening PiP and cleanup on leaving Reels. Add `--private` for the temporary private profile.

The signed-out live Reels feed required login. These tests verify the browser and Mac integration against controlled media. Confirm Instagram’s current layout, sound, scrolling and background playback with a signed-in feed separately.

**Live YouTube.** The optional `--live` run opens the public video “Me at the zoo” with browser audio muted. It starts playback with an initial browser gesture, sends commands through the native model, and reads the actual video state. The other tabs are blank. The run can fail because of connectivity, consent screens, ads or regional restrictions. It does not sign in or change an existing profile.

The standard and private playback tests render both SwiftUI appearances under `.build/Integration/popup-light.png` and `popup-dark.png`. These are test outputs. Inspect their layout visually. Close a remaining test browser only if you interrupted the run. Remove only leftover native manifest files matching `org.betternowplaying.bridge.test<PID>.json` after confirming that they reference this project’s test helper.

## Coverage on the development Mac

Tested with macOS 27.3 on Apple Silicon, Swift 6.4.4, Brave 159.1.101.63 and Node 22.18.0.

| Environment | Verified |
| --- | --- |
| Menu bar | Artwork tint, six dots on pause, playback animation, private thumbnail protection, button click target and idle icon |
| Automated local checks | 54 Swift checks, 16 browser tests including the 100-tab simulation, and 8 native popup checks |
| Real Brave with test pages | Three media tabs across two windows, switching tracks within a tab, play/pause, seeking, loop, transport button dispatch, thumbnail, minimized playback wrap, exact-window focus from another application, closing the active tab, reconnecting after native controller and browser restarts, forced service worker shutdown and recovery, and Music player bar controls |
| Real Brave with a live YouTube video | Title, channel, duration, local frame, playback, seeking both ways, loop on/off, page-side loop changes, wrap while minimized and exact foreground tab selection |
| Reels in Brave Document PiP | Local feed with player replacement, same window and two native arrows |
| Shorts in Brave video PiP | Local fixture and live feed, both directions, same native PiP window, foreground process unchanged, disabled and hidden states and native button rendering |
| Private Brave windows | Both local fixtures and a live YouTube video passed the private access and playback checks above. The Music player used a fixture. |
| Installed app and extension (prior releases) | Connection, empty state, detection of two already-open YouTube players, visible loop status, playback wrapping to the start, metadata changing between videos, and selecting the playing tab by clicking the media row |
| Packaging | Bundle and mounted-image signature verification, fresh installs and upgrades in temporary home directories, a conflicting host registration, and per-user installation |
| Appearance | Light and dark native view renders inspected. Installed popover checked in dark mode. |

Two private Shorts fixture runs changed native window number while the test simulated loss and recovery of window geometry. The original PiP video stayed active. Regular and private live YouTube Shorts switched both ways in the same PiP window.

Live YouTube Music, actual 100-tab stress, login after a full logout, and every possible macOS Spaces or full-screen configuration remain manual checks. A local fixture cannot validate the current YouTube Music site or its queue behavior.

## Disk image checks

`Scripts/release.sh` compiles the app and native helper for arm64 and x86_64. It checks each slice, verifies the bundle signature before and after mounting the DMG, then copies the mounted app into an isolated temporary directory and runs the registration code with a temporary Application Support directory. The tests check the absolute helper path, extension files, origin allowlist, repeat launch, missing-file recovery, relocation and conflicts. The script verifies the SHA-256 checksum in `dist/`.

The current DMG was built on Apple silicon. The Intel slice was verified structurally. Runtime testing on an Intel Mac and first launch of a quarantined download on a separate Mac remain manual checks.

## Manual release checklist

- [ ] Upgrade an existing BetterNowPlaying profile. Confirm the same extension ID and private access setting after reloading, one lion icon, and one running native helper.
- [ ] On a clean Mac, download the DMG in a browser. Drag the app to Applications, eject the image and launch the copied app. Check the setup panel without any developer tools installed.
- [ ] Follow **Copy Folder Path** and **Load unpacked** in Brave. Confirm playback after closing the disk image and restarting the app.
- [ ] Repeat on Intel and Apple silicon, and on the oldest supported macOS version.

- [ ] Launch the app with Brave quit. Verify the offline message and **Open Brave**.
- [ ] Disable only LionPlay at `brave://extensions/`. Check setup guidance, then enable it again. Confirm the empty state with no media tabs.
- [ ] Start a YouTube video. Check the title, channel, thumbnail, elapsed time and remaining time. Pause and play from both the popup and the page.
- [ ] Test a private video with **Allow in Private** off, then on. Confirm the **Private** label in both the popup and stack menu. Close the window or revoke access and check that the private player disappears and a regular player remains usable.
- [ ] Turn on Repeat and verify the green repeat-one icon. Seek near the end and minimize Brave. Check that the same video restarts without reloading. Turn repeat off, then change YouTube’s own Loop setting and check the icon.
- [ ] Seek forward and backward by clicking and dragging. Verify synchronization with page-side seeking and speed changes. Check a paused seek and playback after buffering.
- [ ] Navigate to a different video in the same tab. Check for a new title and artwork. Try both directions on a multi-item playlist.
- [ ] Start a track on music.youtube.com. Check the title, artist, controls, loop and track transitions. Compare queue repeat with the actual media element’s repeat setting.
- [ ] Play two videos simultaneously in different tabs, then put one in another window. Verify automatic choice, manual selection and returning to Automatic.
- [ ] Put the desired player behind another tab, minimize its window, activate a non-browser app, and click the popup artwork. Verify the exact window and tab, without a new tab. Repeat with the title and artist. Move the tab and retest.
- [ ] Repeat with many windows and duplicate titles. Test full-screen and multi-Space arrangements if used.
- [ ] Close the selected player and then the last player. Confirm fallback or empty state. Restart Brave and the app separately. Check that stale IDs do not control unrelated tabs.
- [ ] Open the popup and click empty space in the menu bar. Reopen it and repeat with the desktop, another app, a different menu bar item and the player icon itself. Check for a single dismissal each time. Verify the seek bar, repeat button, source menu and settings still work. Repeat on a second display if available.
- [ ] Open a Short in Brave video PiP, place a text cursor in another app, and press **↓** and **↑**. Verify typing continues in the same app, both 10-second controls still work and the same PiP window stays open. Drag PiP between screen edges and displays, resize it and test in full screen.
- [ ] In a signed-in Brave profile, open the Instagram Reels feed. Click PiP, switch to another application, press ↓ then ↑ and check the video, sound, playback, mute and focus. Navigate away and confirm the controls disappear.
- [ ] Toggle **Show Shorts & Reels Arrows in PiP**. Assign shortcuts if desired, check them while another application is active and verify they leave regular videos alone.
- [ ] Change macOS appearance between light and dark. Check long titles, high contrast, reduced motion, repeated popup opening, keyboard focus and VoiceOver controls.
- [ ] Hide the icon, then reopen the running app from Spotlight to restore it. Test Open at Login across a logout and restore the original preference.
- [ ] Check idle usage with the popup closed in Activity Monitor. Verify uninstall using a separate test account if needed.
