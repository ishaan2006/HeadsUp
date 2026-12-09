import XCTest
@testable import HeadsUp

final class SimulationLaunchOptionsTests: XCTestCase {
    func testDefaultsAndBackendOverride() {
        let options = SimulationLaunchOptions(arguments: ["HeadsUp", "-backendURL", "http://127.0.0.1:8020"])
        XCTAssertNil(options.autoQueryLabel); XCTAssertEqual(options.autoQueryDelay, 6)
        XCTAssertEqual(options.autoQueryRepeat, 1); XCTAssertEqual(options.autoQueryInterval, 8)
        XCTAssertEqual(options.backendURL, "http://127.0.0.1:8020")
    }

    func testConfiguredAutoQuery() {
        let options = SimulationLaunchOptions(arguments: ["-autoQuery", "chair", "-autoQueryDelay", "2.5", "-autoQueryRepeat", "3", "-autoQueryInterval", "9"])
        XCTAssertEqual(options.autoQueryLabel, "chair"); XCTAssertEqual(options.autoQueryDelay, 2.5)
        XCTAssertEqual(options.autoQueryRepeat, 3); XCTAssertEqual(options.autoQueryInterval, 9)
    }

    func testInvalidValuesFallBackAndBoundRepeatCount() {
        let invalid = SimulationLaunchOptions(arguments: ["-autoQuery", " ", "-autoQueryDelay", "nan", "-autoQueryRepeat", "0", "-autoQueryInterval", "-4"])
        XCTAssertNil(invalid.autoQueryLabel); XCTAssertEqual(invalid.autoQueryDelay, 6)
        XCTAssertEqual(invalid.autoQueryRepeat, 1); XCTAssertEqual(invalid.autoQueryInterval, 8)
        let bounded = SimulationLaunchOptions(arguments: ["-autoQuery", "chair", "-autoQueryRepeat", "500"])
        XCTAssertEqual(bounded.autoQueryLabel, "chair"); XCTAssertEqual(bounded.autoQueryRepeat, 100)
    }
}
