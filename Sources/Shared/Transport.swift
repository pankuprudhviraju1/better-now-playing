import Darwin
import Foundation

public enum WireError: Error { case invalidLength, incomplete, io, unsafeDirectory, invalidPath, occupied }

/// One bounded native-endian JSON frame. Pipes and stream sockets may split any write.
public enum Frame {
    public static let limit = 256 * 1024

    public static func read(_ fd: Int32) throws -> Data? {
        guard let prefix = try exact(4, fd: fd) else { return nil }
        let size = Int(prefix.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        guard (1...limit).contains(size) else { throw WireError.invalidLength }
        guard let data = try exact(size, fd: fd) else { throw WireError.incomplete }
        return data
    }

    private static func exact(_ count: Int, fd: Int32) throws -> Data? {
        var bytes = Data(count: count)
        let completed = try bytes.withUnsafeMutableBytes { buffer -> Bool in
            var offset = 0
            while offset < count {
                let n = Darwin.read(fd, buffer.baseAddress!.advanced(by: offset), count - offset)
                if n < 0 && errno == EINTR { continue }
                if n < 0 { throw WireError.io }
                if n == 0 && offset == 0 { return false }
                guard n > 0 else { throw WireError.incomplete }
                offset += n
            }
            return true
        }
        return completed ? bytes : nil
    }

    public static func write(_ bytes: Data, to fd: Int32) throws {
        guard (1...limit).contains(bytes.count) else { throw WireError.invalidLength }
        var size = UInt32(bytes.count)
        var data = Data(bytes: &size, count: 4)
        data.append(bytes)
        try data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let n = Darwin.write(fd, buffer.baseAddress!.advanced(by: offset), buffer.count - offset)
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { throw WireError.io }
                offset += n
            }
        }
    }
}

public struct Endpoint {
    public let path: String
    public let peerPath: String

    /// Scope the channel to this macOS user and to the other executable in this bundle.
    public init(host: Bool) throws {
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let contents = executable.deletingLastPathComponent().deletingLastPathComponent()
        peerPath = contents.appendingPathComponent(host ? "MacOS/LionPlay" : "Helpers/LionPlayHost").path
        #if LIONPLAY_INTEGRATION
        let directoryName = "LionPlayTests"
        #else
        // Keep the listener path stable so a previous build cannot also own the menu.
        let directoryName = "BetterNowPlaying"
        #endif
        let directory = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(directoryName).path
        if mkdir(directory, 0o700) != 0 && errno != EEXIST { throw WireError.io }
        var info = stat()
        guard lstat(directory, &info) == 0, info.st_uid == getuid(),
              info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0
        else { throw WireError.unsafeDirectory }
        path = directory + "/v1.sock"
        guard path.utf8.count < MemoryLayout.size(ofValue: sockaddr_un().sun_path) else {
            throw WireError.invalidPath
        }
    }

    public func accepts(_ fd: Int32) -> Bool {
        var user: uid_t = 0, group: gid_t = 0, pid: pid_t = 0
        var length = socklen_t(MemoryLayout.size(ofValue: pid))
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard getpeereid(fd, &user, &group) == 0, user == getuid(),
              getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &length) == 0,
              proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
        return String(cString: buffer) == peerPath
    }

    public func open(listener: Bool) throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw WireError.io }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let length = socklen_t(address.sun_len)
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                listener ? Darwin.bind(fd, $0, length) : Darwin.connect(fd, $0, length)
            }
        }
        guard result == 0 else {
            let busy = errno == EADDRINUSE
            close(fd)
            throw busy ? WireError.occupied : WireError.io
        }
        return fd
    }

    public func listenForHost() throws -> Int32 {
        let fd: Int32
        do {
            fd = try open(listener: true)
        } catch WireError.occupied {
            if let running = try? open(listener: false) {
                close(running)
                throw WireError.occupied
            }
            var info = stat()
            guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFSOCK,
                  info.st_uid == getuid() else { throw WireError.occupied }
            unlink(path)
            fd = try open(listener: true)
        }
        guard listen(fd, 8) == 0 else { close(fd); throw WireError.io }
        return fd
    }
}
