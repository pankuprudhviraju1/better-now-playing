import Darwin
import Foundation
import Shared

// Brave owns this process and closes stdin when the extension disconnects.
guard CommandLine.arguments.dropFirst().first == "chrome-extension://fkmmhhpihfmebddgpgfgkjbnjmnolchg/" else {
    exit(EX_NOPERM)
}
signal(SIGPIPE, SIG_IGN)

func run(_ endpoint: Endpoint) throws {
    var app: Int32 = -1
    var retry: Int32 = 250
    var nextAttempt: TimeInterval = 0
    func detach() {
        close(app)
        app = -1
        retry = 250
        nextAttempt = 0
    }
    while true {
        let now = ProcessInfo.processInfo.systemUptime
        if app < 0 && now >= nextAttempt {
            if let socket = try? endpoint.open(listener: false) {
                if endpoint.accepts(socket) {
                    app = socket
                    let identity = #"{"v":1,"kind":"browser","browserPID":\#(getppid())}"#
                    do { try Frame.write(Data(identity.utf8), to: socket) }
                    catch { detach() }
                } else { close(socket) }
            }
            nextAttempt = now + Double(retry) / 1000
            retry = min(4000, retry * 2)
        }
        // No timer while connected. While the menu app is closed, drain and discard
        // updates. A fresh connection requests a complete snapshot.
        var fds = [pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0),
                   pollfd(fd: app, events: Int16(POLLIN), revents: 0)]
        let timeout = app < 0 ? Int32(max(1, (nextAttempt - now) * 1000)) : -1
        let ready = poll(&fds, 2, timeout)
        if ready < 0 && errno == EINTR { continue }
        guard ready >= 0 else { throw WireError.io }
        if fds[0].revents != 0 {
            guard let frame = try Frame.read(STDIN_FILENO) else { return }
            if app >= 0 {
                do { try Frame.write(frame, to: app) }
                catch { detach() }
            }
        }
        if app >= 0 && fds[1].revents != 0 {
            let frame: Data
            do {
                guard let data = try Frame.read(app) else { detach(); continue }
                frame = data
            } catch { detach(); continue }
            try Frame.write(frame, to: STDOUT_FILENO)
        }
    }
}

do { try run(Endpoint(host: true)) }
catch { exit(EX_IOERR) }
