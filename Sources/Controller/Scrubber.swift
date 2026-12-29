import Shared
import SwiftUI

struct Scrubber: View {
    let session: Session
    let visible: Bool
    let seek: (Double) -> Void
    @ViewState private var preview: Double?
    @ViewState private var hovering = false

    var body: some View {
        let media = session.media
        let duration = media.duration
        let paused = !visible || !media.playing || !media.advancing || preview != nil
        TimelineView(.animation(minimumInterval: 1 / 8, paused: paused)) { _ in
            let time = preview ?? session.elapsed()
            VStack(spacing: 1) {
                GeometryReader { geo in
                    let fraction = duration > 0 ? min(1, time / duration) : 0
                    let height: CGFloat = hovering || preview != nil ? 8 : 5
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(0.16))
                        Capsule().fill(.primary.opacity(0.70)).frame(width: geo.size.width * fraction)
                    }
                    .frame(height: height).frame(height: geo.size.height)
                    .contentShape(Rectangle())
                    .onHover { hovering = $0 }
                    .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                        preview = max(0, min(1, event.location.x / geo.size.width)) * duration
                    }.onEnded { _ in
                        if let preview { seek(preview) }
                        preview = nil
                    })
                    .allowsHitTesting(duration > 0)
                }.frame(height: 17)
                HStack {
                    Text(clockString(time))
                    Spacer()
                    Text(duration > 0 ? "−" + clockString(duration - time) : "LIVE")
                }.font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Playback position")
            .accessibilityValue(clockString(time) + " of " + clockString(duration))
            .accessibilityAdjustableAction { direction in
                if duration > 0 { seek(max(0, min(duration, time + (direction == .increment ? 5 : -5)))) }
            }
        }
    }
}
