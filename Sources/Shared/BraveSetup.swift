import Foundation

/// Provision only the signed resources shipped in the app. Brave itself retains
/// control over whether the extension is loaded in any particular profile.
public struct BraveSetup {
    public enum Failure: Error {
        case incompleteBundle, unmanagedExtension, unrelatedHost
    }

    public let app: URL
    public let support: URL
    public static let extensionFiles = ["player.js", "reels.js", "worker.js", "icon16.png", "icon32.png",
                                        "icon48.png", "icon128.png", "manifest.json"]

    // Brave binds an unpacked extension to its installation folder. Reuse a
    // managed pre-rename folder in place so existing grants and shortcuts survive.
    public var extensionURL: URL {
        let current = support.appendingPathComponent("LionPlay")
        let prior = support.appendingPathComponent("BetterNowPlaying")
        let files = FileManager.default
        let existing = files.fileExists(atPath: prior.appendingPathComponent(".installed").path) &&
            !files.fileExists(atPath: current.appendingPathComponent(".installed").path)
        return (existing ? prior : current).appendingPathComponent("Extension")
    }
    public var hostURL: URL { support.appendingPathComponent("Google/Chrome/NativeMessagingHosts/org.betternowplaying.bridge.json") }

    public init(app: URL, support: URL) {
        self.app = app
        self.support = support
    }

    /// Returns true when the browser needs initial setup or a reload after an update.
    @discardableResult public func prepare() throws -> Bool {
        let files = FileManager.default
        let resources = app.appendingPathComponent("Contents/Resources")
        let helper = app.appendingPathComponent("Contents/Helpers/LionPlayHost")
        let template = resources.appendingPathComponent(hostURL.lastPathComponent)
        let marker = extensionURL.deletingLastPathComponent().appendingPathComponent(".installed")
        let managed = files.fileExists(atPath: marker.path)
        let assets = try Self.extensionFiles.map { name in
            (extensionURL.appendingPathComponent(name), try Data(contentsOf: resources.appendingPathComponent("Extension/" + name)))
        }
        guard files.isExecutableFile(atPath: helper.path),
              var manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: template)) as? [String: Any],
              let name = manifest["name"] as? String, name + ".json" == hostURL.lastPathComponent
        else { throw Failure.incompleteBundle }

        if !managed && files.fileExists(atPath: extensionURL.path) { throw Failure.unmanagedExtension }
        if files.fileExists(atPath: hostURL.path) {
            guard let existing = try? JSONSerialization.jsonObject(with: Data(contentsOf: hostURL)) as? [String: Any],
                  existing["name"] as? String == name,
                  existing["allowed_origins"] as? [String] == manifest["allowed_origins"] as? [String]
            else { throw Failure.unrelatedHost }
        }

        manifest["path"] = helper.path
        let registration = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        let attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        for folder in [hostURL.deletingLastPathComponent(), marker.deletingLastPathComponent()] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: attributes)
        }
        if !managed { try Data().write(to: marker, options: .atomic) }
        try files.createDirectory(at: extensionURL, withIntermediateDirectories: true, attributes: attributes)
        var changed = !managed
        for (url, data) in assets + [(hostURL, registration)] {
            if (try? Data(contentsOf: url)) == data { continue }
            try data.write(to: url, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            changed = true
        }
        return changed
    }
}
