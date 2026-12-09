import XCTest
@testable import HeadsUp

final class HazardLogicTests: XCTestCase {
    private func cells(_ center: Double?, others: Double? = 2.5) -> [DepthCell] {
        // central-column cells: top/middle/bottom are positions 1,4,7.
        var values = Array(repeating: DepthCell(meters: others, confidence: 2), count: 9)
        values[1] = DepthCell(meters: center, confidence: 2)
        values[4] = DepthCell(meters: center, confidence: 2)
        values[7] = DepthCell(meters: others, confidence: 2)
        return values
    }

    func testUnknownAndStaleDataDoNotBecomeTrackingOrReassuring() {
        var estimator = HazardEstimator()
        let invalid = Array(repeating: DepthCell(meters: .nan, confidence: 0), count: 9)
        XCTAssertEqual(estimator.process(invalid, timestamp: 1).state, .sensorUncertain)
        XCTAssertEqual(estimator.process(cells(2.0), timestamp: 2, now: 3).state, .sensorUncertain)
    }

    func testDepthFreshnessTimeout() {
        XCTAssertFalse(DepthFreshness.isStale(lastFrameAge: 0.5))
        XCTAssertTrue(DepthFreshness.isStale(lastFrameAge: 0.501))
        XCTAssertTrue(DepthFreshness.isStale(lastFrameAge: .infinity))
    }

    func testIsolatedNearPixelDoesNotTriggerPatch() {
        var estimator = HazardEstimator()
        var sample = cells(2.5)
        sample[4] = DepthCell(meters: 0.5, confidence: 2)
        let result = estimator.process(sample, timestamp: 1)
        XCTAssertEqual(result.state, .tracking)
        XCTAssertNil(result.nearestMeters)
    }

    func testStationaryNearPatchDoesNotBecomeUrgent() {
        var estimator = HazardEstimator()
        _ = estimator.process(cells(1.0), timestamp: 1)
        let result = estimator.process(cells(1.0), timestamp: 1.1)
        XCTAssertEqual(result.state, .tracking)
        XCTAssertNil(result.timeToContact)
    }

    func testApproachingPersistentPatchProducesCautionAndUrgent() {
        var estimator = HazardEstimator()
        _ = estimator.process(cells(1.5), timestamp: 1)
        let caution = estimator.process(cells(1.35), timestamp: 1.2)
        XCTAssertEqual(caution.state, .caution)
        let urgent = estimator.process(cells(1.0), timestamp: 1.4)
        XCTAssertEqual(urgent.state, .urgent)
    }

    func testCoverageThresholdAndPauseResume() {
        var estimator = HazardEstimator()
        let sparse = Array(repeating: DepthCell(meters: nil, confidence: 0), count: 9)
        XCTAssertEqual(estimator.process(sparse, timestamp: 1).state, .sensorUncertain)
        estimator.pause()
        XCTAssertEqual(estimator.process(cells(1.0), timestamp: 2).state, .paused)
        estimator.resume()
        XCTAssertEqual(estimator.process(cells(2.0), timestamp: 3).state, .tracking)
    }

    func testHorizontalOrientationMapping() {
        XCTAssertEqual(GeometryMapper.normalizedBearingX(0.2, mirrored: false), 0.2, accuracy: 0.0001)
        XCTAssertEqual(GeometryMapper.normalizedBearingX(0.2, mirrored: true), 0.8, accuracy: 0.0001)
        XCTAssertEqual(GeometryMapper.normalizedBearingX(-2, mirrored: false), 0)
    }
}

final class PortraitMappingTests: XCTestCase {
    func testRawBottomRowMapsToPortraitLeftColumn() {
        var raw = Array(repeating: DepthCell(meters: 2, confidence: 2), count: 9)
        for c in 0..<3 { raw[2 * 3 + c] = DepthCell(meters: 0.5, confidence: 2) } // raw bottom row near
        let p = DepthProvider.portraitCells(fromRaw: raw)
        for r in 0..<3 { XCTAssertEqual(p[r * 3 + 0].meters, 0.5) }               // portrait left column near
        for r in 0..<3 { XCTAssertEqual(p[r * 3 + 2].meters, 2) }
    }
    func testRawTopRowMapsToPortraitRightColumn() {
        var raw = Array(repeating: DepthCell(meters: 2, confidence: 2), count: 9)
        for c in 0..<3 { raw[c] = DepthCell(meters: 0.5, confidence: 2) }
        let p = DepthProvider.portraitCells(fromRaw: raw)
        for r in 0..<3 { XCTAssertEqual(p[r * 3 + 2].meters, 0.5) }
    }
}
