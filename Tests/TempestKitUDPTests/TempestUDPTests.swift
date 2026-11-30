//
// TempestKitUDP
// Copyright 2026 Wells Consulting. MIT licensed.
//

#if canImport(Network)
import Foundation
import Network
import Testing

import TempestKit

@testable import TempestKitUDP

struct TempestUDPTests {

    @Test("Broadcasts come through the stream")
    func passesBroadcastsThrough() async throws {
        let rainStart = Date(timeIntervalSince1970: 1_795_042_900)
        let message = TempestBroadcast.rainStart(
            serialNumber: "SK-00000000",
            hubSerialNumber: "HB-00000000",
            date: rainStart
        )
        let udp = TempestUDP(source: FakeSource(messages: [message]))

        var received: [TempestBroadcast] = []
        for try await broadcast in try udp.listen() {
            received.append(broadcast)
        }
        #expect(received == [message])
    }

    @Test("A port of zero is refused")
    func portZero() {
        let udp = TempestUDP(station: 1, hubSerialNumber: "HB-00000000", port: 0)
        #expect(throws: TempestError.self) {
            _ = try udp.listen()
        }
    }

    @Test("A quiet source is let go")
    func idleSourceIsDropped() {
        let open = OpenConnections(idleFor: 60, limit: 8)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let quiet = NWConnection(
            to: .hostPort(host: "127.0.0.1", port: 9),
            using: .udp
        )
        let active = NWConnection(
            to: .hostPort(host: "127.0.0.1", port: 9),
            using: .udp
        )

        open.add(quiet, at: now)
        open.add(active, at: now.addingTimeInterval(10))
        open.touch(active, at: now.addingTimeInterval(30))
        open.sweep(at: now.addingTimeInterval(61))

        #expect(open.count == 1)
        open.cancelAll()
    }

    @Test("A flood keeps only the newest sources")
    func floodIsCapped() {
        let open = OpenConnections(idleFor: 3_600, limit: 2)
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        for offset in 0..<3 {
            let connection = NWConnection(
                to: .hostPort(host: "127.0.0.1", port: 9),
                using: .udp
            )
            open.add(connection, at: now.addingTimeInterval(TimeInterval(offset)))
        }

        #expect(open.count == 2)
        open.cancelAll()
    }
}

private struct FakeSource: BroadcastSource {

    let messages: [TempestBroadcast]

    func broadcasts() throws(TempestError) -> AsyncThrowingStream<TempestBroadcast, any Error> {
        AsyncThrowingStream { continuation in
            for message in messages {
                continuation.yield(message)
            }
            continuation.finish()
        }
    }
}
#endif
