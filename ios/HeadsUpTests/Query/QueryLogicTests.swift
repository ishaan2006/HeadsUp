import XCTest
import CoreVideo
@testable import HeadsUp

final class QueryLogicTests: XCTestCase {
    func testPortraitMappingAndBearingSigns() throws {
        let t = try UprightImageTransform(nativeWidth: 1920, nativeHeight: 1080, orientation: .portrait)
        XCTAssertEqual(t.uprightWidth, 1080)
        XCTAssertEqual(t.uprightHeight, 1920)
        let left = t.nativePoint(normalizedX: 0.2, normalizedY: 0.5)
        let right = t.nativePoint(normalizedX: 0.8, normalizedY: 0.5)
        XCTAssertGreaterThan(left.y, 540)
        XCTAssertLessThan(right.y, 540)
        XCTAssertLessThan(try t.bearingRadians(normalizedX: 0.2, fx: 1000, fy: 1000, principalX: 960, principalY: 540), 0)
        XCTAssertGreaterThan(try t.bearingRadians(normalizedX: 0.8, fx: 1000, fy: 1000, principalX: 960, principalY: 540), 0)
        XCTAssertEqual(try t.bearingRadians(normalizedX: 0.5, fx: 1000, fy: 1000, principalX: 960, principalY: 540), 0, accuracy: 0.0001)
    }

    func testLandscapeMappingAndDepthResolutionMapping() throws {
        let t = try UprightImageTransform(nativeWidth: 1920, nativeHeight: 1080, orientation: .landscapeRight)
        XCTAssertEqual(t.nativePoint(normalizedX: 0.25, normalizedY: 0.75), CGPoint(x: 480, y: 810))
        XCTAssertEqual(t.depthPoint(normalizedX: 0.25, normalizedY: 0.75, depthWidth: 256, depthHeight: 192), CGPoint(x: 64, y: 144))
    }

