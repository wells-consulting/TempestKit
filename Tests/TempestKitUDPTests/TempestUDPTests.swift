//
// TempestKitUDP
// Copyright 2026 Wells Consulting. MIT licensed.
//

#if canImport(Network)
import Darwin
import Foundation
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

    @Test("Broadcasts from a new source port still arrive")
    func changingSourcePorts() async throws {
        let port = UInt16.random(in: 50_000...60_000)
        let udp = TempestUDP(
            station: 1,
            hubSerialNumber: "HB-00000000",
            port: port
        )
        let stream = try udp.listen()

        let received = try await withThrowingTaskGroup(
            of: [TempestBroadcast].self
        ) { group in
            group.addTask {
                var received: [TempestBroadcast] = []
                for try await broadcast in stream {
                    received.append(broadcast)
                    if received.count == 2 { return received }
                }
                throw SendError()
            }
            group.addTask {
                try await Task.sleep(for: .seconds(2))
                throw SendError()
            }

            // The socket binds when the stream starts, so send once it's ready.
            try await Task.sleep(for: .milliseconds(100))
            try send(rainStart(timestamp: 1), to: port)
            try send(rainStart(timestamp: 2), to: port)

            let result = try await group.next() ?? []
            group.cancelAll()
            return result
        }

        #expect(received.count == 2)
    }

    private func rainStart(timestamp: Double) -> String {
        """
        {"serial_number":"SK-00000000","type":"evt_precip",\
        "hub_sn":"HB-00000000","ev":[\(timestamp)]}
        """
    }

    // A new socket for each call, so the two sends come from different source
    // ports, the way the hub sends them.
    private func send(_ payload: String, to port: UInt16) throws {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw SendError() }
        defer { close(fd) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, "127.0.0.1", &address.sin_addr) == 1 else {
            throw SendError()
        }

        let data = Data(payload.utf8)
        let sent = data.withUnsafeBytes { bytes in
            withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(
                        fd,
                        bytes.baseAddress,
                        bytes.count,
                        0,
                        $0,
                        socklen_t(MemoryLayout<sockaddr_in>.size)
                    )
                }
            }
        }
        guard sent == data.count else { throw SendError() }
    }
}

private struct SendError: Error {}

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
