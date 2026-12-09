import Foundation
import UIKit
import CoreImage
import CoreVideo

public struct EncodedQueryImage {
    public let jpeg: Data
    public let transform: UprightImageTransform
    public let width: Int
    public let height: Int
}

public enum QueryImageEncoder {
    public static func encode(snapshot: DepthSnapshot, quality: CGFloat = 0.82) throws -> EncodedQueryImage {
        let width = CVPixelBufferGetWidth(snapshot.capturedImage), height = CVPixelBufferGetHeight(snapshot.capturedImage)
        let transform = try UprightImageTransform(nativeWidth: width, nativeHeight: height, orientation: snapshot.orientation)
        let scale = min(1, 640 / CGFloat(max(transform.uprightWidth, transform.uprightHeight)))
        let outW = max(1, Int((CGFloat(transform.uprightWidth) * scale).rounded()))
        let outH = max(1, Int((CGFloat(transform.uprightHeight) * scale).rounded()))
        let ci = CIImage(cvPixelBuffer: snapshot.capturedImage).oriented(forExifOrientation: exifOrientation(snapshot.orientation))
        let context = CIContext(options: [.cacheIntermediates: false])
        guard let cg = context.createCGImage(ci, from: ci.extent) else { throw QueryGeometryError.invalidImageSize }
        let image = UIImage(cgImage: cg)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: outW, height: outH), format: format)
        let resized = renderer.image { _ in image.draw(in: CGRect(x: 0, y: 0, width: outW, height: outH)) }
        guard let data = resized.jpegData(compressionQuality: min(1, max(0.1, quality))), data.count >= 4,
              data[0] == 0xff, data[1] == 0xd8, data[2] == 0xff else { throw QueryGeometryError.invalidImageSize }
        return EncodedQueryImage(jpeg: data, transform: transform, width: outW, height: outH)
    }

    private static func exifOrientation(_ orientation: UIInterfaceOrientation) -> Int32 {
        switch orientation {
        case .portrait: return 6
        case .portraitUpsideDown: return 8
        case .landscapeLeft: return 3
        default: return 1
        }
    }
}

public enum QuerySpeechFormatter {
    public static func identified(label: String, direction: String?, distanceMeters: Double?) -> String {
        var phrase = boundedLabel(label)
        if let direction, !direction.isEmpty { phrase += " " + direction }
        if let d = distanceMeters, d.isFinite, d >= 0.2, d <= 8 { phrase += ", about " + String(Int(d.rounded())) + " meters" }
        return String(phrase.prefix(100))
    }

    public static func results(_ objects: [(label: String, direction: String?, distance: Double?)]) -> String {
        let descriptions = objects.prefix(2).map { identified(label: $0.label, direction: $0.direction, distanceMeters: $0.distance) }
        guard !descriptions.isEmpty else { return "I couldn't identify that object." }
        return String(descriptions.joined(separator: ". ").prefix(180))
    }

    public static func boundedLabel(_ label: String) -> String {
        let cleaned = label.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.map(String.init).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String((cleaned.isEmpty ? "object" : cleaned).prefix(48))
    }
}

@MainActor
public final class LocalObjectQueryController: ObjectQueryController {
    private let endpoint: URL
    private let session: URLSession
    private let minimumConfidence: Double

    public init(baseURL: URL, minimumConfidence: Double = 0.25, session: URLSession? = nil) {
        self.endpoint = baseURL.appendingPathComponent("detect")
        self.minimumConfidence = min(1, max(0, minimumConfidence))
        if let session { self.session = session }
        else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 3
            config.timeoutIntervalForResource = 3
            config.urlCache = nil
            self.session = URLSession(configuration: config)
        }
    }

    public func query(snapshot: DepthSnapshot, target: String) async -> ObjectQueryResult {
        let endpoint = self.endpoint
        let session = self.session
        let minimumConfidence = self.minimumConfidence
        return await Task.detached(priority: .userInitiated) {
        let started = Date()
        func result(_ outcome: ObjectQueryOutcome, bearing: Double? = nil) -> ObjectQueryResult {
            ObjectQueryResult(outcome: outcome, roundTripMilliseconds: Int(Date().timeIntervalSince(started) * 1000), bearingRadians: bearing)
        }
        do {
            let encoded = try QueryImageEncoder.encode(snapshot: snapshot)
            var request = URLRequest(url: endpoint, timeoutInterval: 3)
            request.httpMethod = "POST"; request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type"); request.httpBody = encoded.jpeg
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let decoded = try? JSONDecoder().decode(QueryResponse.self, from: data),
                  let boxes = QueryResponseValidator.validate(decoded) else { return result(.networkUnavailable) }
            let targetKey = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let accepted = boxes.filter { $0.conf >= minimumConfidence && $0.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == targetKey }
            guard !accepted.isEmpty else { return result(.noConfidentDetection) }
            let sorted = accepted.sorted { $0.conf > $1.conf }
            let box = sorted[0]
            let bearing = try? encoded.transform.bearingRadians(
                    normalizedX: box.cx,
                    fx: Double(snapshot.intrinsics.columns.0.x), fy: Double(snapshot.intrinsics.columns.1.y),
                    principalX: Double(snapshot.intrinsics.columns.2.x), principalY: Double(snapshot.intrinsics.columns.2.y))
            let direction = bearing.flatMap(QueryDirection.phrase(for:))
                let doorway = ["door", "doorway"].contains(box.label.lowercased())
                let depth = QueryDepthSampler.estimate(box: box, transform: encoded.transform, depth: snapshot.depthMap, confidence: snapshot.confidenceMap, doorway: doorway)
                // Diagnostics only (numbers, no image): why a distance was or was not given.
                SessionLog.shared.event("query_depth", ["label": box.label, "conf": box.conf, "box_w": box.w, "box_h": box.h,
                                                        "coverage": depth.coverage, "spread_m": depth.spreadMeters as Any? ?? NSNull(),
                                                        "meters": depth.meters as Any? ?? NSNull(), "doorway": doorway])
            return result(.identified(label: QuerySpeechFormatter.boundedLabel(box.label), direction: direction ?? "", distanceMeters: depth.meters), bearing: bearing)
        } catch {
            return result(.networkUnavailable)
        }
        }.value
    }
}
