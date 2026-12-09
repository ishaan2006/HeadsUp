import CoreGraphics
import CoreVideo
import Foundation
import UIKit
import simd

struct SimulationLaunchOptions: Equatable {
    let autoQueryLabel: String?
    let autoQueryDelay: TimeInterval
    let autoQueryRepeat: Int
    let autoQueryInterval: TimeInterval
    let backendURL: String?

    init(arguments: [String]) {
        func value(_ key: String) -> String? {
            guard let i = arguments.firstIndex(of: key), arguments.indices.contains(i + 1) else { return nil }
            return arguments[i + 1]
        }
        let label = value("-autoQuery")?.trimmingCharacters(in: .whitespacesAndNewlines)
        autoQueryLabel = label?.isEmpty == false ? label : nil
        let delay = value("-autoQueryDelay").flatMap(Double.init).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        autoQueryDelay = delay ?? 6
        let count = value("-autoQueryRepeat").flatMap(Int.init)
        autoQueryRepeat = max(1, min(count ?? 1, 100))
        let interval = value("-autoQueryInterval").flatMap(Double.init).flatMap { $0.isFinite && $0 >= 0.1 ? $0 : nil }
        autoQueryInterval = interval ?? 8
        backendURL = value("-backendURL")
    }
}

/// Entirely generated sensor input. No camera frame, downloaded image, or person imagery.
enum SensorFixture {
    struct Frame {
        let timestamp: TimeInterval
        let rgb: CVPixelBuffer
        let depth: CVPixelBuffer
        let confidence: CVPixelBuffer
        let intrinsics: simd_float3x3
    }

    static func makeApproachFrame(elapsed: TimeInterval) -> Frame? {
        let width = 640, height = 480, depthWidth = 160, depthHeight = 120
        guard let rgb = buffer(width, height, kCVPixelFormatType_32BGRA),
              let depth = buffer(depthWidth, depthHeight, kCVPixelFormatType_DepthFloat32),
              let confidence = buffer(depthWidth, depthHeight, kCVPixelFormatType_OneComponent8) else { return nil }
        drawScene(into: rgb)
        let t = max(0, elapsed)
        let distance = t < 6 ? 3.4 - 3.0 * t / 6 : 0.4
        CVPixelBufferLockBaseAddress(depth, []); CVPixelBufferLockBaseAddress(confidence, [])
        defer { CVPixelBufferUnlockBaseAddress(confidence, []); CVPixelBufferUnlockBaseAddress(depth, []) }
        guard let dBase = CVPixelBufferGetBaseAddress(depth), let cBase = CVPixelBufferGetBaseAddress(confidence) else { return nil }
        for y in 0..<depthHeight {
            let d = dBase.advanced(by: y * CVPixelBufferGetBytesPerRow(depth)).assumingMemoryBound(to: Float.self)
            let c = cBase.advanced(by: y * CVPixelBufferGetBytesPerRow(confidence)).assumingMemoryBound(to: UInt8.self)
            for x in 0..<depthWidth {
                // Near synthetic chair patch over a far background; rightmost strip is unobserved.
                if x >= depthWidth - 12 { d[x] = 3.2; c[x] = 0 }
                else if y >= 43 && y < 78 && x < 108 { d[x] = Float(distance); c[x] = 2 }
                else { d[x] = 3.2; c[x] = 2 }
            }
        }
        var k = simd_float3x3(); k.columns.0 = SIMD3(520, 0, 0); k.columns.1 = SIMD3(0, 520, 0); k.columns.2 = SIMD3(320, 240, 1)
        return Frame(timestamp: ProcessInfo.processInfo.systemUptime, rgb: rgb, depth: depth, confidence: confidence, intrinsics: k)
    }

    private static func buffer(_ width: Int, _ height: Int, _ format: OSType) -> CVPixelBuffer? {
        var result: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height, format, attrs, &result) == kCVReturnSuccess else { return nil }
        return result
    }

    private static func drawScene(into pixelBuffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer),
              let ctx = CGContext(data: base, width: 640, height: 480, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        ctx.setFillColor(UIColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 1).cgColor); ctx.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
        ctx.setFillColor(UIColor(red: 0.23, green: 0.27, blue: 0.31, alpha: 1).cgColor); ctx.fill(CGRect(x: 0, y: 0, width: 640, height: 135))
        ctx.setFillColor(UIColor(red: 0.82, green: 0.56, blue: 0.25, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 245, y: 170, width: 150, height: 18))
        ctx.fill(CGRect(x: 265, y: 188, width: 18, height: 115)); ctx.fill(CGRect(x: 357, y: 188, width: 18, height: 115))
        ctx.fill(CGRect(x: 255, y: 285, width: 18, height: 100)); ctx.fill(CGRect(x: 367, y: 285, width: 18, height: 100))
        ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.75).cgColor); ctx.setLineWidth(2)
        ctx.stroke(CGRect(x: 1, y: 1, width: 638, height: 478))
    }
}