    func testStrictResponseValidation() throws {
        let valid = Data(#"{"objects":[{"label":"chair","conf":0.8,"cx":0.5,"cy":0.5,"w":0.4,"h":0.6}],"ms":8}"#.utf8)
        let response = try JSONDecoder().decode(QueryResponse.self, from: valid)
        XCTAssertEqual(QueryResponseValidator.validate(response)?.count, 1)
        let outside = Data(#"{"objects":[{"label":"chair","conf":0.8,"cx":0.1,"cy":0.5,"w":0.4,"h":0.6}],"ms":8}"#.utf8)
        let invalid = try JSONDecoder().decode(QueryResponse.self, from: outside)
        XCTAssertNil(QueryResponseValidator.validate(invalid))
        let empty = try JSONDecoder().decode(QueryResponse.self, from: Data(#"{"objects":[],"ms":0}"#.utf8))
        XCTAssertEqual(QueryResponseValidator.validate(empty), [])
        let nonfinite = QueryBox(label: "door", conf: .infinity, cx: 0.5, cy: 0.5, w: 0.2, h: 0.2)
        XCTAssertNil(QueryResponseValidator.validate(QueryResponse(objects: [nonfinite], ms: 0)))
    }

    func testDoorwayEdgeSamplingOmitsUncertainDistance() throws {
        let t = try UprightImageTransform(nativeWidth: 100, nativeHeight: 100, orientation: .landscapeRight)
        let depth = try makeBuffer(width: 100, height: 100, format: kCVPixelFormatType_DepthFloat32)
        let confidence = try makeBuffer(width: 100, height: 100, format: kCVPixelFormatType_OneComponent8)
        fill(depth: depth, confidence: confidence, { x, y in
            // Simulate an open doorway: center is far background, edge bands have inconsistent frame depths.
            if x < 35 { return (1.0, 2) }
            if x > 65 { return (3.0, 2) }
            return (6.0, 2)
        })
        let box = QueryBox(label: "doorway", conf: 0.9, cx: 0.5, cy: 0.5, w: 0.8, h: 0.8)
        let estimate = QueryDepthSampler.estimate(box: box, transform: t, depth: depth, confidence: confidence, doorway: true)
        XCTAssertNil(estimate.meters)
        XCTAssertGreaterThan(estimate.coverage, 0.5)
    }

    func testDoorwayWithFarBackgroundAndOneUnobservedFrameEdgeHasNoDistance() throws {
        let t = try UprightImageTransform(nativeWidth: 100, nativeHeight: 100, orientation: .landscapeRight)
        let depth = try makeBuffer(width: 100, height: 100, format: kCVPixelFormatType_DepthFloat32)
        let confidence = try makeBuffer(width: 100, height: 100, format: kCVPixelFormatType_OneComponent8)
        fill(depth: depth, confidence: confidence, { x, _ in
            if x < 30 { return (1.2, 2) }       // left frame band
            if x > 70 { return (6.0, 0) }        // missing right frame; center is far background
            return (6.0, 2)
        })
        let box = QueryBox(label: "doorway", conf: 0.9, cx: 0.5, cy: 0.5, w: 0.8, h: 0.8)
        let estimate = QueryDepthSampler.estimate(box: box, transform: t, depth: depth, confidence: confidence, doorway: true)
        XCTAssertNil(estimate.meters)
    }

    func testSpeechIsBoundedAndNonReassuring() {
        let long = String(repeating: "chair", count: 40)
        XCTAssertLessThanOrEqual(QuerySpeechFormatter.identified(label: long, direction: "ahead", distanceMeters: 2).count, 100)
        XCTAssertEqual(QuerySpeechFormatter.results([]), "I couldn't identify that object.")
        let result = QuerySpeechFormatter.results([
            (label: "chair", direction: "ahead", distance: 2),
            (label: "doorway", direction: "slightly right", distance: nil),
            (label: "person", direction: "left", distance: 1)
        ])
        XCTAssertFalse(result.contains("person"))
        XCTAssertTrue(result.contains("doorway"))
    }

    func testQueryOutcomeFormattingAndNames() {
        XCTAssertEqual(QueryResultFormatter.speech(for: .networkUnavailable, target: "chair"), "Object lookup unavailable.")
        XCTAssertEqual(QueryResultFormatter.speech(for: .noConfidentDetection, target: "exit sign"), "I couldn't identify an exit sign.")
        XCTAssertEqual(QueryResultFormatter.speech(for: .identified(label: "doorway", direction: "slightly right", distanceMeters: nil), target: "doorway"), "doorway slightly right")
        XCTAssertEqual(QueryResultFormatter.outcomeName(.noConfidentDetection), "no_confident_detection")
        XCTAssertEqual(QueryResultFormatter.outcomeName(.identified(label: "chair", direction: "ahead", distanceMeters: 1)), "identified")
    }

    func testNetworkFailureIsDistinctFromEmptyDetection() {
        XCTAssertNotEqual(QueryResultFormatter.outcomeName(.networkUnavailable), QueryResultFormatter.outcomeName(.noConfidentDetection))
        XCTAssertEqual(QueryResultFormatter.speech(for: .noConfidentDetection, target: "chair"), "I couldn't identify a chair.")
    }

    private func makeBuffer(width: Int, height: Int, format: OSType) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, format,
                                         [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        guard status == kCVReturnSuccess, let buffer else { throw NSError(domain: "test", code: Int(status)) }
        return buffer
    }

    private func fill(depth: CVPixelBuffer, confidence: CVPixelBuffer, _ value: (Int, Int) -> (Float, UInt8)) {
        CVPixelBufferLockBaseAddress(depth, []); CVPixelBufferLockBaseAddress(confidence, [])
        defer { CVPixelBufferUnlockBaseAddress(confidence, []); CVPixelBufferUnlockBaseAddress(depth, []) }
        let width = CVPixelBufferGetWidth(depth), height = CVPixelBufferGetHeight(depth)
        let db = CVPixelBufferGetBaseAddress(depth)!, cb = CVPixelBufferGetBaseAddress(confidence)!
        for y in 0..<height {
            let d = db.advanced(by: y * CVPixelBufferGetBytesPerRow(depth)).assumingMemoryBound(to: Float.self)
            let c = cb.advanced(by: y * CVPixelBufferGetBytesPerRow(confidence)).assumingMemoryBound(to: UInt8.self)
            for x in 0..<width { let v = value(x, y); d[x] = v.0; c[x] = v.1 }
        }
    }
}
