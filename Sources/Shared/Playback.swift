import Foundation

public enum Action: String, Codable {
    case play, pause, previous, next, seek, loop, focus
}

public struct Command: Encodable {
    public let kind = "command"
    public let v = 1
    public let request = UUID().uuidString
    public let action: Action
    public let id: String
    public let tabId: Int
    public let windowId: Int
    public let value: Double?
    public let pipOnly: Bool?

    public init(_ action: Action, for media: Media, value: Double? = nil, pipOnly: Bool = false) {
        self.action = action
        id = media.id
        tabId = media.tabId
        windowId = media.windowId
        self.value = value
        self.pipOnly = pipOnly ? true : nil
    }
}

public struct Event: Decodable {
    public enum Kind: String, Decodable { case browser, hello, update, artwork, remove, result }
    public let v: Int
    public let kind: Kind
    public let browserPID: Int32?
    public let media: Media?
    public let id: String?
    public let jpeg: String?
    public let request: String?
    public let error: String?
}

public struct Media: Decodable {
    public let id: String
    public let tabId: Int
    public let windowId: Int
    public let music: Bool
    public let shorts: Bool?
    public let reel: Bool?
    public let inPiP: Bool?
    public let pipWidth: Int?
    public let pipHeight: Int?
    public var isShort: Bool { shorts == true && !music }
    public var isReel: Bool { reel == true && !music }
    public var isVertical: Bool { isShort || isReel }
    public var isFloatingShort: Bool { isVertical && inPiP == true }
    public var sourceName: String {
        if isReel { return "Instagram Reels" }
        if isShort { return "YouTube Shorts" }
        return music ? "YouTube Music" : "YouTube"
    }
    public func stepLabel(_ direction: Action) -> String {
        let label = direction == .previous ? "Previous" : "Next"
        return label + (isReel ? " Reel" : isShort ? " Short" : "")
    }
    // Older extensions omit this field and only support regular windows.
    public let incognito: Bool?
    public var isPrivate: Bool { incognito == true }
    public let title: String
    public let artist: String
    public let playing: Bool
    public let advancing: Bool
    public let loop: Bool
    public let previous: Bool
    public let next: Bool
    public let duration: Double
    public let position: Double
    public let rate: Double
    public let activity: Double

    public var valid: Bool {
        !id.isEmpty && id.utf8.count <= 160 && tabId >= 0 && windowId >= 0 &&
        title.count <= 512 && artist.count <= 512 && duration >= 0 && duration < 1e10 &&
        position >= 0 && position < 1e10 && rate >= 0 && rate <= 32
    }

    public func elapsed(after seconds: TimeInterval) -> Double {
        let advanced = playing && advancing ? max(0, seconds) * rate : 0
        return duration > 0 ? min(duration, position + advanced) : position + advanced
    }
}

public struct Session: Identifiable {
    public let peer: UUID
    public var media: Media
    public var received: TimeInterval
    public var artwork: Data?
    public var id: String { peer.uuidString + "/" + media.id }
    public func elapsed(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Double {
        media.elapsed(after: now - received)
    }
}

public struct Library {
    public private(set) var sessions = [Session]()
    public private(set) var pinned: String?
    public init() {}

    // The PiP window is independent of the tab pinned in the menu bar.
    public var floatingShort: Session? {
        var candidate: Session?
        for session in sessions where session.media.isFloatingShort {
            guard candidate == nil else { return nil }
            candidate = session
        }
        return candidate
    }

    public var selected: Session? {
        if let pinned, let match = sessions.first(where: { $0.id == pinned }) { return match }
        return sessions.max { a, b in
            if a.media.playing != b.media.playing { return !a.media.playing }
            return a.media.activity < b.media.activity
        }
    }

    public mutating func pin(_ id: String?) { pinned = id }

    public mutating func apply(_ event: Event, peer: UUID) {
        guard event.v == 1 else { return }
        switch event.kind {
        case .update:
            guard let media = event.media, media.valid else { return }
            let session = Session(peer: peer, media: media, received: ProcessInfo.processInfo.systemUptime)
            if let i = sessions.firstIndex(where: { $0.peer == peer && $0.media.tabId == media.tabId }) {
                // Preserve an explicit tab choice across a playlist transition.
                if sessions[i].id == pinned { pinned = session.id }
                let art = sessions[i].id == session.id ? sessions[i].artwork : nil
                sessions[i] = session
                sessions[i].artwork = art
            } else {
                sessions.append(session)
            }
        case .artwork:
            guard let jpeg = event.jpeg, jpeg.utf8.count < 128_000,
                  let i = sessions.firstIndex(where: { $0.peer == peer && $0.media.id == event.id })
            else { return }
            sessions[i].artwork = Data(base64Encoded: jpeg)
        case .remove:
            sessions.removeAll { $0.peer == peer && $0.media.id == event.id }
            clearMissingPin()
        default: break
        }
    }

    public mutating func disconnect(_ peer: UUID) {
        sessions.removeAll { $0.peer == peer }
        clearMissingPin()
    }

    private mutating func clearMissingPin() {
        if !sessions.contains(where: { $0.id == pinned }) { pinned = nil }
    }
}

public func clockString(_ seconds: Double) -> String {
    let n = Int(min(1e10, max(0, seconds)))
    return n < 3600 ? String(format: "%d:%02d", n / 60, n % 60)
        : String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
}
