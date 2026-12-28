// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Network
import SolarCore

/// Reads a Victron GX device over Modbus TCP on the local network. It only reads; no register is ever written.
actor GXClient {
    enum Failure: LocalizedError {
        case unreachable, silent, answer
        var errorDescription: String? {
            switch self {
            case .unreachable: "Cannot reach that address. Check that both devices are on the same network, that Modbus TCP is on in the GX menu, and that HeliosFlow may use the local network."
            case .silent: "The device did not answer in time."
            case .answer: "The device answered, but not with the values of a GX system."
            }
        }
    }

    static func read(host: String, port: UInt16) async throws -> LiveReading {
        guard let p = NWEndpoint.Port(rawValue: port) else { throw Failure.unreachable }
        let c = NWConnection(host: NWEndpoint.Host(host), port: p, using: .tcp)
        defer { c.cancel() }
        return try await withThrowingTaskGroup(of: LiveReading.self) { g in
            g.addTask {
                try await open(c)
                do {
                    let battery = try await registers(c, 1, 840, 4), pv = try await registers(c, 2, 850, 1), load = try await registers(c, 3, 817, 3)
                    guard let r = VictronGX.reading(battery: battery, pv: pv, load: load) else { throw Failure.answer }
                    return r
                } catch is Modbus.Failure { throw Failure.answer }
            }
            // Cancelling the connection wakes the reader, so the group always ends.
            g.addTask { try await Task.sleep(for: .seconds(6)); c.cancel(); throw Failure.silent }
            defer { g.cancelAll() }
            return try await g.next()!
        }
    }

    private static func open(_ c: NWConnection) async throws {
        let once = Once()
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
            c.stateUpdateHandler = { s in
                switch s {
                case .ready: if once.first() { k.resume() }
                case .failed, .cancelled: if once.first() { k.resume(throwing: Failure.unreachable) }
                case .waiting: if once.first() { c.cancel(); k.resume(throwing: Failure.unreachable) }
                default: break
                }
            }
            c.start(queue: .global())
        }
    }
    private static func registers(_ c: NWConnection, _ id: UInt16, _ address: UInt16, _ count: UInt16) async throws -> [UInt16] {
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
            c.send(content: Data(Modbus.tcpRead(transaction: id, unit: VictronGX.unit, address: address, count: count)), completion: .contentProcessed { e in if let e { k.resume(throwing: e) } else { k.resume() } })
        }
        let head = try await receive(c, 6), length = Int(head[4]) << 8 | Int(head[5])
        guard (3...260).contains(length) else { throw Failure.answer }
        let body = try await receive(c, length)
        return try Modbus.tcpRegisters(head + body, transaction: id, count: Int(count))
    }
    private static func receive(_ c: NWConnection, _ n: Int) async throws -> [UInt8] {
        try await withCheckedThrowingContinuation { k in
            c.receive(minimumIncompleteLength: n, maximumLength: n) { d, _, _, _ in if let d, d.count == n { k.resume(returning: Array(d)) } else { k.resume(throwing: Failure.silent) } }
        }
    }
    private final class Once: @unchecked Sendable { private let l = NSLock(); private var done = false; func first() -> Bool { l.withLock { defer { done = true }; return !done } } }
}
