import Foundation

public enum BeltWireState: UInt8, Equatable { case ready = 0, near = 1, floorChange = 2, uncertain = 3, muted = 4 }
public enum BeltButtonEvent: UInt8, Equatable { case findObject = 1 }
public enum BeltBLEEvent: Equatable { case state(BeltWireState), button(BeltButtonEvent), heartbeat(UInt32), linkLost }

/// Pure byte and freshness logic. A heartbeat timestamp is an uptime counter, not a wall clock.
public struct BeltBLEParser {
    public let staleAfter: TimeInterval
    private(set) public var lastHeartbeatAt: TimeInterval?
    public private(set) var lastState: BeltWireState?
    private var markedLost = false

    public init(staleAfter: TimeInterval = 3) { self.staleAfter = staleAfter }

    public mutating func parseState(_ data: Data) -> BeltBLEEvent? {
        guard data.count == 1, let raw = data.first, let value = BeltWireState(rawValue: raw) else { return nil }
        lastState = value
        return .state(value)
    }
    public func parseButton(_ data: Data) -> BeltBLEEvent? {
        guard data.count == 1, let raw = data.first, let value = BeltButtonEvent(rawValue: raw) else { return nil }
        return .button(value)
    }
    public mutating func parseHeartbeat(_ data: Data, receivedAt: TimeInterval) -> BeltBLEEvent? {
        guard data.count == 4 else { return nil }
        let value = data.enumerated().reduce(UInt32(0)) { $0 | (UInt32($1.element) << (8 * $1.offset)) }
        lastHeartbeatAt = receivedAt
        markedLost = false
        return .heartbeat(value)
    }
    public mutating func checkStale(now: TimeInterval) -> BeltBLEEvent? {
        guard let lastHeartbeatAt, now - lastHeartbeatAt > staleAfter, !markedLost else { return nil }
        markedLost = true
        return .linkLost
    }
    public func age(now: TimeInterval) -> TimeInterval? { lastHeartbeatAt.map { max(0, now - $0) } }
}
