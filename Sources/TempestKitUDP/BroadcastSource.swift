//
// TempestKitUDP
// Copyright 2026 Wells Consulting. MIT licensed.
//

#if canImport(Network)
import Foundation
import Network
import TempestKit

// Feeds the public stream. Split out so tests can hand `TempestUDP` readings
// without opening a socket.
protocol BroadcastSource: Sendable {

    func broadcasts() throws(TempestError) -> AsyncThrowingStream<TempestBroadcast, any Error>
}

struct UDPBroadcasts: BroadcastSource {

    let stationID: WeatherStation.ID
    let hubSerialNumber: String
    let port: UInt16

    // One queue for every listener in the process. A callback does a small
    // JSON decode and gets out of the way.
    private static let queue = DispatchQueue(label: "TempestKitUDP")

    func broadcasts() throws(TempestError) -> AsyncThrowingStream<TempestBroadcast, any Error> {
        guard port > 0, let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw .listeningFailed(port: port, reason: "not a usable port")
        }

        let parameters = NWParameters.udp
        parameters.allowLocalEndpointReuse = true

        let listener: NWListener
        do {
            listener = try NWListener(using: parameters, on: nwPort)
        } catch {
            throw .listeningFailed(port: port, reason: error.localizedDescription)
        }

        let parser = BroadcastParser(stationID: stationID, hubSerialNumber: hubSerialNumber)
        let open = OpenConnections()

        return AsyncThrowingStream { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .failed(let error):
                    continuation.finish(throwing: TempestError.listeningFailed(
                        port: port,
                        reason: error.localizedDescription
                    ))
                case .cancelled:
                    continuation.finish()
                default:
                    break
                }
            }

            listener.newConnectionHandler = { connection in
                open.add(connection)
                let receiver = Receiver(
                    connection: connection,
                    parser: parser,
                    open: open,
                    queue: UDPBroadcasts.queue
                ) { broadcast in
                    continuation.yield(broadcast)
                }
                receiver.start()
            }

            continuation.onTermination = { _ in
                // The listener holds these closures and the closures hold the
                // continuation, so the loop has to be broken before letting go.
                listener.newConnectionHandler = nil
                listener.stateUpdateHandler = nil
                listener.cancel()
                open.cancelAll()
            }

            listener.start(queue: UDPBroadcasts.queue)
        }
    }
}

// The hub gets a connection per source address, and the listener doesn't close
// them when it stops, so we keep them here and cancel them on the way out.
//
// A hub can send from a new source port for each broadcast, and then every
// message is a new connection. Keeping them all ties up a network flow each;
// once the system's flow table fills, the app can't open any connection,
// including its forecast's. So an idle connection is dropped after a minute,
// and a flood keeps only the newest few.
final class OpenConnections: @unchecked Sendable {

    private struct Entry {
        let connection: NWConnection
        var lastHeard: Date
    }

    /// How long a source can be quiet before its connection is dropped.
    let idleFor: TimeInterval
    /// The most connections kept when messages arrive faster than they age out.
    let limit: Int

    // The lock covers the dictionary
    private let lock = NSLock()
    private var connections: [ObjectIdentifier: Entry] = [:]

    init(idleFor: TimeInterval = 60, limit: Int = 64) {
        self.idleFor = idleFor
        self.limit = limit
    }

    var count: Int {
        lock.withLock { connections.count }
    }

    func add(_ connection: NWConnection, at now: Date = .now) {
        var cancelled: [NWConnection] = []

        lock.withLock {
            connections[ObjectIdentifier(connection)] = Entry(
                connection: connection,
                lastHeard: now
            )
            dropIdle(at: now, into: &cancelled)
            dropOldestOverTheLimit(into: &cancelled)
        }

        for connection in cancelled {
            connection.cancel()
        }
    }

    func touch(_ connection: NWConnection, at now: Date = .now) {
        lock.withLock {
            connections[ObjectIdentifier(connection)]?.lastHeard = now
        }
    }

    func remove(_ connection: NWConnection) {
        lock.withLock {
            connections[ObjectIdentifier(connection)] = nil
        }
    }

    /// Drops every connection that has been quiet for `idleFor`. Callable on
    /// its own so a listener that has stopped hearing anything still lets go.
    func sweep(at now: Date = .now) {
        var cancelled: [NWConnection] = []

        lock.withLock {
            dropIdle(at: now, into: &cancelled)
        }

        for connection in cancelled {
            connection.cancel()
        }
    }

    func cancelAll() {
        let all = lock.withLock {
            let all = Array(connections.values.map(\.connection))
            connections.removeAll()
            return all
        }
        for connection in all {
            connection.cancel()
        }
    }

    /// The lock is held by the caller.
    private func dropIdle(at now: Date, into cancelled: inout [NWConnection]) {
        for (id, entry) in connections
        where now.timeIntervalSince(entry.lastHeard) >= idleFor {
            connections[id] = nil
            cancelled.append(entry.connection)
        }
    }

    /// The lock is held by the caller.
    private func dropOldestOverTheLimit(into cancelled: inout [NWConnection]) {
        guard connections.count > limit else { return }

        let overflow = connections.count - limit
        let oldest = connections
            .sorted { $0.value.lastHeard < $1.value.lastHeard }
            .prefix(overflow)

        for (id, entry) in oldest {
            connections[id] = nil
            cancelled.append(entry.connection)
        }
    }
}

private final class Receiver: Sendable {

    private let connection: NWConnection
    private let parser: BroadcastParser
    private let open: OpenConnections
    private let queue: DispatchQueue
    private let yield: @Sendable (TempestBroadcast) -> Void

    init(
        connection: NWConnection,
        parser: BroadcastParser,
        open: OpenConnections,
        queue: DispatchQueue,
        yield: @escaping @Sendable (TempestBroadcast) -> Void
    ) {
        self.connection = connection
        self.parser = parser
        self.open = open
        self.queue = queue
        self.yield = yield
    }

    func start() {
        connection.stateUpdateHandler = { [self] state in
            if case .failed = state {
                stop()
            }
        }
        connection.start(queue: queue)
        receive()
    }

    // Every datagram needs another receive, so this calls itself. The stack
    // doesn't grow because each call comes back through the callback.
    private func receive() {
        connection.receiveMessage { [self] data, _, _, error in
            if let data {
                open.touch(connection)
                for broadcast in parser.parse(data) {
                    yield(broadcast)
                }
            }
            if error == nil {
                receive()
            } else {
                stop()
            }
        }
    }

    private func stop() {
        open.remove(connection)
        connection.cancel()
    }
}
#endif
