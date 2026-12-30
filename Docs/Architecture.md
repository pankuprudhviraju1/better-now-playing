# Architecture

## Process boundaries

```text
Media tab                            Brave profile                    macOS user
HTMLMediaElement ↔ adapter   ↔ MV3 service worker ↔ native host ↔ SwiftUI menu app
                              Tabs and Windows      stdio         Unix socket
```

The browser starts one helper per native port. The app owns the menu item, popover and a Unix socket. It can launch before Brave and stay open across browser restarts. No process polls the tab strip, runs an HTTP server or alters the system Now Playing controller.

## Menu bar artwork and playback state

`PlaybackIndicator` follows the selected session, including a pinned tab. A 16 × 16 local sample of the artwork yields a dominant hue weighted by saturation and brightness. Six Core Animation layers pulse during playback. The motion is illustrative and never uses microphone or system audio. Pausing removes the animations. Reduce Motion uses static bars. An empty library restores the compact lion. Private sessions discard artwork at the indicator boundary and use a glasses symbol with a fixed tint.

## Popup dismissal

The app uses an [AppKit transient popover](https://developer.apple.com/documentation/appkit/nspopover/behavior-swift.enum/transient). AppKit can leave it open during menu interactions. While the popover is visible, `PopoverDismissal` adds [local and global mouse event monitors](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/MonitoringEvents/MonitoringEvents.html) for left, right and other mouse buttons. It compares each press with the popup and button in screen coordinates. A left click on the button follows the usual mouse-up toggle. The handler passes local events through and removes both monitors when the popup closes. It never saves clicks or listens for keyboard events.

## Browser side

- `Extension/player.js` runs in an isolated world. It listens for playback, waiting, seeking, rate, document navigation and player replacement events. A mutation observer reads changes to the reflected `loop` attribute. The only repeat operation sets `HTMLMediaElement.loop`. The browser performs the wrap in the media pipeline, even if a background tab’s JavaScript timers are throttled.
- Metadata comes from site elements, Media Session metadata and the document title. YouTube Music uses its player bar. A bounded canvas operation samples an already loaded cover or frame at 192 × 192. Unreadable or blank images fall back to the app’s local tile. Each successful thumbnail travels separately from time updates.
- The declarative content scripts handle future navigations. At startup the worker queries the manifest’s four URL patterns and attaches the matching adapter to completed, loaded tabs. This also covers reloads after changing private access. An isolated-world guard prevents duplicate listeners. The extension skips child frames, discarded tabs and other origins.
- The [spanning mode](https://developer.chrome.com/docs/extensions/reference/manifest/incognito) worker receives private connections only when the user grants **Allow in Private**. It also [checks that grant](https://developer.chrome.com/docs/extensions/reference/api/extension#method-isAllowedIncognitoAccess) before injecting into existing private tabs. It copies the private flag from Brave’s sender metadata. Both kinds of players share the profile’s in-memory state and local native connection. Closing a tab clears its title and artwork. Revoking access disconnects the old worker and drops its sessions before regular players reconnect.
- `Extension/worker.js` gets tab, window and document IDs from the browser’s port sender. One tab owns one live player port. The worker keys commands by document ID and a random per-track token. The page’s video key stays in the content script. Removing or replacing a tab drops its source. A late disconnect from an older port cannot erase a new owner.
- An active [native messaging connection](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle) keeps the worker alive. Lost native connections retry with backoff. A one-shot alarm survives suspension when no host is available. On worker loss the page ports reconnect and republish. Browser startup creates a fresh native connection.

## Instagram Reels

`Extension/reels.js` listens for route changes because the Instagram feed can be entered without a new document. Only the Reels feed and individual Reel paths enable video detection. The script selects the largest visible player and favors playback in a near tie. Only a trusted button press opens [Document Picture in Picture](https://developer.chrome.com/docs/web-platform/document-picture-in-picture). The PiP canvas displays decoded frames from the active element. Audio stays on the original player. The script never sends a frame, URL, caption or author to the helper. It honors the player’s PiP opt-out and skips encrypted media.

Navigation uses the dedicated previous or next Reel button when available. As a fallback it scrolls the containing vertical feed by the distance to its neighbor or one viewport. When Instagram swaps elements, the new player inherits the mute setting for that step. The PiP document survives the swap. Leaving the route disconnects the port and closes the window. A site layout change can affect navigation, especially on standalone links.

## Shorts and Reels navigation

The YouTube content script checks the Shorts route and uses the browser’s PiP video ahead of any preloaded players. It listens for entry, exit and resize events, and reads the availability of YouTube’s up and down buttons. A Short can reuse the same video element while the feed loads new media. The arrows temporarily disable during this transition. Arrow commands carry a `pipOnly` flag so a delayed click cannot advance a player after PiP has closed. Optional unbound Brave commands follow the same checks.

The controller finds a single floating Short or Reel independently of the pinned menu selection. Two nonactivating AppKit panels host 56-point buttons separated by 16 points. Each targets the owning tab and document. The controller locates the floating window by Brave process ID, window level and PiP dimensions where available. It uses window bounds without capturing screen pixels or reading window titles. If that player is unique but its window is temporarily missing or ambiguous, the panels stay at their last good location briefly and then move to the screen edge. Matching resumes automatically. Multiple eligible PiP players suppress the controls to avoid sending a command to the wrong tab. The panels join other applications’ Spaces without taking focus.

The app uses the viewport size for Reels and accounts for Brave’s native title bar. Across Spaces it can match a floating panel of that size even when macOS marks it offscreen. If Brave retains the previous window, multiple matches are usable only when their bounds coincide. Otherwise the app falls back to the display edge. Only while the arrows are enabled for an active Short or Reel in PiP, the controller checks the matched window’s geometry about every 300 ms while attached, 600 ms during recovery or 50 ms during a mouse press. It stops on exit, tab closure, disconnection or disabling the setting. The extension never polls the tab strip.

## Exact tab routing

A focus command is routed to the original profile’s native connection. The worker verifies the document and token, then calls [tabs.get](https://developer.chrome.com/docs/extensions/reference/api/tabs) for the selected tab’s current window ID. The original window ID is included for context and may be stale after a drag. The worker restores only a minimized window, selects the tab with `tabs.update`, requests focus with [windows.update](https://developer.chrome.com/docs/extensions/reference/api/windows), and verifies the current tab and window. It retries once if the tab moved. It never creates a replacement tab or looks up a title or tab index.

The host announces its browser parent PID. The app verifies the bundle identifier and can cooperate with foreground activation after a successful focus acknowledgement. With multiple running Brave processes it avoids guessing which one to activate. A failed or timed-out request displays an error.

## Local protocol

The [Chromium Native Messaging protocol](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging) prefixes UTF-8 JSON with a native-endian UInt32 byte count. The Unix stream uses identical framing. Both Swift endpoints reject empty and oversized frames and handle short reads, partial writes and EOF. The local cap is 256 KiB per frame. Every message uses `v: 1`.

| Direction | Kind | Meaning |
| --- | --- | --- |
| Host → app | `browser` | Local parent PID for activation assistance |
| App → worker | `sync` | Request a new handshake and current snapshots |
| Worker → app | `hello` | Ready, including when no media exists |
| Worker → app | `update` | Current media ID, tab/window IDs, optional incognito, Shorts, Reel and PiP flags, PiP dimensions, title, artist, service, transport capabilities, loop state, timing, rate and activity |
| Worker → app | `artwork` | Matching media ID and base64 JPEG, below 128,000 characters |
| Worker → app | `remove` | Invalidate just this media ID |
| App → worker | `command` | Request UUID, action, media ID, tab ID, window ID, optional numeric value and optional PiP restriction |
| Worker → app | `result` | Matching request UUID with optional human-readable error |

Actions are `play`, `pause`, `previous`, `next`, `seek` (seconds), `loop` (0 or 1), and `focus`. Explicit loop values make retries idempotent. Page updates determine displayed state. Commands expire in the UI after five seconds.

`Sources/Shared/Playback.swift` scopes sessions to connection UUIDs. Automatic selection prefers playing sources, then recency. Manual selection can follow a track change within a tab. The Swift timeline interpolates progress from monotonic uptime only while visible and advancing. Playback events correct it immediately, with occasional time updates during playback.

`Sources/Controller/BridgeServer.swift` keeps socket work off the UI thread. The user-private socket directory has mode 0700. Both sides compare the peer UID and executable path against the expected sibling inside the bundle. These checks assume a trusted macOS account. An attacker able to replace the app itself is outside this trust boundary. Socket loss removes only that client’s sessions. While the app is closed the helper discards incoming frames and backs off to a four-second reconnect interval. It exits on browser EOF. A new app asks for state again, including artwork.

## Brave registration

The disk image contains a self-contained app. On launch, `Sources/Shared/BraveSetup.swift` compares the bundled extension files with the managed per-user copy and repairs missing or changed files. The extension path stays stable between app updates. The app uses the existing host template to register the absolute helper path in the current bundle. It refuses an unmanaged extension directory or a conflicting host manifest. A copy launched from a read-only volume prompts the user to move the app first.

LionPlay keeps the original bundle ID (`org.betternowplaying.app`), native host name, extension key and socket directory. This preserves preferences and the browser pairing, and keeps two installed versions from listening at once. Fresh installs use `LionPlay/Extension` under Application Support. A managed `BetterNowPlaying/.installed` marker lets an upgrade refresh the extension in its original directory, which Brave has already registered.

Both the app and the source installer use the following per-user manifest path.

```text
~/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.betternowplaying.bridge.json
```

This is intentional. [Brave’s macOS startup code](https://github.com/brave/brave-core/blob/master/app/brave_main_delegate.cc) points native host lookup at Chrome’s compatibility directory. On the development Mac, Brave 159.1.101.63 failed to find a test host registered only below BraveSoftware or a temporary user data directory. Registration in the location above passed the native handshake by itself. Chrome does not need to be running.

The JSON points to `Contents/Helpers/LionPlayHost` inside the installed app, normally in `/Applications` for the disk image and `~/Applications` for source installs. Only `chrome-extension://fkmmhhpihfmebddgpgfgkjbnjmnolchg/` is allowed. The executable checks the same origin. The public [manifest key](https://developer.chrome.com/docs/extensions/reference/manifest/key) stabilizes the unpacked extension ID. No private key ships. A store release with a different key needs a coordinated origin change in the host, manifest and tests.

To add another Chromium browser, configure its host registration path, bundle ID and activation logic. Keep connection-scoped routing. For another media provider, extend the restricted origin list and implement a player adapter with metadata, identity and control mappings. The Swift transport can remain unchanged.
