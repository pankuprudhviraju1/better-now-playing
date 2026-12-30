import ServiceManagement
import AppKit
import Shared
import SwiftUI

struct PlayerView: View {
    @ObservedObject var model: PlayerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var hovering = false
    @ViewState private var privateSetup = false
    @ViewState private var confirmHide = false
    @ViewState private var copiedPath = false
    private var selected: Session? { model.library.selected }

    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 6) {
                if let session = selected {
                    Image(systemName: session.media.isReel ? "film" : session.media.music ? "music.note" : "play.rectangle.fill")
                    Text(session.media.sourceName)
                    Text("·").foregroundStyle(.tertiary)
                    Text("Brave")
                    if session.media.isPrivate {
                        Label("Private", systemImage: "eyeglasses")
                    }
                } else {
                    if let logo = NSImage(named: "LionTemplate") {
                        Image(nsImage: logo).renderingMode(.template).resizable().frame(width: 17, height: 17)
                    }
                    Text("LionPlay")
                }
                Spacer()
                settings
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            if let session = selected {
                details(session)
                Scrubber(session: session, visible: model.visible) { value in
                    model.send(.seek, session: session, value: value)
                }.id(session.id)
                controls(session)
            } else {
                status
            }
            if let notice = model.notice {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 19).padding(.top, 12).padding(.bottom, 17)
        .frame(width: 354)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selected?.id)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.setup)
        .alert("Private windows in Brave", isPresented: $privateSetup) {
            Button("OK") {}
        } message: {
            Text("Open brave://extensions/ and choose LionPlay → Details → Allow in Private. Brave also applies this to Tor windows. Private titles and thumbnails appear in this popup while open. LionPlay saves no viewing history.")
        }
        .alert("Hide the menu bar icon?", isPresented: $confirmHide) {
            Button("Hide Icon") { model.showIcon = false }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Open LionPlay again from Applications or Spotlight to restore it.")
        }
    }

    private var settings: some View {
        Menu {
            Toggle("Open at Login", isOn: Binding(get: {
                model.login == .enabled || model.login == .requiresApproval
            }, set: { _ in model.toggleLogin() }))
            if model.login == .requiresApproval {
                Button("Approve in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
            }
            Toggle("Show Artwork & Waveform", isOn: $model.showPlaybackIndicator)
            Toggle("Show Shorts & Reels Arrows in PiP", isOn: $model.showShortsControls)
            Button("Hide Menu Bar Icon…") { confirmHide = true }
            Divider()
            Button("Private Window Setup…") { privateSetup = true }
            Button("Show Brave Extension in Finder") { revealExtension() }
            Button("Quit LionPlay") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 16)).frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Settings").accessibilityLabel("Settings")
    }

    private func revealExtension() {
        let folder = model.extensionURL
        if FileManager.default.fileExists(atPath: folder.appendingPathComponent("manifest.json").path) {
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        } else {
            model.alert("Reopen LionPlay from Applications to restore the extension files.")
        }
    }

    private func details(_ session: Session) -> some View {
        Button {
            model.send(.focus, session: session)
        } label: {
            HStack(spacing: 14) {
                Group {
                    if let bytes = session.artwork, let image = NSImage(data: bytes) {
                        Image(nsImage: image).resizable().scaledToFill()
                    } else {
                        ArtworkFallback(music: session.media.music, reel: session.media.isReel)
                    }
                }
                .frame(width: 78, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.primary.opacity(0.08)))
                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.media.title).font(.system(size: 16, weight: .semibold))
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(session.media.artist.isEmpty ? session.media.sourceName : session.media.artist)
                        .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                    .opacity(hovering ? 1 : 0.42)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open this tab in Brave").accessibilityHint("Open the exact tab in Brave")
    }

    private func controls(_ session: Session) -> some View {
        let media = session.media
        return HStack(spacing: 0) {
            Menu {
                Button {
                    model.library.pin(nil)
                } label: {
                    Label("Automatic", systemImage: model.library.pinned == nil ? "checkmark" : "waveform")
                }
                Divider()
                ForEach(model.library.sessions) { item in
                    Button {
                        model.library.pin(item.id)
                    } label: {
                        let prefix = (item.media.playing ? "▶ " : "Ⅱ ") + (item.media.isPrivate ? "Private · " : "")
                        Label(prefix + String(item.media.title.prefix(45)) + " · " + String(item.media.windowId) + "/" + String(item.media.tabId),
                              systemImage: item.id == model.library.pinned ? "checkmark" : "macwindow")
                    }
                }
            } label: {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 17, weight: .medium))
                    .overlay(alignment: .topTrailing) {
                        if model.library.sessions.count > 1 {
                            Text(String(model.library.sessions.count)).font(.system(size: 9, weight: .bold))
                                .padding(3).background(.regularMaterial, in: Circle()).offset(x: 7, y: -8)
                        }
                    }
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .frame(width: 36).help("Choose a tab").accessibilityLabel("Choose a tab")
            Spacer()
            control(media.isVertical ? "arrow.up" : "backward.fill", media.stepLabel(.previous), 23, .previous, session).disabled(!media.previous)
            Spacer()
            control(media.playing ? "pause.fill" : "play.fill", media.playing ? "Pause" : "Play", 32,
                    media.playing ? .pause : .play, session)
            Spacer()
            control(media.isVertical ? "arrow.down" : "forward.fill", media.stepLabel(.next), 23, .next, session).disabled(!media.next)
            Spacer()
            Button {
                model.send(.loop, session: session, value: media.loop ? 0 : 1)
            } label: {
                Image(systemName: media.loop ? "repeat.1" : "repeat")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(media.loop ? .green : .secondary)
                    .frame(width: 36, height: 32)
                    .background(.green.opacity(media.loop ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).help(media.loop ? "Turn off loop" : "Loop this video")
                .accessibilityLabel("Loop current video").accessibilityValue(media.loop ? "On" : "Off")
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: media.loop)
        }
    }

    private func control(_ symbol: String, _ title: String, _ size: CGFloat, _ action: Action, _ session: Session) -> some View {
        Button { model.send(action, session: session) } label: {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .frame(width: 48, height: 40).contentShape(Rectangle())
        }.buttonStyle(.plain).help(title).accessibilityLabel(title)
    }

    private var status: some View {
        let linked = !model.peers.isEmpty
        let title = linked ? "Nothing playing" : model.braveRunning ? "Connect Brave" : "Brave is offline"
        return VStack(spacing: 9) {
            Image(systemName: linked ? "waveform" : "link")
                .font(.system(size: 23, weight: .medium)).foregroundStyle(.secondary)
                .frame(width: 54, height: 54).background(.quaternary, in: Circle())
            Text(title).font(.system(size: 17, weight: .semibold))
            Text(model.bridgeIssue ?? (linked ? "Open YouTube, YouTube Music, or Instagram Reels in Brave." :
                model.braveRunning ? "The extension hasn’t connected. Check that it’s installed and enabled." :
                "Open Brave to connect to the LionPlay extension."))
                .font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !linked && model.bridgeIssue == nil {
                if !model.braveRunning, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.brave.Browser") {
                    Button("Open Brave") { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
                        .buttonStyle(.borderedProminent)
                }
                Button(model.setup ? "Hide setup" : "Set up extension…") { model.setup.toggle() }
                    .buttonStyle(.link)
                if model.setup {
                    Text("1. Open brave://extensions in Brave.\n2. Enable Developer mode and click Load unpacked.\n3. Press ⇧⌘G, paste the folder path and press Return. Click Select.")
                        .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                        .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button(copiedPath ? "Path Copied" : "Copy Folder Path") {
                            NSPasteboard.general.clearContents()
                            copiedPath = NSPasteboard.general.setString(model.extensionURL.path, forType: .string)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedPath = false }
                        }.buttonStyle(.borderedProminent)
                        Button("Show in Finder") { revealExtension() }
                    }
                }
            }
        }.padding(.horizontal, 9).padding(.bottom, 12).frame(maxWidth: .infinity)
    }
}

struct ArtworkFallback: View {
    let music: Bool
    let reel: Bool
    var body: some View {
        ZStack {
            let colors = reel ? [Color.purple, .pink, .orange] :
                [Color(red: 0.29, green: 0.32, blue: 0.48), Color(red: 0.11, green: 0.12, blue: 0.20)]
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: reel ? "film" : music ? "music.note" : "play.rectangle.fill")
                .font(.system(size: 30, weight: .medium)).foregroundStyle(.white.opacity(0.84))
        }
    }
}

// Select the property wrapper on toolchains without the SwiftUI macro plug-in.
typealias ViewState<Value> = SwiftUI.State<Value>
