// Test-only front end. This target is never linked into the installed application.
import AppKit
import Shared
import SwiftUI

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let testWindow = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 310, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
testWindow.title = "LionPlay focus test"
let model = PlayerModel()
let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
let indicator = PlaybackIndicator(item: status, model: model)
let redSample = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64,
                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
redSample.setFillColor(red: 0.74, green: 0.06, blue: 0.04, alpha: 1)
redSample.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
let tint = ArtworkColor.accent(redSample.makeImage()!).usingColorSpace(.sRGB)!
precondition(tint.redComponent > 0.85 && tint.greenComponent < 0.4 && tint.blueComponent < 0.4)
// Layout must also work on displays above and left of the main screen.
for screen in [CGRect(x: 0, y: 0, width: 1440, height: 900), CGRect(x: -1600, y: 900, width: 1600, height: 1080)] {
    let fallback = ShortsLayout.edgeFrames(within: screen)
    precondition(screen.contains(fallback.up) && screen.contains(fallback.down))
    for edge in [screen.minX, screen.maxX - 240] {
        let video = CGRect(x: edge, y: screen.maxY - 420, width: 240, height: 420)
        let layout = ShortsLayout.frames(beside: video, within: screen)
        precondition(screen.contains(layout.up) && screen.contains(layout.down))
        precondition(!video.intersects(layout.up) && !video.intersects(layout.down))
        precondition(layout.up.minY - layout.down.maxY == 16)
        precondition(edge == screen.minX ? layout.up.minX > video.maxX : layout.up.maxX < video.minX)
    }
}
let shorts = ShortsControls(model: model)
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
        if first == "hideGeometry" { shorts.testWindowMissing = true }
        if first == "restoreGeometry" { shorts.testWindowMissing = false }
        if first == "renderStatus", words.count == 2 {
            indicator.layoutSubtreeIfNeeded()
            let bitmap = CGContext(data: nil, width: 264, height: 132, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            bitmap.scaleBy(x: 4, y: 4)
            bitmap.translateBy(x: 0, y: 16.5 - indicator.bounds.midY)
            indicator.layer?.render(in: bitmap)
            let png = NSBitmapImageRep(cgImage: bitmap.makeImage()!).representation(using: .png, properties: [:])
            try? png?.write(to: folder.appendingPathComponent("indicator-" + words[1] + ".png"))
        }
        if first == "render" { snapshot("popup") }
        if first == "arrowUp" || first == "arrowDown" {
            let panel = shorts.testPanels[first == "arrowUp" ? 0 : 1]
            if panel.isVisible { (panel.contentView as? NSButton)?.performClick(nil) }
        }
        if first == "renderArrows" {
            let image = NSImage(size: NSSize(width: 148, height: 259))
            image.lockFocus()
            NSColor(white: 0.06, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 148, height: 259).fill()
            for (index, panel) in shorts.testPanels.enumerated() {
                guard let view = panel.contentView,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                let circle = NSImage(size: view.bounds.size)
                circle.addRepresentation(rep)
                circle.draw(in: NSRect(x: 64, y: index == 0 ? 115 : 43, width: 56, height: 56),
                            from: .zero, operation: .sourceOver, fraction: 1)
            }
            image.unlockFocus()
            if let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
                try? rep.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("arrows.png"))
            }
        }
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
         "shorts": $0.media.isShort, "reel": $0.media.isReel, "pip": $0.media.inPiP == true, "pipWidth": $0.media.pipWidth ?? -1,
         "pipHeight": $0.media.pipHeight ?? -1, "incognito": $0.media.isPrivate, "loop": $0.media.loop, "playing": $0.media.playing, "art": $0.artwork != nil,
         "position": $0.media.position, "duration": $0.media.duration]
    }
    let panels: [[String: Any]] = shorts.testPanels.map { panel in
        ["label": panel.contentView?.toolTip ?? "", "visible": panel.isVisible, "enabled": (panel.contentView as? NSButton)?.isEnabled == true,
         "x": panel.frame.minX, "y": panel.frame.minY, "key": panel.canBecomeKey]
    }
    let edge = ShortsLayout.edgeFrames(within: NSScreen.main!.visibleFrame.insetBy(dx: 4, dy: 4))
    let atEdge = shorts.testPanels[0].frame == edge.up && shorts.testPanels[1].frame == edge.down
    let result: [String: Any] = ["atEdge": atEdge, "indicator": indicator.testState, "arrows": panels, "pipWindow": shorts.testWindowID ?? 0, "focused": focusConfirmed, "connected": !model.peers.isEmpty, "sessions": sessions,
        "error": model.bridgeIssue ?? model.notice ?? "", "active": app.isActive,
        "front": NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0,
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
