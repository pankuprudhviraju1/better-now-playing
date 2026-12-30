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
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.canJoinAllApplications, .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        animationBehavior = .none
        contentView = arrow
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Coordinates are AppKit points on the desktop, including negative display origins.
enum ShortsLayout {
    // The browser can confirm the active PiP document before macOS supplies its
    // window. Keep the buttons reachable without guessing a different window.
    static func edgeFrames(within screen: CGRect) -> (up: CGRect, down: CGRect) {
        let anchor = CGRect(x: screen.maxX - 8, y: screen.midY, width: 0, height: 0)
        return frames(beside: anchor, within: screen)
    }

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
    private var rescan = false
    private var lastFrame: CGRect?
    private var lastMatch: TimeInterval = 0
    private var spaceChange: AnyCancellable?
    private var lastStep: TimeInterval = -.infinity

    init(model: PlayerModel) {
        self.model = model
        for panel in [up, down] {
            panel.arrow.target = self
            panel.arrow.action = #selector(step(_:))
        }
        spaceChange = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.source != nil else { return }
                self.windowID = nil
                self.position(raise: true)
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
                lastFrame = nil
                timer?.invalidate()
                timer = nil
                hide()
            }
            return
        }
        let moved = source?.peer != session.peer || source?.media.tabId != session.media.tabId
        source = session
        if moved {
            windowID = nil
            lastFrame = nil
            for arrow in [up.arrow, down.arrow] {
                arrow.toolTip = session.media.stepLabel(arrow.direction)
                arrow.setAccessibilityLabel(arrow.toolTip)
            }
        }
        up.arrow.isEnabled = session.media.previous
        down.arrow.isEnabled = session.media.next
        if moved || timer == nil { position() }
    }

    private func hide() {
        for panel in [up, down] where panel.isVisible { panel.orderOut(nil) }
    }

    // PiP reports resize events but no position changes. Once located, check
    // only that window's geometry. No screen pixels, window titles or AX access.
    private func position(raise: Bool = false) {
        timer?.invalidate()
        guard let session = source else { return }
        defer {
            let dragging = NSEvent.pressedMouseButtons & 1 != 0
            let interval = dragging ? 0.05 : (windowID == nil ? 0.6 : 0.3)
            let next = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.position() }
            next.tolerance = interval / 5
            timer = next
            RunLoop.main.add(next, forMode: .common)
        }
        let now = ProcessInfo.processInfo.systemUptime
        let match = model.browserPID(for: session.peer).flatMap { findWindow(pid: $0, media: session.media) }
        if let match {
            lastMatch = now
            lastFrame = match
        }
        // Ignore a transient miss while Brave is resizing, changing Spaces or
        // replacing the player. Keep looking and reattach as soon as possible.
        let screens = NSScreen.screens
        let layout: (up: CGRect, down: CGRect)
        if let frame = lastFrame, now - lastMatch < 0.85,
           let screen = screens.max(by: {
               area($0.frame.intersection(frame)) < area($1.frame.intersection(frame))
           }), screen.frame.intersects(frame) {
            layout = ShortsLayout.frames(beside: frame, within: screen.visibleFrame.insetBy(dx: 4, dy: 4))
        } else if let screen = NSScreen.main ?? screens.first {
            layout = ShortsLayout.edgeFrames(within: screen.visibleFrame.insetBy(dx: 4, dy: 4))
        } else { hide(); return }

        for (panel, rect) in [(up, layout.up), (down, layout.down)] {
            if panel.frame != rect { panel.setFrame(rect, display: true) }
            if raise || !panel.isVisible || !panel.isOnActiveSpace { panel.orderFrontRegardless() }
        }
    }

    private func area(_ rect: CGRect) -> CGFloat { rect.isNull ? 0 : rect.width * rect.height }

    private func findWindow(pid: pid_t, media: Media) -> CGRect? {
        #if LIONPLAY_INTEGRATION
        if testWindowMissing { windowID = nil; return nil }
        #endif
        let cached = rescan ? nil : windowID
        let options: CGWindowListOption = cached == nil ? [.optionAll, .excludeDesktopElements] : .optionIncludingWindow
        let windows = CGWindowListCopyWindowInfo(options, cached ?? kCGNullWindowID) as? [[String: Any]] ?? []
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let width = CGFloat(media.pipWidth ?? 0), height = CGFloat(media.pipHeight ?? 0)
        func matches(_ rect: CGRect) -> Bool {
            guard width > 0, height > 0, abs(rect.width - width) <= 3 else { return false }
            // Document PiP reports its viewport. Brave adds a native title bar
            // on macOS, and its outerWidth/Height can vary for privacy.
            let extra = rect.height - height
            return abs(extra) <= 3 || (media.isReel && (24...48).contains(extra))
        }
        var candidates: [(CGWindowID, CGRect)] = []
        var otherSpace: [(CGWindowID, CGRect)] = []
        for entry in windows {
            guard entry[kCGWindowOwnerPID as String] as? pid_t == pid,
                  let layer = entry[kCGWindowLayer as String] as? Int,
                  layer > NSWindow.Level.normal.rawValue, layer < NSWindow.Level.mainMenu.rawValue,
                  let number = entry[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 80, rect.height >= 60 else { continue }
            let matchesSize = matches(rect)
            // Other Brave popups can float too. A nonstandard level is trusted
            // only with a size match, or for an already identified PiP window.
            guard layer == NSWindow.Level.floating.rawValue || matchesSize || number == windowID else { continue }
            let frame = CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
            // macOS can mark all of Brave's windows offscreen across Spaces.
            // Only accept the floating layer and a matching size for that fallback.
            if entry[kCGWindowIsOnscreen as String] as? Bool != true {
                if matchesSize && layer == NSWindow.Level.floating.rawValue { otherSpace.append((number, frame)) }
                continue
            }
            if number == cached { return frame }
            candidates.append((number, frame))
        }
        windowID = nil
        rescan = false
        let onscreen = candidates.filter { matches($0.1) }
        let matching = onscreen.isEmpty ? otherSpace : onscreen
        // A script attached after PiP opened has no initial resize event.
        let possible = width > 0 && height > 0 ? matching : candidates
        // Brave can retain the just-closed PiP window in another Space.
        // Multiple records are safe for placement only at identical bounds.
        guard let match = possible.last, possible.allSatisfy({ $0.1 == match.1 }) else { return nil }
        rescan = possible.count > 1 || (onscreen.isEmpty && width > 0 && height > 0)
        windowID = match.0
        return match.1
    }

    #if LIONPLAY_INTEGRATION
    var testWindowMissing = false
    var testPanels: [NSPanel] { [up, down] }
    var testWindowID: CGWindowID? { windowID }
    #endif
}
