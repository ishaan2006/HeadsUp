import XCTest
@testable import HeadsUp

final class BeltBLEParserTests: XCTestCase {
    func testStateAndInvalidStateBytes() {
        var parser = BeltBLEParser()
        XCTAssertEqual(parser.parseState(Data([1])), .state(.near))
        XCTAssertNil(parser.parseState(Data([9])))
        XCTAssertNil(parser.parseState(Data([1, 0])))
    }
    func testButtonEvent() {
        let parser = BeltBLEParser()
        XCTAssertEqual(parser.parseButton(Data([1])), .button(.findObject))
        XCTAssertNil(parser.parseButton(Data([2])))
    }
    func testHeartbeatFreshnessAndStaleTransition() {
        var parser = BeltBLEParser()
        XCTAssertEqual(parser.parseHeartbeat(Data([0x78, 0x56, 0x34, 0x12]), receivedAt: 10), .heartbeat(0x12345678))
        XCTAssertNil(parser.checkStale(now: 12.9))
        XCTAssertEqual(parser.checkStale(now: 13.1), .linkLost)
        XCTAssertNil(parser.checkStale(now: 14))
        _ = parser.parseHeartbeat(Data([1, 0, 0, 0]), receivedAt: 15)
        XCTAssertNil(parser.checkStale(now: 16))
    }
}
