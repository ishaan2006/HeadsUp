import Foundation
import Vision
import CoreVideo
import ImageIO
import UIKit

public struct RecognizedText: Equatable {
    public let text: String
    public let confidence: Float
    /// Vision coordinates: normalized, origin at lower left.
    public let normalizedBox: CGRect
    public let bearingRadians: Double?
    public let signKind: SignKind?
}

public enum SignKind: Equatable {
    case exit
    case room(number: String)
}

public enum SignReadOutcome: Equatable {
    case found([RecognizedText])
    case none
    case unavailable(reason: String)
}

public enum SignReader {
    /// Recognizes text from a caller-owned frozen image buffer. Vision runs locally and
    /// does not retain or persist the image after this call.
    public static func read(pixelBuffer: CVPixelBuffer, orientation: UIInterfaceOrientation,
                            minimumConfidence: Float = 0.5) async -> SignReadOutcome {
        guard CVPixelBufferGetWidth(pixelBuffer) > 0, CVPixelBufferGetHeight(pixelBuffer) > 0 else {
            return .unavailable(reason: "Invalid image")
        }
        let threshold = min(1, max(0, minimumConfidence))
        let cgOrientation = imageOrientation(orientation)
        return await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.minimumTextHeight = 0.015
            do {
                try VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: cgOrientation).perform([request])
                let rows = (request.results ?? []).compactMap { observation -> RecognizedText? in
                    guard let candidate = observation.topCandidates(1).first, candidate.confidence >= threshold else { return nil }
                    let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    guard !text.isEmpty else { return nil }
                    let bearing = Self.bearing(centerX: Double(observation.boundingBox.midX), orientation: orientation,
                                               width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
                    return RecognizedText(text: text, confidence: candidate.confidence,
                                          normalizedBox: observation.boundingBox, bearingRadians: bearing,
                                          signKind: SignMatcher.match(text))
                }
                return rows.isEmpty ? .none : .found(rows)
            } catch {
                return .unavailable(reason: "Text recognition unavailable")
            }
        }.value
    }

    private static func imageOrientation(_ orientation: UIInterfaceOrientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .portrait: return .right
        case .portraitUpsideDown: return .left
        case .landscapeLeft: return .down
        default: return .up
        }
    }

    /// Uses QueryGeometry's intrinsics convention: center is zero; positive is camera-right.
    /// The pixel-buffer API has no camera intrinsics, so a normalized horizontal estimate is
    /// returned here only where the horizontal pixel axis is unambiguous.
    private static func bearing(centerX: Double, orientation: UIInterfaceOrientation, width: Int, height: Int) -> Double? {
        guard centerX.isFinite else { return nil }
        // Without intrinsics, angular bearing cannot be derived defensibly. Keep location
        // in normalizedBox and omit bearing until the caller supplies calibrated intrinsics.
        return nil
    }
}

public enum SignMatcher {
    /// Conservative whole-token matching after punctuation normalization.
    public static func match(_ text: String) -> SignKind? {
        let normalized = text.uppercased().replacingOccurrences(of: "[^A-Z0-9]", with: " ", options: .regularExpression)
        let tokens = normalized.split(whereSeparator: \.isWhitespace).map(String.init)
        if tokens.contains("EXIT") { return .exit }
        for index in tokens.indices where ["ROOM", "RM"].contains(tokens[index]) {
            let next = tokens.index(after: index)
            if next < tokens.endIndex, tokens[next].count >= 1, tokens[next].count <= 5,
               tokens[next].allSatisfy(\.isNumber) { return .room(number: tokens[next]) }
        }
        return nil
    }
}

public enum SignSpeechFormatter {
    public static func speech(for outcome: SignReadOutcome) -> String {
        guard case let .found(rows) = outcome else {
            if case .unavailable = outcome { return "I couldn't read any text." }
            return "I couldn't read any text."
        }
        var items: [String] = []
        for row in rows {
            let phrase: String
            switch row.signKind {
            case .exit?: phrase = "EXIT"
            case let .room(number)?: phrase = "ROOM \(number)"
            case nil: phrase = row.text
            }
            if !items.contains(phrase) { items.append(phrase) }
            if items.count == 2 { break }
        }
        guard !items.isEmpty else { return "I couldn't read any text." }
        return "Sign reads " + items.joined(separator: ". ")
    }
}
