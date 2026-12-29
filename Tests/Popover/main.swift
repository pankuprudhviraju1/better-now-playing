// AppKit regression checks. Synthetic input stays inside this test app.
import AppKit

// Avoid NSButton's tracking loop waiting for a physical mouse-up.
final class TestButton: NSButton {
    var receivedPress = false
    override func mouseDown(with event: NSEvent) { receivedPress = true }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let screen = NSScreen.main!
let frame = screen.frame
let menuBar = NSPoint(x: frame.midX, y: frame.maxY - NSStatusBar.system.thickness / 2)
let anchor = NSWindow(contentRect: NSRect(x: frame.midX, y: frame.midY, width: 80, height: 32),
                      styleMask: .borderless, backing: .buffered, defer: false)
let button = TestButton(title: "Player", target: nil, action: nil)
anchor.contentView = button
anchor.orderFrontRegardless()
let popover = NSPopover()
let controller = NSViewController()
controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 150))
popover.contentViewController = controller
// Disable automatic dismissal to isolate the extra click handling.
popover.behavior = .applicationDefined
popover.animates = false
let dismissal = PopoverDismissal()

@MainActor func show() {
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    precondition(popover.isShown)
    dismissal.start(for: popover, button: button)
}

@MainActor func mouseDown(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow? = nil) {
    let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window?.windowNumber ?? 0,
        context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    app.sendEvent(event)
}

@MainActor func check(_ expected: Bool, _ name: String) {
    precondition(popover.isShown == expected, name)
    print("PASS", name)
}

MainActor.assumeIsolated {
    show()
    let panel = controller.view.window!
    mouseDown(.leftMouseDown, at: NSPoint(x: 50, y: 30), in: panel)
    check(true, "popup interaction stays open")
    mouseDown(.leftMouseDown, at: NSPoint(x: 40, y: 16), in: anchor)
    check(true, "icon can toggle on mouse-up")
    precondition(button.receivedPress, "click was not delivered to the button")
    mouseDown(.leftMouseDown, at: NSPoint(x: panel.frame.midX, y: panel.frame.midY))
    check(true, "windowless event inside the popup stays open")
    mouseDown(.leftMouseDown, at: menuBar)
    check(false, "empty menu bar press closes the popup")
    for type in [NSEvent.EventType.rightMouseDown, .otherMouseDown] {
        show()
        mouseDown(type, at: menuBar)
        check(false, "\(type) closes the popup")
    }
    show()
    dismissal.stop()
    dismissal.stop()
    mouseDown(.leftMouseDown, at: menuBar)
    check(true, "monitors removed between presentations")
    dismissal.start(for: popover, button: button)
    mouseDown(.leftMouseDown, at: NSPoint(x: frame.minX + 10, y: frame.minY + 10))
    check(false, "desktop press closes a reopened popup")
    dismissal.stop()
    anchor.orderOut(nil)
}
