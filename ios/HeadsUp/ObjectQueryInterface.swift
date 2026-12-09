import Foundation

public enum ObjectQueryOutcome: Equatable {
    case networkUnavailable
    case noConfidentDetection
    case identified(label: String, direction: String, distanceMeters: Double?)
}

public struct ObjectQueryResult: Equatable {
    public let outcome: ObjectQueryOutcome
    public let roundTripMilliseconds: Int
    public let bearingRadians: Double?
    public init(outcome: ObjectQueryOutcome, roundTripMilliseconds: Int, bearingRadians: Double? = nil) {
        self.outcome = outcome
        self.roundTripMilliseconds = max(0, roundTripMilliseconds)
        self.bearingRadians = bearingRadians
    }
}

/// Integration boundary for an explicit handheld query. Implementations freeze and use
/// this snapshot for the entire request; they must not read a later ARSession frame.
@MainActor
public protocol ObjectQueryController: AnyObject {
    func query(snapshot: DepthSnapshot, target: String) async -> ObjectQueryResult
}

public enum QueryResultFormatter {
    public static func speech(for outcome: ObjectQueryOutcome, target: String) -> String {
        switch outcome {
        case .networkUnavailable: return "Object lookup unavailable."
        case .noConfidentDetection:
            let label = QuerySpeechFormatter.boundedLabel(target)
            let article = ["a", "e", "i", "o", "u"].contains(label.lowercased().first.map(String.init) ?? "") ? "an" : "a"
            return "I couldn't identify \(article) \(label)."
        case let .identified(label, direction, distance):
            return QuerySpeechFormatter.identified(label: label, direction: direction, distanceMeters: distance)
        }
    }

    public static func outcomeName(_ outcome: ObjectQueryOutcome) -> String {
        switch outcome {
        case .networkUnavailable: return "network_unavailable"
        case .noConfidentDetection: return "no_confident_detection"
        case .identified: return "identified"
        }
    }
}
