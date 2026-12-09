import Foundation
import CoreGraphics
import UIKit

public struct QueryBox: Decodable, Equatable {
    public let label: String
    public let conf: Double
    public let cx: Double
    public let cy: Double
    public let w: Double
    public let h: Double

    public var rect: CGRect {
        CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
    }
}

public struct QueryResponse: Decodable, Equatable {
    public let objects: [QueryBox]
    public let ms: Int
}

public enum QueryGeometryError: Error, Equatable { case invalidImageSize, invalidBox, invalidIntrinsics }

/// Exact normalized upright-JPEG to native camera-buffer mapping for a full-frame
/// rotation followed by uniform resize (no crop). Coordinates use top-left origin.
public struct UprightImageTransform: Equatable {
    public let nativeWidth: Int
    public let nativeHeight: Int
    public let uprightWidth: Int
    public let uprightHeight: Int
    public let orientation: UIInterfaceOrientation

    public init(nativeWidth: Int, nativeHeight: Int, orientation: UIInterfaceOrientation) throws {
        guard nativeWidth > 0, nativeHeight > 0 else { throw QueryGeometryError.invalidImageSize }
        self.nativeWidth = nativeWidth; self.nativeHeight = nativeHeight; self.orientation = orientation
        if orientation == .portrait || orientation == .portraitUpsideDown {
            uprightWidth = nativeHeight; uprightHeight = nativeWidth
        } else { uprightWidth = nativeWidth; uprightHeight = nativeHeight }
    }

    /// Returns native pixel coordinates for a point in normalized submitted JPEG space.
    public func nativePoint(normalizedX x: Double, normalizedY y: Double) -> CGPoint {
        let u = min(1, max(0, x)) * Double(uprightWidth)
        let v = min(1, max(0, y)) * Double(uprightHeight)
        switch orientation {
        case .portrait: return CGPoint(x: v, y: Double(nativeHeight) - u)
        case .portraitUpsideDown: return CGPoint(x: Double(nativeWidth) - v, y: u)
        case .landscapeRight: return CGPoint(x: u, y: v)
        case .landscapeLeft: return CGPoint(x: Double(nativeWidth) - u, y: Double(nativeHeight) - v)
        default: return CGPoint(x: v, y: Double(nativeHeight) - u)
        }
    }

    public func depthPoint(normalizedX x: Double, normalizedY y: Double, depthWidth: Int, depthHeight: Int) -> CGPoint {
        let p = nativePoint(normalizedX: x, normalizedY: y)
        return CGPoint(x: p.x / Double(nativeWidth) * Double(depthWidth), y: p.y / Double(nativeHeight) * Double(depthHeight))
    }

    public var cgImageOrientation: UIImage.Orientation {
        switch orientation {
        case .portrait: return .right
        case .portraitUpsideDown: return .left
        case .landscapeLeft: return .down
        default: return .up
        }
    }

    /// Camera-relative horizontal bearing for a submitted-image point, accounting for
    /// the image rotation and the corresponding focal axis in ARCamera.intrinsics.
    public func bearingRadians(normalizedX x: Double, fx: Double, fy: Double, principalX: Double, principalY: Double) throws -> Double {
        guard fx.isFinite, fx > 0, fy.isFinite, fy > 0, principalX.isFinite, principalY.isFinite, x.isFinite else {
            throw QueryGeometryError.invalidIntrinsics
        }
        let u = min(1, max(0, x)) * Double(uprightWidth)
        switch orientation {
        case .portrait:
            return atan((principalY - (Double(nativeHeight) - u)) / fy)
        case .portraitUpsideDown:
            return atan((u - principalY) / fy)
        case .landscapeLeft:
            return atan((principalX - (Double(nativeWidth) - u)) / fx)
        default:
            return atan((u - principalX) / fx)
        }
    }
}

public enum QueryResponseValidator {
    public static func validate(_ response: QueryResponse) -> [QueryBox]? {
        guard response.ms >= 0, response.objects.count <= 100 else { return nil }
        for box in response.objects {
            let label = box.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let nums = [box.conf, box.cx, box.cy, box.w, box.h]
            guard !label.isEmpty, label.count <= 80, !label.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
                  nums.allSatisfy(\.isFinite), (0...1).contains(box.conf),
                  (0...1).contains(box.cx), (0...1).contains(box.cy),
                  box.w > 0, box.h > 0, box.w <= 1, box.h <= 1,
                  box.cx - box.w / 2 >= 0, box.cx + box.w / 2 <= 1,
                  box.cy - box.h / 2 >= 0, box.cy + box.h / 2 <= 1 else { return nil }
        }
        return response.objects
    }
}

public enum QueryDirection {
    public static func phrase(for radians: Double) -> String? {
        guard radians.isFinite, abs(radians) <= .pi / 2 else { return nil }
        let degrees = radians * 180 / .pi
        if degrees < -35 { return "to your left" }
        if degrees < -10 { return "slightly left" }
        if degrees <= 10 { return "ahead" }
        if degrees <= 35 { return "slightly right" }
        return "to your right"
    }
}
