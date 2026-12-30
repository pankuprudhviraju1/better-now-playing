import Foundation
import Darwin
import Shared

var passed = 0
func check(_ value: Bool, _ name: String) {
    guard value else { fatalError("Failed: " + name) }
    passed += 1
    print("PASS", name)
}

func event(_ raw: String) throws -> Event {
    try JSONDecoder().decode(Event.self, from: Data(raw.utf8))
}
func update(_ id: String, _ tab: Int, _ active: Bool, _ time: Double, incognito: Bool? = nil, shorts: Bool? = nil, reel: Bool = false, pip: Bool? = nil) throws -> Event {
    let privacy = incognito.map { "\"incognito\":\($0)," } ?? ""
    let short = shorts.map { "\"shorts\":\($0)," } ?? ""
    let floating = pip.map { "\"inPiP\":\($0)," } ?? ""
    return try event("""
    {"v":1,"kind":"update","media":{"id":"\(id)","tabId":\(tab),"windowId":12,"music":false,"reel":\(reel),\(privacy)\(short)\(floating)
    "title":"A 🎬","artist":"Test","playing":\(active),"advancing":true,"duration":30,"position":10,
    "loop":false,"previous":false,"next":true,"rate":1.5,"activity":\(time)}}
    """)
}

var library = Library()
let peer = UUID(), other = UUID()
library.apply(try update("first", 7, true, 1), peer: peer)
library.apply(try update("second", 8, false, 2), peer: peer)
check(library.selected?.media.id == "first", "playing beats paused")
let original = library.selected!
check(original.media.elapsed(after: 2) == 13, "rate correction")
check(original.media.elapsed(after: 100) == 30, "end clamp")
check(library.sessions[1].media.elapsed(after: 2) == 10, "paused does not advance")
library.apply(try update("second", 8, true, 3), peer: peer)
check(library.selected?.media.id == "second", "most recent playing tab wins")
library.pin(original.id)
check(library.selected?.id == original.id, "manual selection")
library.apply(try update("replacement", 7, false, 4), peer: peer)
library.apply(try event(#"{"v":1,"kind":"remove","id":"first"}"#), peer: peer)
check(library.selected?.media.id == "replacement" && library.sessions.count == 2, "new track keeps pin and rejects late removal")
library.apply(try update("replacement", 7, true, 5), peer: other)
check(library.sessions.count == 3, "profile-scoped IDs")
library.disconnect(peer)
check(library.pinned == nil && library.selected?.peer == other, "disconnect clears pin and drops only that peer")
library.apply(try update("invalid", -1, true, 10), peer: other)
check(library.sessions.count == 1, "invalid source rejected")
library.disconnect(other)
check(library.selected == nil, "restart clears stale sources")
check(!original.media.isPrivate, "legacy update represents a regular window")
library.apply(try update("regular", 1, true, 1, incognito: false), peer: peer)
library.apply(try update("private", 2, true, 2, incognito: true), peer: peer)
check(library.selected?.media.isPrivate == true, "private source can be selected automatically")
library.pin(library.selected?.id)
library.apply(try event(#"{"v":1,"kind":"remove","id":"private"}"#), peer: peer)
check(library.pinned == nil && library.sessions.count == 1 && library.selected?.media.id == "regular",
      "closing a private player clears its pin and restores the regular player")
library.disconnect(peer)
library.apply(try update("watch", 11, true, 2, shorts: false, pip: true), peer: peer)
library.pin(library.selected?.id)
library.apply(try update("short", 12, true, 3, shorts: true, pip: false), peer: peer)
check(library.floatingShort == nil, "regular PiP and inline Shorts never show floating arrows")
library.apply(try update("short", 12, true, 4, shorts: true, pip: true), peer: peer)
check(library.selected?.media.id == "watch" && library.floatingShort?.media.id == "short", "PiP is independent of a pinned tab")
let step = try JSONEncoder().encode(Command(.next, for: library.floatingShort!.media, pipOnly: true))
let arrow = try JSONSerialization.jsonObject(with: step) as! [String: Any]
check(arrow["pipOnly"] as? Bool == true && arrow["tabId"] as? Int == 12, "arrow is restricted to its original PiP source")
library.apply(try update("another", 12, true, 5, shorts: true, pip: true), peer: other)
check(library.floatingShort == nil, "ambiguous PiP sources cannot receive arrow presses")
library.disconnect(other)
library.apply(try update("new", 12, false, 6, incognito: true, shorts: true, pip: true), peer: peer)
check(library.floatingShort?.media.id == "new", "paused private Short is still navigable after a track change")
library.apply(try update("reel", 13, true, 7, reel: true, pip: true), peer: peer)
check(library.floatingShort == nil, "simultaneous Shorts and Reels suppress ambiguous commands")
library.apply(try update("new", 12, false, 8, shorts: true, pip: false), peer: peer)
check(library.floatingShort?.media.isReel == true && library.floatingShort?.media.isShort == false &&
      library.floatingShort?.media.stepLabel(.previous) == "Previous Reel", "only the floating Reel receives navigation")
check(library.selected?.media.id == "watch", "Reel changes respect the pinned player")
library.disconnect(peer)
check(library.floatingShort == nil, "disconnect clears PiP source")
let encoded = try JSONEncoder().encode(Command(.loop, for: original.media, value: 1))
let command = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
check(command["tabId"] as? Int == 7 && command["windowId"] as? Int == 12 &&
      command["action"] as? String == "loop" && command["value"] as? Int == 1, "loop routed by IDs")
check(clockString(3659.9) == "1:00:59" && clockString(-1) == "0:00", "time formatting")
let pipe = Pipe()
let input = pipe.fileHandleForReading.fileDescriptor
let output = pipe.fileHandleForWriting.fileDescriptor
let message = Data("hello 🎧".utf8)
try Frame.write(message, to: output)
try Frame.write(encoded, to: output)
let first = try Frame.read(input)
let second = try Frame.read(input)
check(first == message && second == encoded, "consecutive frames use byte lengths")
try pipe.fileHandleForWriting.close()
let eof = try Frame.read(input)
check(eof == nil, "clean EOF")
for (bytes, name) in [([UInt8](arrayLiteral: 0,0,0,0), "zero"), ([0,0,8,0], "oversized"), ([1,0], "short header"), ([3,0,0,0,1], "partial body")] {
    let bad = Pipe()
    try bad.fileHandleForWriting.write(contentsOf: Data(bytes))
    try bad.fileHandleForWriting.close()
    do { _ = try Frame.read(bad.fileHandleForReading.fileDescriptor); check(false, name) }
    catch { check(true, name + " rejected") }
}
// Use an extracted release bundle if supplied. Otherwise create a minimal
// fixture with the real extension and host template. Never touch user settings.
func checkFirstLaunch() throws {
    let files = FileManager.default
    let base = files.temporaryDirectory.appendingPathComponent("LionPlay Tests " + UUID().uuidString)
    defer { try? files.removeItem(at: base) }
    let support = base.appendingPathComponent("Library/Application Support")
    let app = base.appendingPathComponent("Applications/LionPlay.app")
    let contents = app.appendingPathComponent("Contents")
    try files.createDirectory(at: app.deletingLastPathComponent(), withIntermediateDirectories: true)
    if CommandLine.arguments.count == 2 {
        try files.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[1]), to: app)
    } else {
        let repo = URL(fileURLWithPath: files.currentDirectoryPath)
        try files.createDirectory(at: contents.appendingPathComponent("Helpers"), withIntermediateDirectories: true)
        try files.copyItem(at: repo.appendingPathComponent("Resources"), to: contents.appendingPathComponent("Resources"))
        try files.copyItem(at: repo.appendingPathComponent("Extension"), to: contents.appendingPathComponent("Resources/Extension"))
        try files.copyItem(at: repo.appendingPathComponent("Scripts/test.sh"),
                           to: contents.appendingPathComponent("Helpers/LionPlayHost"))
    }
    let setup = BraveSetup(app: app, support: support)
    check(try setup.prepare(), "first launch copies bundled support files")
    check(setup.extensionURL.path == support.appendingPathComponent("LionPlay/Extension").path,
          "a fresh profile uses the LionPlay folder")
    let registration = try JSONSerialization.jsonObject(with: Data(contentsOf: setup.hostURL)) as! [String: Any]
    check(registration["path"] as? String == contents.appendingPathComponent("Helpers/LionPlayHost").path,
          "native host uses absolute installed path with spaces")
    check(registration["allowed_origins"] as? [String] == ["chrome-extension://fkmmhhpihfmebddgpgfgkjbnjmnolchg/"],
          "registration keeps the extension allowlist")
    for file in BraveSetup.extensionFiles {
        let from = contents.appendingPathComponent("Resources/Extension/" + file)
        let to = setup.extensionURL.appendingPathComponent(file)
        check(files.contentsEqual(atPath: from.path, andPath: to.path), "extracted " + file)
    }
    check(try !setup.prepare(), "unchanged launch leaves registration alone")
    try files.removeItem(at: setup.extensionURL.appendingPathComponent("player.js"))
    check(try setup.prepare(), "recreate missing player script")
    // Recreate a managed 1.1 installation in a separate test home. Brave still
    // points to the previous directory and must pick up the new files there.
    let oldSupport = base.appendingPathComponent("Upgrade/Library/Application Support")
    let oldFolder = oldSupport.appendingPathComponent("BetterNowPlaying")
    let oldExtension = oldFolder.appendingPathComponent("Extension")
    try files.createDirectory(at: oldExtension, withIntermediateDirectories: true)
    try Data().write(to: oldFolder.appendingPathComponent(".installed"))
    try Data(#"{"name":"BetterNowPlaying","version":"1.1.0"}"#.utf8)
        .write(to: oldExtension.appendingPathComponent("manifest.json"))
    let upgrade = BraveSetup(app: app, support: oldSupport)
    try files.createDirectory(at: upgrade.hostURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    var oldRegistration = registration
    oldRegistration["path"] = "/Applications/BetterNowPlaying.app/Contents/Helpers/BetterNowPlayingHost"
    try JSONSerialization.data(withJSONObject: oldRegistration).write(to: upgrade.hostURL)
    check(try upgrade.prepare(), "a managed upgrade requires an extension reload")
    check(upgrade.extensionURL.path == oldExtension.path &&
          !files.fileExists(atPath: oldSupport.appendingPathComponent("LionPlay").path),
          "upgrade keeps the existing unpacked extension path")
    check(files.contentsEqual(atPath: upgrade.hostURL.path, andPath: setup.hostURL.path),
          "upgrade registers the LionPlay helper at the original host name")
    check(BraveSetup.extensionFiles.allSatisfy {
        files.contentsEqual(atPath: oldExtension.appendingPathComponent($0).path,
                            andPath: setup.extensionURL.appendingPathComponent($0).path)
    }, "upgrade replaces the old manifest, scripts and icons")
    check(try !upgrade.prepare(), "upgraded installs need only one reload")

    let relocated = base.appendingPathComponent("Other Location.app")
    try files.moveItem(at: app, to: relocated)
    let moved = BraveSetup(app: relocated, support: support)
    check(try moved.prepare(), "repair registration after moving the app")
    let updated = try JSONSerialization.jsonObject(with: Data(contentsOf: setup.hostURL)) as! [String: Any]
    check(updated["path"] as? String == relocated.appendingPathComponent("Contents/Helpers/LionPlayHost").path,
          "relocated helper path")
    try Data("{}".utf8).write(to: setup.hostURL, options: .atomic)
    do { try moved.prepare(); check(false, "unknown host") }
    catch BraveSetup.Failure.unrelatedHost { check(true, "preserve unknown host registration") }
    try files.removeItem(at: setup.extensionURL.deletingLastPathComponent().appendingPathComponent(".installed"))
    do { try moved.prepare(); check(false, "unknown extension folder") }
    catch BraveSetup.Failure.unmanagedExtension { check(true, "preserve unknown extension folder") }
}
try checkFirstLaunch()
print("Swift checks passed:", passed)
