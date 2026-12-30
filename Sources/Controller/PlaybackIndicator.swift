import AppKit
import Combine
import Shared

/// Pick a representative hue from a small, local sample of the same image used
/// in the popover. Keep dark colors and blue highlights legible against black.
enum ArtworkColor {
    static let fallback = NSColor(srgbRed: 1, green: 0.31, blue: 0.22, alpha: 1)

    static func accent(_ image: CGImage) -> NSColor {
        let n = 16
        guard let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8,
                                  bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return fallback }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
        var bins = Array(repeating: (weight: CGFloat.zero, sum: SIMD3<Double>.zero), count: 16)
        for i in stride(from: 0, to: n * n * 4, by: 4) {
            let rgb = SIMD3(Double(pixels[i]), Double(pixels[i+1]), Double(pixels[i+2])) / 255
            let color = NSColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: 1)
            let s = color.saturationComponent, b = color.brightnessComponent
            guard s > 0.10, b > 0.15 else { continue }
            let bin = Int((color.hueComponent * 16).rounded()) % 16
            let weight = s * b
            bins[bin].weight += weight
            bins[bin].sum += rgb * weight
        }
        guard let best = bins.max(by: { $0.weight < $1.weight }), best.weight > 2 else { return fallback }
        let rgb = best.sum / best.weight
        let color = NSColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: 1)
        let floor: CGFloat = color.redComponent < 0.5 && color.greenComponent < 0.5 ? 0.49 : 0.21
        return NSColor(hue: color.hueComponent, saturation: min(1 - floor, color.saturationComponent),
                       brightness: max(0.86, color.brightnessComponent), alpha: 1)
    }
}

/// A decorative child of the status button. AppKit keeps the full click target,
/// keyboard focus, VoiceOver description and popover anchor on the real button.
final class PlaybackIndicator: NSView {
    private let capsule = CALayer()
    private let cover = CALayer()
    private let fallbackIcon = NSImageView()
    private let bars = (0..<6).map { _ in CALayer() }
    private var bytes: Data?
    private var isPrivate = false
    private var playing = false
    private var accent = ArtworkColor.fallback
    private var animating = false
    private var observations = Set<AnyCancellable>()
    private weak var item: NSStatusItem?
    private let logo = NSImage(named: "LionTemplate") ??
        NSImage(systemSymbolName: "play.circle.fill", accessibilityDescription: "LionPlay")

    init(item: NSStatusItem, model: PlayerModel) {
        self.item = item
        super.init(frame: .zero)
        guard let button = item.button else { return }
        logo?.size = NSSize(width: 19, height: 19)
        logo?.isTemplate = true
        logo?.accessibilityDescription = "LionPlay"
        button.toolTip = "LionPlay"
        button.setAccessibilityLabel("LionPlay")
        setAccessibilityElement(false)
        wantsLayer = true
        isHidden = true
        frame = button.bounds
        autoresizingMask = [.width, .height]
        button.addSubview(self)
        capsule.backgroundColor = NSColor(srgbRed: 0.036, green: 0.023, blue: 0.03, alpha: 0.94).cgColor
        capsule.borderColor = NSColor(white: 1, alpha: 0.17).cgColor
        capsule.borderWidth = 0.75
        layer?.addSublayer(capsule)
        cover.masksToBounds = true
        cover.cornerRadius = 1.8
        cover.contentsGravity = .resizeAspectFill
        capsule.addSublayer(cover)
        fallbackIcon.imageScaling = .scaleProportionallyUpOrDown
        fallbackIcon.contentTintColor = .white
        fallbackIcon.setAccessibilityElement(false)
        addSubview(fallbackIcon)
        for bar in bars {
            bar.cornerRadius = 0.9
            capsule.addSublayer(bar)
        }
        model.$library.combineLatest(model.$showPlaybackIndicator, model.$showIcon)
            .sink { [weak self] library, enabled, visible in
                self?.update(enabled && visible ? library.selected : nil)
            }.store(in: &observations)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshMotion() }
            .store(in: &observations)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let h = min(24, max(0, bounds.height - 1))
        let rect = CGRect(x: bounds.midX - 30, y: bounds.midY - h / 2, width: 60, height: h)
        capsule.frame = rect
        capsule.cornerRadius = h / 2
        cover.frame = CGRect(x: 8, y: h / 2 - 4.5, width: 16, height: 9)
        fallbackIcon.frame = CGRect(x: rect.minX + 8, y: rect.midY - 7, width: 16, height: 14)
        for (i, bar) in bars.enumerated() {
            bar.position = CGPoint(x: 36.5 + CGFloat(i) * 3, y: h / 2)
        }
    }

    private func update(_ session: Session?) {
        guard let item, let button = item.button else { return }
        guard let session else {
            if !isHidden || button.image == nil {
                isHidden = true
                playing = false
                refreshMotion()
                bytes = nil
                cover.contents = nil
                button.image = logo
                button.setAccessibilityValue(nil)
                item.length = NSStatusItem.variableLength
            }
            return
        }
        let media = session.media
        // Private thumbnails stay in the user-opened popover.
        let art = media.isPrivate ? nil : session.artwork
        let first = isHidden
        let changed = first || bytes != art || isPrivate != media.isPrivate
        guard changed || playing != media.playing else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if first {
            button.image = nil
            item.length = 66
            frame = button.bounds
            isHidden = false
            needsLayout = true
        }
        if changed {
            bytes = art
            isPrivate = media.isPrivate
            let image = art.flatMap { NSBitmapImageRep(data: $0)?.cgImage }
            cover.contents = image
            fallbackIcon.isHidden = image != nil
            fallbackIcon.image = isPrivate ? NSImage(systemSymbolName: "eyeglasses", accessibilityDescription: nil) : logo
            accent = image.map(ArtworkColor.accent) ?? ArtworkColor.fallback
        }
        playing = media.playing
        button.setAccessibilityValue(playing ? "Playing" : "Paused")
        let tint = accent.withAlphaComponent(playing ? 1 : 0.68).cgColor
        for bar in bars { bar.backgroundColor = tint }
        refreshMotion()
    }

    private func refreshMotion() {
        let animate = playing && !isHidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let peaks: [CGFloat] = [5, 9, 12, 10, 7, 4]
        for (i, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: 1.8, height: playing ? peaks[i] : 1.8)
            if !animate { bar.removeAnimation(forKey: "pulse") }
            else if !animating {
                // Playback indicator only. Never capture a microphone or the system audio.
                let wave = CAKeyframeAnimation(keyPath: "bounds.size.height")
                wave.values = [1.0, 0.42, 0.83, 0.31, 0.62, 1.0].map { max(2, $0 * peaks[i]) }
                wave.duration = 0.86 + 0.09 * Double((i * 3) % 5)
                wave.timeOffset = Double(i) * 0.16
                wave.calculationMode = .cubic
                wave.repeatCount = .infinity
                bar.add(wave, forKey: "pulse")
            }
        }
        animating = animate
    }

    #if LIONPLAY_INTEGRATION
    var testState: [String: Any] {
        ["visible": !isHidden, "playing": playing, "hasImage": cover.contents != nil,
         "animated": bars.allSatisfy { $0.animation(forKey: "pulse") != nil },
         "reducedMotion": NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
         "bars": bars.map { $0.bounds.height }, "width": bounds.width]
    }
    #endif
}
