import AppKit

/// A transient popover can stay open when the user clicks the menu bar.
final class PopoverDismissal {
    private var local: Any?
    private var global: Any?

    @MainActor func start(for popover: NSPopover, button: NSButton) {
        stop()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let dismissOutside: (NSEvent) -> Void = { [weak popover, weak button] event in
            guard let popover, popover.isShown,
                  let panel = popover.contentViewController?.view.window else { return }

            // Windowless events already use screen coordinates. Read the click
            // location, since the cursor can move before a global event arrives.
            let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
            if panel.frame.contains(point) { return }
            if event.type == .leftMouseDown, let button, let window = button.window,
               window.convertToScreen(button.convert(button.bounds, to: nil)).contains(point) {
                // The status button toggles on mouse-up. Closing now would reopen it.
                return
            }
            popover.performClose(nil)
        }

        global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: dismissOutside)
        local = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak popover, weak button] event in
            // Leave the app's own menus and alert windows to AppKit.
            if event.window == nil || event.window === button?.window ||
                event.window === popover?.contentViewController?.view.window {
                dismissOutside(event)
            }
            return event
        }
    }

    @MainActor func stop() {
        if let local { NSEvent.removeMonitor(local) }
        if let global { NSEvent.removeMonitor(global) }
        local = nil
        global = nil
    }
}
