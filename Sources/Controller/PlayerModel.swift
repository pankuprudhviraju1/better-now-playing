import AppKit
import ServiceManagement
import Shared
import SwiftUI

final class PlayerModel: ObservableObject {
    @Published var library = Library()
    @Published var peers = Set<UUID>()
    @Published var notice: String?
    @Published var bridgeIssue: String?
    @Published var braveRunning = false
    @Published var login = SMAppService.mainApp.status
    @Published var visible = false
    @Published var setup = false
    @Published var showIcon = !UserDefaults.standard.bool(forKey: "hideIcon") {
        didSet {
            UserDefaults.standard.set(!showIcon, forKey: "hideIcon")
            changeVisibility?(showIcon)
        }
    }

    @Published var showPlaybackIndicator = !UserDefaults.standard.bool(forKey: "compactIcon") {
        didSet { UserDefaults.standard.set(!showPlaybackIndicator, forKey: "compactIcon") }
    }

    @Published var showShortsControls = !UserDefaults.standard.bool(forKey: "hideShortsControls") {
        didSet { UserDefaults.standard.set(!showShortsControls, forKey: "hideShortsControls") }
    }

    func browserPID(for peer: UUID) -> pid_t? {
        guard let app = browsers[peer], !app.isTerminated else { return nil }
        return app.processIdentifier
    }

    private var pending = [String: (peer: UUID, command: Command)]()
    private var browsers = [UUID: NSRunningApplication]()
    private var dismiss: DispatchWorkItem?
    private let server = BridgeServer()
    var changeVisibility: ((Bool) -> Void)?
    var close: (() -> Void)?

    var brave: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.brave.Browser").first
    }

    let applicationSupport = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support")

    var extensionURL: URL {
        BraveSetup(app: Bundle.main.bundleURL, support: applicationSupport).extensionURL
    }

    func start() {
        refresh()
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refresh), name: name, object: nil)
        }
        server.failure = { [weak self] in self?.bridgeIssue = $0 }
        server.receive = { [weak self] in self?.receive(peer: $0, event: $1) }
        server.start()
    }

    @objc func refresh() {
        braveRunning = brave != nil
        login = SMAppService.mainApp.status
    }

    func stop() { server.stop() }

    private func receive(peer: UUID, event: Event?) {
        guard let event else {
            browsers[peer] = nil
            pending = pending.filter { $0.value.peer != peer }
            peers.remove(peer)
            library.disconnect(peer)
            return
        }
        switch event.kind {
        case .browser:
            if let pid = event.browserPID, let process = NSRunningApplication(processIdentifier: pid),
               process.bundleIdentifier == "com.brave.Browser" {
                browsers[peer] = process
            }
        case .hello:
            peers.insert(peer)
            setup = false
        case .result:
            guard let request = event.request, let entry = pending[request], entry.peer == peer else { return }
            pending[request] = nil
            let command = entry.command
            if let error = event.error { alert(error); return }
            if command.action == .focus {
                close?()
                // The worker has selected the verified tab and restored its window.
                // Cooperate with macOS activation when another app held focus.
                let candidates = NSRunningApplication.runningApplications(withBundleIdentifier: "com.brave.Browser")
                if let browser = browsers[peer] ?? (candidates.count == 1 ? candidates.first : nil),
                   !browser.isActive {
                    browser.unhide()
                    if #available(macOS 14, *) { NSApp.yieldActivation(to: browser) }
                    browser.activate(options: [])
                }
            }
        default:
            guard peers.contains(peer) else { return }
            library.apply(event, peer: peer)
        }
    }

    func send(_ action: Action, session: Session, value: Double? = nil, pipOnly: Bool = false) {
        guard library.sessions.contains(where: { $0.id == session.id }) else {
            alert("The source changed. Try again.")
            return
        }
        let command = Command(action, for: session.media, value: value, pipOnly: pipOnly)
        guard let data = try? JSONEncoder().encode(command) else { return }
        pending[command.request] = (session.peer, command)
        server.send(data, peer: session.peer)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.pending.removeValue(forKey: command.request) != nil {
                self?.alert("No response. Reload the YouTube tab in Brave.")
            }
        }
    }

    func alert(_ message: String) {
        dismiss?.cancel()
        notice = message
        let item = DispatchWorkItem { [weak self] in self?.notice = nil }
        dismiss = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: item)
    }

    func toggleLogin() {
        do {
            if login == .enabled || login == .requiresApproval {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            login = SMAppService.mainApp.status
            if login == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            alert("Couldn’t change login items. Check System Settings › General › Login Items.")
        }
    }
}
