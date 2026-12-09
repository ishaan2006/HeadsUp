import XCTest

/// Real-device trial driver. Launches the app with the same arguments a coordinator would pass, accepts system
/// permission prompts (Local Network, Bluetooth, Camera) via Springboard, and waits while the app's own
/// -autoQuery hook performs lookups. Evidence is the app's SessionLog plus the backend's request log.
/// Configure via environment variables on the test runner: HEADSUP_BACKEND_URL, HEADSUP_AUTOQUERY_LABEL,
/// HEADSUP_AUTOQUERY_REPEAT, HEADSUP_TRIAL_SECONDS.
final class DeviceTrialUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func acceptSystemAlerts(timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let alert = springboard.alerts.firstMatch
            if alert.waitForExistence(timeout: 1) {
                for title in ["Allow", "OK", "Allow While Using App", "Allow Once"] where alert.buttons[title].exists {
                    print("HEADSUP_UITEST accepting alert '\(alert.label)' with '\(title)'")
                    alert.buttons[title].tap(); break
                }
            }
        }
    }

    func testDeviceTrial() throws {
        let env = ProcessInfo.processInfo.environment
        let backend = env["HEADSUP_BACKEND_URL"] ?? "http://10.157.186.101:8000"
        let label = env["HEADSUP_AUTOQUERY_LABEL"] ?? "chair"
        let repeatCount = env["HEADSUP_AUTOQUERY_REPEAT"] ?? "3"
        let seconds = TimeInterval(env["HEADSUP_TRIAL_SECONDS"] ?? "40") ?? 40
        let app = XCUIApplication()
        app.launchArguments = ["-backendURL", backend, "-autoQuery", label, "-autoQueryDelay", "8",
                               "-autoQueryRepeat", repeatCount, "-autoQueryInterval", "6"]
        app.launch()
        acceptSystemAlerts(timeout: 10)
        // Trigger a lookup through the real button too, once permissions are settled.
        let find = app.buttons["findObjectButton"]
        if find.waitForExistence(timeout: 5) { find.tap() }
        acceptSystemAlerts(timeout: seconds)
        XCTAssertTrue(app.state == .runningForeground)
    }
}
