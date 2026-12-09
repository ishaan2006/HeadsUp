import Foundation
import CoreVideo
import CoreGraphics

public struct QueryDepthEstimate: Equatable {
    public let meters: Double?
    public let coverage: Double
    public let spreadMeters: Double?
}

/// Samples frozen depth/confidence buffers only. Pixel access honors each row stride.
public enum QueryDepthSampler {
    public static func estimate(box: QueryBox, transform: UprightImageTransform, depth: CVPixelBuffer, confidence: CVPixelBuffer, doorway: Bool = false) -> QueryDepthEstimate {
        guard CVPixelBufferGetWidth(depth) == CVPixelBufferGetWidth(confidence), CVPixelBufferGetHeight(depth) == CVPixelBufferGetHeight(confidence),
              CVPixelBufferGetPixelFormatType(depth) == kCVPixelFormatType_DepthFloat32,
              CVPixelBufferGetPixelFormatType(confidence) == kCVPixelFormatType_OneComponent8 else {
            return QueryDepthEstimate(meters: nil, coverage: 0, spreadMeters: nil)
        }
        CVPixelBufferLockBaseAddress(depth, .readOnly); CVPixelBufferLockBaseAddress(confidence, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(confidence, .readOnly); CVPixelBufferUnlockBaseAddress(depth, .readOnly) }
        guard let db = CVPixelBufferGetBaseAddress(depth), let cb = CVPixelBufferGetBaseAddress(confidence) else { return QueryDepthEstimate(meters: nil, coverage: 0, spreadMeters: nil) }
        let dw = CVPixelBufferGetWidth(depth), dh = CVPixelBufferGetHeight(depth)
        let ds = CVPixelBufferGetBytesPerRow(depth), cs = CVPixelBufferGetBytesPerRow(confidence)
        let rect = box.rect
        let bands: [CGRect]
        if doorway {
            // Door leaves/frame are most plausibly seen at the left/right edge bands.
            let band = min(0.16, rect.width * 0.22)
            bands = [CGRect(x: rect.minX, y: rect.minY, width: band, height: rect.height), CGRect(x: rect.maxX - band, y: rect.minY, width: band, height: rect.height)]
        } else {
            let insetX = rect.width * 0.2, insetY = rect.height * 0.2
            bands = [CGRect(x: rect.minX + insetX, y: rect.minY + insetY, width: max(0.001, rect.width - 2 * insetX), height: max(0.001, rect.height - 2 * insetY))]
        }
        var samples: [Double] = [], attempted = 0
        var bandSamples: [[Double]] = []
        for band in bands {
            var validInBand: [Double] = []
            for gy in 0..<5 { for gx in 0..<5 {
                let nx = Double(band.minX) + (Double(gx) + 0.5) / 5 * Double(band.width)
                let ny = Double(band.minY) + (Double(gy) + 0.5) / 5 * Double(band.height)
                let p = transform.depthPoint(normalizedX: nx, normalizedY: ny, depthWidth: dw, depthHeight: dh)
                let x = min(dw - 1, max(0, Int(p.x))), y = min(dh - 1, max(0, Int(p.y)))
                attempted += 1
                let d = db.advanced(by: y * ds).assumingMemoryBound(to: Float.self)[x]
                let c = cb.advanced(by: y * cs).assumingMemoryBound(to: UInt8.self)[x]
                if c >= 2, d.isFinite, d >= 0.2, d <= 8 {
                    let value = Double(d)
                    samples.append(value); validInBand.append(value)
                }
            }}
            bandSamples.append(validInBand)
        }
        guard attempted > 0 else { return QueryDepthEstimate(meters: nil, coverage: 0, spreadMeters: nil) }
        let sorted = samples.sorted(), coverage = Double(sorted.count) / Double(attempted)
        if doorway {
            guard bandSamples.count == 2,
                  bandSamples.allSatisfy({ $0.count >= 13 }) else {
                return QueryDepthEstimate(meters: nil, coverage: coverage, spreadMeters: nil)
            }
            let medians = bandSamples.map { $0.sorted()[$0.count / 2] }
            guard abs(medians[0] - medians[1]) <= max(0.25, min(medians[0], medians[1]) * 0.12) else {
                return QueryDepthEstimate(meters: nil, coverage: coverage, spreadMeters: abs(medians[0] - medians[1]))
            }
        }
        guard sorted.count >= 6, coverage >= 0.5 else { return QueryDepthEstimate(meters: nil, coverage: coverage, spreadMeters: nil) }
        let spread = sorted[Int(Double(sorted.count - 1) * 0.9)] - sorted[Int(Double(sorted.count - 1) * 0.1)]
        guard spread <= max(0.45, sorted[sorted.count / 2] * 0.3) else { return QueryDepthEstimate(meters: nil, coverage: coverage, spreadMeters: spread) }
        return QueryDepthEstimate(meters: sorted[sorted.count / 2], coverage: coverage, spreadMeters: spread)
    }
}
