import AppKit
import Combine
import Shared

/// The two windows leave the gap between the circles clickable by other apps.
private final class ShortArrow: NSButton {
    let direction: Action
    private var hovered = false { didSet { needsDisplay = true } }
    private var tracking: NSTrackingArea?

    init(_ direction: Action) {
        self.direction = direction
        super.init(frame: NSRect(x: 0, y: 0, width: 56, height: 56))
        isBordered = false
        title = ""
        focusRingType = .none
        toolTip = direction == .previous ? "Previous Short" : "Next Short"
        setAccessibilityLabel(toolTip)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override var isOpaque: Bool { false }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        bounds.fill(using: .copy)
        let pressed = isEnabled && isHighlighted
        let inset: CGFloat = pressed ? 2.5 : 0.5
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset))
        let light: CGFloat = pressed ? 0.19 : (hovered && isEnabled ? 0.11 : 0)
        let top = NSColor(white: 0.20 + light, alpha: 0.985)
        let bottom = NSColor(white: 0.14 + light, alpha: 0.985)
        NSGradient(starting: top, ending: bottom)?.draw(in: circle, angle: isFlipped ? 90 : -90)
        NSColor(white: 1, alpha: hovered && isEnabled ? 0.2 : 0.075).setStroke()
        circle.lineWidth = 0.5
        circle.stroke()

        let x = bounds.midX, y = bounds.midY
        let sign: CGFloat = (direction == .previous) != isFlipped ? 1 : -1
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: x, y: y - 8 * sign))
        arrow.line(to: NSPoint(x: x, y: y + 8 * sign))
        arrow.move(to: NSPoint(x: x - 7, y: y + sign))
        arrow.line(to: NSPoint(x: x, y: y + 8 * sign))
        arrow.line(to: NSPoint(x: x + 7, y: y + sign))
        arrow.lineWidth = 1.9
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        NSColor(white: 0.96, alpha: isEnabled ? 1 : 0.36).setStroke()
        arrow.stroke()
    }
}

private final class ArrowPanel: NSPanel {
    let arrow: ShortArrow

    init(_ direction: Action) {
        arrow = ShortArrow(direction)
        super.init(contentRect: arrow.bounds, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        animationBehavior = .none
        contentView = arrow
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Coordinates are AppKit points on the desktop, including negative display origins.
enum ShortsLayout {
    static func frames(beside video: CGRect, within screen: CGRect) -> (up: CGRect, down: CGRect) {
        let gap: CGFloat = 12, diameter: CGFloat = 56, step: CGFloat = 72
        let right = video.maxX + gap, left = video.minX - gap - diameter
        let x = right + diameter <= screen.maxX ? right : left
        let clampedX = max(screen.minX, min(x, screen.maxX - diameter))
        let y = max(screen.minY, min(video.midY - (diameter + step) / 2, screen.maxY - diameter - step))
        let down = CGRect(x: clampedX.rounded(), y: y.rounded(), width: diameter, height: diameter)
        return (down.offsetBy(dx: 0, dy: step), down)
    }
}

final class ShortsControls {
    private let model: PlayerModel
    private let up = ArrowPanel(.previous)
    private let down = ArrowPanel(.next)
    private var subscription: AnyCancellable?
    private var timer: Timer?
    private var source: Session?
    private var windowID: CGWindowID?
    private var lastStep: TimeInterval = -.infinity

    init(model: PlayerModel) {
        self.model = model
        for panel in [up, down] {
            panel.arrow.target = self
            panel.arrow.action = #selector(step(_:))
        }
        subscription = model.$library.combineLatest(model.$showShortsControls).sink { [weak self] library, enabled in
            self?.update(enabled ? library.floatingShort : nil)
        }
    }

    @objc private func step(_ sender: ShortArrow) {
        guard let session = model.library.floatingShort, session.id == source?.id,
              model.showShortsControls, sender.isEnabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastStep >= 0.45 else { return }
        lastStep = now
        model.send(sender.direction, session: session, pipOnly: true)
    }

    private func update(_ session: Session?) {
        guard let session else {
            if source != nil {
                source = nil
                windowID = nil
                timer?.invalidate()
                timer = nil
                hide()
            }
            return
        }
        let moved = source?.peer != session.peer || source?.media.tabId != session.media.tabId
        source = session
        if moved { windowID = nil }
        up.arrow.isEnabled = session.media.previous
        down.arrow.isEnabled = session.media.next
        if moved || timer == nil { position() }
    }

    private func hide() {
        for panel in [up, down] where panel.isVisible { panel.orderOut(nil) }
    }

    // PiP reports resize events but no position changes. Once located, check
    // only that window's geometry. No screen pixels, window titles or AX access.
    private func position() {
        timer?.invalidate()
        guard let session = source else { return }
        defer {
            let interval = NSEvent.pressedMouseButtons & 1 != 0 ? 0.05 : 0.3
            let next = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.position() }
            next.tolerance = interval / 5
            timer = next
            RunLoop.main.add(next, forMode: .common)
        }
        guard let pid = model.browserPID(for: session.peer),
              let frame = findWindow(pid: pid, media: session.media),
              let screen = NSScreen.screens.max(by: {
                  area($0.frame.intersection(frame)) < area($1.frame.intersection(frame))
              }), screen.frame.intersects(frame) else { hide(); return }
        let layout = ShortsLayout.frames(beside: frame, within: screen.visibleFrame.insetBy(dx: 4, dy: 4))
        for (panel, rect) in [(up, layout.up), (down, layout.down)] {
            if panel.frame != rect { panel.setFrame(rect, display: true) }
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
    }

    private func area(_ rect: CGRect) -> CGFloat { rect.isNull ? 0 : rect.width * rect.height }

    private func findWindow(pid: pid_t, media: Media) -> CGRect? {
        let options: CGWindowListOption = windowID == nil ? [.optionOnScreenOnly, .excludeDesktopElements] : .optionIncludingWindow
        let windows = CGWindowListCopyWindowInfo(options, windowID ?? kCGNullWindowID) as? [[String: Any]] ?? []
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        var candidates: [(CGWindowID, CGRect)] = []
        for entry in windows {
            guard entry[kCGWindowOwnerPID as String] as? pid_t == pid,
                  entry[kCGWindowLayer as String] as? Int == NSWindow.Level.floating.rawValue,
                  entry[kCGWindowIsOnscreen as String] as? Bool == true,
                  let number = entry[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 80, rect.height >= 60 else { continue }
            let frame = CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
            if number == windowID { return frame }
            candidates.append((number, frame))
        }
        windowID = nil
        let width = CGFloat(media.pipWidth ?? 0), height = CGFloat(media.pipHeight ?? 0)
        let matching = candidates.filter { abs($0.1.width - width) <= 3 && abs($0.1.height - height) <= 3 }
        // A script attached after PiP opened has no initial resize event.
        let possible = matching.isEmpty ? candidates : matching
        guard possible.count == 1 else { return nil }
        windowID = possible[0].0
        return possible[0].1
    }

    #if LIONPLAY_INTEGRATION
    var testPanels: [NSPanel] { [up, down] }
    var testWindowID: CGWindowID? { windowID }
    #endif
}
