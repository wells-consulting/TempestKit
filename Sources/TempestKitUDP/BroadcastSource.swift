//
// TempestKitUDP
// Copyright 2026 Wells Consulting. MIT licensed.
//

#if canImport(Network)
import Darwin
import Dispatch
import Foundation
import TempestKit

// Feeds the public stream. Split out so tests can hand `TempestUDP` readings
// without opening a socket.
protocol BroadcastSource: Sendable {

    func broadcasts() throws(TempestError) -> AsyncThrowingStream<TempestBroadcast, any Error>
}

/// One socket receives every broadcast, whatever source port the hub uses.
///
/// The hub sends each message from a new source port. A `NWListener` makes a
/// new connection and a kernel network flow for every datagram, so a listener
/// that runs for an hour fills the process's flow table. After that even the
/// REST client can't open a connection. A plain UDP socket has one flow for
/// the whole stream.
struct UDPBroadcasts: BroadcastSource {

    let stationID: WeatherStation.ID
    let hubSerialNumber: String
    let port: UInt16

    // One queue for every listener in the process. A callback does a small
    // JSON decode and gets out of the way.
    private static let queue = DispatchQueue(label: "TempestKitUDP")

    func broadcasts() throws(TempestError) -> AsyncThrowingStream<TempestBroadcast, any Error> {
        guard port > 0 else {
            throw .listeningFailed(port: port, reason: "not a usable port")
        }

        let receiver = try SocketReceiver(port: port)
        let parser = BroadcastParser(
            stationID: stationID,
            hubSerialNumber: hubSerialNumber
        )

        return AsyncThrowingStream { continuation in
            receiver.start(
                queue: Self.queue,
                onDatagram: { data in
                    for broadcast in parser.parse(data) {
                        continuation.yield(broadcast)
                    }
                },
                onError: { reason in
                    continuation.finish(
                        throwing: TempestError.listeningFailed(
                            port: port,
                            reason: reason
                        )
                    )
                }
            )

            continuation.onTermination = { _ in
                receiver.stop()
            }
        }
    }
}

// A bound UDP socket. It receives from every source on the port, so the hub
// changing its source port doesn't make a new connection.
final class SocketReceiver: @unchecked Sendable {

    private let fd: Int32
    private let lock = NSLock()
    private var source: DispatchSourceRead?

    init(port: UInt16) throws(TempestError) {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else {
            throw .listeningFailed(port: port, reason: Self.reason(for: errno))
        }

        var reuse: Int32 = 1
        _ = setsockopt(
            fd,
            SOL_SOCKET,
            SO_REUSEADDR,
            &reuse,
            socklen_t(MemoryLayout<Int32>.size)
        )
        _ = setsockopt(
            fd,
            SOL_SOCKET,
            SO_REUSEPORT,
            &reuse,
            socklen_t(MemoryLayout<Int32>.size)
        )

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_ANY)

        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(
                    fd,
                    address,
                    socklen_t(MemoryLayout<sockaddr_in>.size)
                )
            }
        }
        guard bound == 0 else {
            let code = errno
            close(fd)
            throw .listeningFailed(port: port, reason: Self.reason(for: code))
        }

        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        self.fd = fd
    }

    func start(
        queue: DispatchQueue,
        onDatagram: @escaping @Sendable (Data) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) {
        let fd = self.fd
        let readSource = DispatchSource.makeReadSource(
            fileDescriptor: fd,
            queue: queue
        )

        readSource.setEventHandler { [weak self] in
            var buffer = [UInt8](repeating: 0, count: 65_535)

            while true {
                let count = buffer.withUnsafeMutableBytes { bytes in
                    recv(fd, bytes.baseAddress, bytes.count, 0)
                }

                if count > 0 {
                    onDatagram(Data(buffer[0..<count]))
                } else if count == 0 {
                    // A zero-length datagram is valid, and there's nothing to
                    // parse, so stay with the socket.
                    continue
                } else if errno == EAGAIN || errno == EWOULDBLOCK {
                    return
                } else if errno == EINTR {
                    continue
                } else {
                    let reason = Self.reason(for: errno)
                    self?.stop()
                    onError(reason)
                    return
                }
            }
        }

        readSource.setCancelHandler {
            close(fd)
        }

        lock.withLock {
            self.source = readSource
        }
        readSource.resume()
    }

    func stop() {
        let readSource = lock.withLock { () -> DispatchSourceRead? in
            let readSource = self.source
            self.source = nil
            return readSource
        }
        readSource?.cancel()
    }

    private static func reason(for code: Int32) -> String {
        String(cString: strerror(code))
    }
}
#endif
