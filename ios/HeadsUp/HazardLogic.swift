import Foundation

public enum HazardState: String, Equatable {
    case tracking = "TRACKING"
    case caution = "CAUTION"
    case urgent = "URGENT"
    case sensorUncertain = "SENSOR_UNCERTAIN"
    case paused = "PAUSED"
}

/// One cell in a row-major 3×3 depth analysis grid. Missing values are unknown.
public struct DepthCell: Equatable {
    public let meters: Double?
    public let confidence: Int

    public init(meters: Double?, confidence: Int) {
        self.meters = meters
        self.confidence = confidence
    }
}

public struct HazardReading: Equatable {
    public let state: HazardState
    public let validCoverage: Double
    public let nearestMeters: Double?
    public let closingMetersPerSecond: Double?
    public let timeToContact: Double?
}

/// Deterministic state estimator, independent of ARKit and audio hardware.
/// A caution/urgent state requires a persistent connected near patch and credible approach rate.
public struct HazardEstimator {
    public var nearThresholdMeters = 1.6
    public var minimumCoverage = 0.4
    public var staleAfterSeconds = 0.5
    public var minimumClosingSpeed = 0.2
    public var cautionTTC = 3.0
    public var urgentTTC = 1.5

    private var history: [(time: TimeInterval, distance: Double)] = []
    private var nearPatchFrames = 0
    private var resetFrames = 0
    private var lastTime: TimeInterval?
    private var paused = false

    public init() {}

    public mutating func pause() { paused = true; history.removeAll(); nearPatchFrames = 0 }
    public mutating func resume() { paused = false; resetFrames = 0 }

    public mutating func process(_ cells: [DepthCell], timestamp: TimeInterval, now: TimeInterval? = nil) -> HazardReading {
        if paused { return HazardReading(state: .paused, validCoverage: 0, nearestMeters: nil, closingMetersPerSecond: nil, timeToContact: nil) }
        guard cells.count == 9 else { return uncertain(coverage: 0) }
        if let lastTime, timestamp <= lastTime { return uncertain(coverage: 0) }
        self.lastTime = timestamp
        let age = max(0, (now ?? timestamp) - timestamp)
        let valid = cells.compactMap { cell -> Double? in
            guard cell.confidence >= 1, let d = cell.meters, d.isFinite, d >= 0.35, d <= 4.0 else { return nil }
            return d
        }
        let coverage = Double(valid.count) / 9
        guard age <= staleAfterSeconds, coverage >= minimumCoverage else { return uncertain(coverage: coverage) }

        // Only the central column is the forward corridor. Components use 4-neighbor adjacency;
        // isolated noisy pixels cannot trigger a warning.
        let corridor = [1, 4, 7]
        let near = Set(corridor.filter { index in
            guard cells[index].confidence >= 1, let d = cells[index].meters else { return false }
            return d.isFinite && d >= 0.35 && d <= nearThresholdMeters
        })
        let connected = near.count >= 2 && ((near.contains(1) && near.contains(4)) || (near.contains(4) && near.contains(7)))
        let nearest = connected ? near.compactMap { cells[$0].meters }.min() : nil
        guard let nearest else {
            nearPatchFrames = 0
            resetFrames += 1
            if resetFrames >= 2 { history.removeAll() }
            return HazardReading(state: .tracking, validCoverage: coverage, nearestMeters: nil, closingMetersPerSecond: nil, timeToContact: nil)
        }
        resetFrames = 0
        nearPatchFrames += 1
        history.append((timestamp, nearest))
        history = history.filter { timestamp - $0.time <= 0.6 }
        let closing: Double? = history.count >= 2 ? (history.first!.distance - history.last!.distance) / (history.last!.time - history.first!.time) : nil
        let ttc: Double? = if let closing, closing >= minimumClosingSpeed { nearest / closing } else { nil }
        guard nearPatchFrames >= 2, let ttc else {
            return HazardReading(state: .tracking, validCoverage: coverage, nearestMeters: nearest, closingMetersPerSecond: closing, timeToContact: ttc)
        }
        let state: HazardState = ttc < urgentTTC ? .urgent : (ttc < cautionTTC ? .caution : .tracking)
        return HazardReading(state: state, validCoverage: coverage, nearestMeters: nearest, closingMetersPerSecond: closing, timeToContact: ttc)
    }

    private func uncertain(coverage: Double) -> HazardReading {
        HazardReading(state: .sensorUncertain, validCoverage: coverage, nearestMeters: nil, closingMetersPerSecond: nil, timeToContact: nil)
    }
}

public enum GeometryMapper {
    /// Maps a normalized image x coordinate through a horizontal mirror, if the captured image was mirrored.
    public static func normalizedBearingX(_ x: Double, mirrored: Bool) -> Double {
        let bounded = min(1, max(0, x))
        return mirrored ? 1 - bounded : bounded
    }
}
