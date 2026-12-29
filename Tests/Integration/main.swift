// Test-only front end. This target is never linked into the installed application.
import AppKit
import Shared
import SwiftUI

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let testWindow = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 310, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
testWindow.title = "BetterNowPlaying focus test"
let model = PlayerModel()
var focusConfirmed = false
model.close = { focusConfirmed = true }
model.start()
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
func snapshot(_ name: String) {
    for (scheme, suffix) in [(ColorScheme.light, "light"), (.dark, "dark")] {
        let view = NSHostingView(rootView: PlayerView(model: model).environment(\.colorScheme, scheme))
        view.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        view.frame.size = view.fittingSize
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = view.appearance
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(name + "-" + suffix + ".png"))
        }
    }
}
func reply(_ input: String) {
    let words = input.split(separator: " ").map(String.init)
    if let first = words.first {
        if first == "quit" { model.stop(); exit(0) }
        if first == "render" { snapshot("popup") }
        if first == "activate" {
            app.setActivationPolicy(.regular)
            testWindow.makeKeyAndOrderFront(nil)
            if #available(macOS 14, *) { app.activate() } else { app.activate(ignoringOtherApps: true) }
        }
        if let action = Action(rawValue: first), words.count >= 2,
           let index = Int(words[1]), model.library.sessions.indices.contains(index) {
            model.send(action, session: model.library.sessions[index], value: words.count == 3 ? Double(words[2]) : nil)
        }
    }
    let sessions: [[String: Any]] = model.library.sessions.map {
        ["id": $0.media.id, "title": $0.media.title, "tab": $0.media.tabId, "window": $0.media.windowId,
         "incognito": $0.media.isPrivate, "loop": $0.media.loop, "playing": $0.media.playing, "art": $0.artwork != nil,
         "position": $0.media.position, "duration": $0.media.duration]
    }
    let result: [String: Any] = ["focused": focusConfirmed, "connected": !model.peers.isEmpty, "sessions": sessions,
        "error": model.bridgeIssue ?? model.notice ?? "", "active": app.isActive,
        "otherApp": NSWorkspace.shared.frontmostApplication.map { $0.bundleIdentifier != "com.brave.Browser" } ?? false]
    let json = try! JSONSerialization.data(withJSONObject: result)
    print(String(data: json, encoding: .utf8)!)
    fflush(stdout)
}
DispatchQueue.global().async {
    while let line = readLine() { DispatchQueue.main.async { reply(line) } }
    DispatchQueue.main.async { model.stop(); exit(0) }
}
app.run()
