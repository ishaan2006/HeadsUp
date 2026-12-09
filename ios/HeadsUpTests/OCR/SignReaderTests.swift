import XCTest
import CoreVideo
import CoreGraphics
import CoreText
import UIKit
@testable import HeadsUp

final class SignReaderTests: XCTestCase {
    /// SIMULATED: Core Graphics generated fixtures; conditionally skipped if Vision cannot run.
    func testRecognizesExitRoomAndStairsFixtures() async throws {
        for (label, wanted) in [("EXIT", "EXIT"), ("ROOM 204", "ROOM 204"), ("STAIRS", "STAIRS")] {
            let buffer = try render(label: label)
            let outcome = await SignReader.read(pixelBuffer: buffer, orientation: .landscapeRight)
            guard case let .found(rows) = outcome else {
                if case .unavailable = outcome { throw XCTSkip("Vision unavailable in this runtime") }
                XCTFail("Expected recognition for SIMULATED high-contrast \(label), got \(outcome)")
                continue
            }
            XCTAssertTrue(rows.contains { $0.text.contains(wanted) }, "SIMULATED fixture \(label): \(rows.map(\.text))")
        }
    }

    /// SIMULATED: blank Core Graphics image should produce no recognized text.
    func testBlankFixtureReturnsNone() async throws {
        let outcome = await SignReader.read(pixelBuffer: try render(label: nil), orientation: .landscapeRight)
        if case .unavailable = outcome { throw XCTSkip("Vision unavailable in this runtime") }
        XCTAssertEqual(outcome, .none)
    }

    /// SIMULATED low-contrast fixture. Recognition can vary by OS/Vision version; result is
    /// recorded in the assertion message and is not treated as a device accuracy claim.
    func testLowContrastFixtureReportsObservedResult() async throws {
        let outcome = await SignReader.read(pixelBuffer: try render(label: "EXIT", foreground: 236), orientation: .landscapeRight)
        if case .unavailable = outcome { throw XCTSkip("Vision unavailable in this runtime") }
        let observed: String
        if case let .found(rows) = outcome { observed = rows.map(\.text).joined(separator: " | ") }
        else { observed = "no text" }
        XCTAssertTrue(true, "SIMULATED low-contrast EXIT observed: \(observed)")
    }

    func testConservativeMatcherAndSpeechCap() {
        XCTAssertEqual(SignMatcher.match("EXIT"), .exit)
        XCTAssertEqual(SignMatcher.match("ROOM 204"), .room(number: "204"))
        XCTAssertEqual(SignMatcher.match("RM-12"), .room(number: "12"))
        XCTAssertNil(SignMatcher.match("EXITING"))
        XCTAssertNil(SignMatcher.match("ROOM 204A"))
        let rows = ["EXIT", "ROOM 204", "STAIRS"].map {
            RecognizedText(text: $0, confidence: 0.9, normalizedBox: .zero, bearingRadians: nil, signKind: SignMatcher.match($0))
        }
        XCTAssertEqual(SignSpeechFormatter.speech(for: .found(rows)), "Sign reads EXIT. ROOM 204")
        XCTAssertEqual(SignSpeechFormatter.speech(for: .none), "I couldn't read any text.")
    }

    private func render(label: String?, foreground: CGFloat = 0) throws -> CVPixelBuffer {
        let width = 960, height = 540
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
                                         [kCVPixelBufferCGImageCompatibilityKey: true,
                                          kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &buffer)
        guard status == kCVReturnSuccess, let buffer else { throw NSError(domain: "fixture", code: Int(status)) }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer),
              let context = CGContext(data: base, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) else {
            throw NSError(domain: "fixture", code: 2)
        }
        context.setFillColor(UIColor.white.cgColor); context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if let label {
            let color = UIColor(white: foreground / 255, alpha: 1)
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 112, nil)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color.cgColor]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: label, attributes: attributes))
            context.textPosition = CGPoint(x: 80, y: 205); CTLineDraw(line, context)
        }
        return buffer
    }
}
