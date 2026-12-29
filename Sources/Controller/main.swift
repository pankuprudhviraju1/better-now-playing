import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = PlayerModel()
    private let popup = NSPopover()
    private var item: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "play.circle.fill", accessibilityDescription: "BetterNowPlaying")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(toggle)
            button.toolTip = "BetterNowPlaying"
        }
        item.isVisible = model.showIcon
        model.changeVisibility = { [weak self] show in
            self?.popup.performClose(nil)
            self?.item.isVisible = show
        }
        model.close = { [weak self] in self?.popup.performClose(nil) }
        let controller = NSHostingController(rootView: PlayerView(model: model))
        controller.sizingOptions = [.preferredContentSize]
        popup.contentViewController = controller
        popup.behavior = .transient
        popup.animates = true
        popup.delegate = self
    }

    @objc private func toggle() {
        if popup.isShown { popup.performClose(nil); return }
        guard let button = item.button else { return }
        model.refresh()
        model.visible = true
        popup.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popup.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) { model.visible = false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard item != nil else { return true }
        if !model.showIcon { model.showIcon = true }
        if !popup.isShown { toggle() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) { model.stop() }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.setActivationPolicy(.accessory)
application.delegate = delegate
application.run()
