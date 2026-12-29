import Darwin
import Foundation
import Shared

/// Descriptor ownership and all writes are serialized here. A blocked reader on
/// one browser profile never blocks the main thread or another browser profile.
final class BridgeServer {
    private let queue = DispatchQueue(label: "org.betternowplaying.ipc", qos: .userInitiated)
    private var clients: [UUID: Int32] = [:]
    private var listener: DispatchSourceRead?
    private var endpoint: Endpoint?
    var receive: ((UUID, Event?) -> Void)?
    var failure: ((String) -> Void)?

    func start() {
        signal(SIGPIPE, SIG_IGN)
        do {
            let endpoint = try Endpoint(host: false)
            let fd = try endpoint.listenForHost()
            self.endpoint = endpoint
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            let listener = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            listener.setEventHandler { [weak self] in
                let client = accept(fd, nil, nil)
                guard client >= 0 else { return }
                guard let self, endpoint.accepts(client) else { close(client); return }
                _ = fcntl(client, F_SETFL, 0)
                var timeout = timeval(tv_sec: 1, tv_usec: 0)
                setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
                let peer = UUID()
                self.clients[peer] = client
                self.send(Data(#"{"v":1,"kind":"sync"}"#.utf8), peer: peer)
                DispatchQueue.global(qos: .utility).async { self.read(client, peer: peer) }
            }
            listener.setCancelHandler { close(fd) }
            self.listener = listener
            listener.resume()
        } catch WireError.occupied {
            failure?("Another copy is running. Quit it and reopen the installed app.")
        } catch {
            failure?("Couldn’t start the local connection. Reopen BetterNowPlaying.")
        }
    }

    private func read(_ fd: Int32, peer: UUID) {
        do {
            let decoder = JSONDecoder()
            while let data = try Frame.read(fd) {
                guard let event = try? decoder.decode(Event.self, from: data), event.v == 1 else { continue }
                DispatchQueue.main.async { self.receive?(peer, event) }
            }
        } catch { /* Incomplete frame or transport loss ends only this profile. */ }
        queue.async {
            self.clients[peer] = nil
            close(fd)
            DispatchQueue.main.async { self.receive?(peer, nil) }
        }
    }

    func send(_ data: Data, peer: UUID) {
        queue.async {
            guard let client = self.clients[peer] else { return }
            do { try Frame.write(data, to: client) }
            catch { shutdown(client, SHUT_RDWR) }
        }
    }

    func stop() {
        listener?.cancel()
        if let endpoint { unlink(endpoint.path) }
    }
}
