import AppKit
import SwiftUI
import Shared

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = PlayerModel()
    private let popup = NSPopover()
    private let dismissal = PopoverDismissal()
    private var shorts: ShortsControls?
    private var item: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let appURL = Bundle.main.bundleURL
        if appURL.path.contains("/AppTranslocation/") ||
           (try? appURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true {
            let alert = NSAlert()
            alert.messageText = "Move LionPlay to Applications"
            alert.informativeText = "Drag the app to Applications in Finder, then open it from there so Brave can find its helper."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        shorts = ShortsControls(model: model)
        model.start()
        var needsSetup = false
        if model.bridgeIssue == nil {
            let setup = BraveSetup(app: appURL, support: model.applicationSupport)
            do {
                needsSetup = try setup.prepare()
            } catch BraveSetup.Failure.unmanagedExtension {
                model.bridgeIssue = "An existing Extension folder is in the way. Back it up before reopening the app."
            } catch BraveSetup.Failure.unrelatedHost {
                model.bridgeIssue = "A different host registration already exists. Check the troubleshooting guide."
            } catch {
                model.bridgeIssue = "Couldn’t install Brave support. Check access to Application Support and reopen the app."
            }
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(named: "LionTemplate") ??
                NSImage(systemSymbolName: "play.circle.fill", accessibilityDescription: "LionPlay")
            image?.size = NSSize(width: 19, height: 19)
            image?.accessibilityDescription = "LionPlay"
            button.setAccessibilityLabel("LionPlay")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(toggle)
            button.toolTip = "LionPlay"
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
        if model.showIcon && (needsSetup || model.bridgeIssue != nil) {
            model.setup = needsSetup
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.popup.isShown, self.model.peers.isEmpty else { return }
                self.toggle()
            }
        }
    }

    @objc private func toggle() {
        if popup.isShown { popup.performClose(nil); return }
        guard let button = item.button else { return }
        model.refresh()
        model.visible = true
        popup.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popup.contentViewController?.view.window?.makeKey()
    }

    func popoverWillShow(_ notification: Notification) {
        if let button = item.button { dismissal.start(for: popup, button: button) }
    }

    func popoverWillClose(_ notification: Notification) { dismissal.stop() }

    func popoverDidClose(_ notification: Notification) { model.visible = false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard item != nil else { return true }
        if !model.showIcon { model.showIcon = true }
        if !popup.isShown { toggle() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        dismissal.stop()
        model.stop()
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.setActivationPolicy(.accessory)
application.delegate = delegate
application.run()
