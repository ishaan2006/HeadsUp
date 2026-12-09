import ARKit
import AVFoundation
import CoreVideo
import Foundation
import UIKit

/// Immutable retained buffers and camera metadata captured from one ARFrame.
/// Keep it alive for the duration of any query; never substitute a later frame.
public final class DepthSnapshot: @unchecked Sendable {
    public let timestamp: TimeInterval
    public let capturedImage: CVPixelBuffer
    public let depthMap: CVPixelBuffer
    public let confidenceMap: CVPixelBuffer
    public let intrinsics: simd_float3x3
    public let imageResolution: CGSize
    public let orientation: UIInterfaceOrientation
    public let displayTransform: CGAffineTransform

    init(frame: ARFrame, depthMap: CVPixelBuffer, confidenceMap: CVPixelBuffer, orientation: UIInterfaceOrientation, viewport: CGSize) {
        timestamp = frame.timestamp
        capturedImage = frame.capturedImage
        self.depthMap = depthMap
        self.confidenceMap = confidenceMap
        intrinsics = frame.camera.intrinsics
        imageResolution = frame.camera.imageResolution
        self.orientation = orientation
        displayTransform = frame.displayTransform(for: orientation, viewportSize: viewport)
    }

    init(timestamp: TimeInterval, capturedImage: CVPixelBuffer, depthMap: CVPixelBuffer, confidenceMap: CVPixelBuffer,
         intrinsics: simd_float3x3, orientation: UIInterfaceOrientation, displayTransform: CGAffineTransform) {
        self.timestamp = timestamp; self.capturedImage = capturedImage; self.depthMap = depthMap
        self.confidenceMap = confidenceMap; self.intrinsics = intrinsics
        imageResolution = CGSize(width: CVPixelBufferGetWidth(capturedImage), height: CVPixelBufferGetHeight(capturedImage))
        self.orientation = orientation; self.displayTransform = displayTransform
    }
}

@MainActor
public protocol DepthProviderDelegate: AnyObject {
    func depthProvider(_ provider: DepthProvider, didUpdate reading: HazardReading, message: String)
}

/// ARSession ownership and frame sampling stay on the main actor. Analysis is throttled to 10 Hz.
@MainActor
public final class DepthProvider: NSObject, ARSessionDelegate {
    public let session = ARSession()
    public weak var delegate: DepthProviderDelegate?
    public private(set) var supported = false
    public private(set) var lastSnapshot: DepthSnapshot?
    public private(set) var lastCells: [DepthCell] = []
    private var estimator = HazardEstimator()
    private var lastProcessed: TimeInterval = 0
    private var lastFrameObservedUptime: TimeInterval = 0
    private var staleTimer: Timer?
    private var hasReportedStale = false
    private var running = false
    private let simulated = ProcessInfo.processInfo.arguments.contains("-simulateSensors") &&
        ProcessInfo.processInfo.arguments.drop(while: { $0 != "-simulateSensors" }).dropFirst().first == "YES"
    private var simulationTimer: Timer?
    private var simulationStart: TimeInterval = 0

    public override init() {
        super.init()
        session.delegateQueue = .main
        session.delegate = self
    }

    public func start() {
        if simulated { startSimulation(); return }
        guard ARWorldTrackingConfiguration.isSupported else {
            delegate?.depthProvider(self, didUpdate: unavailable(), message: "World tracking is unavailable on this device.")
            return
        }
        supported = ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
        guard supported else {
            SessionLog.shared.event("unsupported", ["reason": "no sceneDepth"])
            delegate?.depthProvider(self, didUpdate: unavailable(), message: "This device does not support LiDAR scene depth.")
            return
        }
        let config = ARWorldTrackingConfiguration()
        config.frameSemantics.insert(.sceneDepth)
        session.run(config)
        SessionLog.shared.event("session_run", ["sceneDepthSupported": supported])
        UIApplication.shared.isIdleTimerDisabled = true
        running = true
        lastFrameObservedUptime = ProcessInfo.processInfo.systemUptime
        hasReportedStale = false
        staleTimer?.invalidate()
        staleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkStaleness() }
        }
    }

    public func pause() {
        simulationTimer?.invalidate(); simulationTimer = nil
        session.pause(); running = false; staleTimer?.invalidate(); staleTimer = nil; estimator.pause(); UIApplication.shared.isIdleTimerDisabled = false
        delegate?.depthProvider(self, didUpdate: estimator.process([], timestamp: 0), message: "Monitoring paused")
    }

    public func resume() { estimator.resume(); start() }

    private func startSimulation() {
        supported = true; running = true; simulationStart = ProcessInfo.processInfo.systemUptime
        estimator = HazardEstimator(); UIApplication.shared.isIdleTimerDisabled = true
        simulationTimer?.invalidate()
        SessionLog.shared.event("simulation_started", ["mode": "simulated"])
        simulationTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.emitSimulationFrame() }
        }
        emitSimulationFrame()
    }

    private func emitSimulationFrame() {
        guard running, let fixture = SensorFixture.makeApproachFrame(elapsed: ProcessInfo.processInfo.systemUptime - simulationStart) else { return }
        let timestamp = fixture.timestamp
        let snap = DepthSnapshot(timestamp: timestamp, capturedImage: fixture.rgb, depthMap: fixture.depth,
                                 confidenceMap: fixture.confidence, intrinsics: fixture.intrinsics,
                                 orientation: .portrait, displayTransform: .identity)
        lastSnapshot = snap
        let cells = Self.sampleGrid(depth: fixture.depth, confidence: fixture.confidence)
        lastCells = cells
        let reading = estimator.process(cells, timestamp: timestamp)
        delegate?.depthProvider(self, didUpdate: reading, message: "SIMULATED depth fixture · \(Int(reading.validCoverage * 100))% observed")
    }

    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard running, frame.timestamp - lastProcessed >= 0.1, let depth = frame.sceneDepth,
              let confidence = depth.confidenceMap else { return }
        lastFrameObservedUptime = ProcessInfo.processInfo.systemUptime
        hasReportedStale = false
        let map = depth.depthMap
        lastProcessed = frame.timestamp
        guard CVPixelBufferGetPixelFormatType(map) == kCVPixelFormatType_DepthFloat32,
              CVPixelBufferGetPixelFormatType(confidence) == kCVPixelFormatType_OneComponent8,
              CVPixelBufferGetWidth(map) == CVPixelBufferGetWidth(confidence),
              CVPixelBufferGetHeight(map) == CVPixelBufferGetHeight(confidence) else {
            delegate?.depthProvider(self, didUpdate: unavailable(), message: "Depth data format is unavailable.")
            return
        }
        lastSnapshot = DepthSnapshot(frame: frame, depthMap: map, confidenceMap: confidence, orientation: .portrait, viewport: UIScreen.main.bounds.size)
        let cells = Self.sampleGrid(depth: map, confidence: confidence)
        lastCells = cells
        let result = estimator.process(cells, timestamp: frame.timestamp)
        delegate?.depthProvider(self, didUpdate: result, message: "Scene depth active · \(Int(result.validCoverage * 100))% sampled coverage")
    }

    public func session(_ session: ARSession, didFailWithError error: Error) {
        running = false
        SessionLog.shared.event("session_error", ["error": error.localizedDescription])
        delegate?.depthProvider(self, didUpdate: unavailable(), message: "Camera session unavailable: \(error.localizedDescription)")
    }

    public func sessionWasInterrupted(_ session: ARSession) {
        SessionLog.shared.event("session_interrupted")
        delegate?.depthProvider(self, didUpdate: unavailable(), message: "Camera session interrupted")
    }

    private func unavailable() -> HazardReading {
        HazardReading(state: .sensorUncertain, validCoverage: 0, nearestMeters: nil, closingMetersPerSecond: nil, timeToContact: nil)
    }

    private func checkStaleness() {
        guard running, !hasReportedStale, DepthFreshness.isStale(lastFrameAge: ProcessInfo.processInfo.systemUptime - lastFrameObservedUptime) else { return }
        hasReportedStale = true
        SessionLog.shared.event("stale", ["age_s": ProcessInfo.processInfo.systemUptime - lastFrameObservedUptime])
        delegate?.depthProvider(self, didUpdate: unavailable(), message: "Depth data is stale; sensor state unknown.")
    }

    /// Samples each 3×3 cell's central patch. Reads bytes using each CVPixelBuffer's actual row stride.
    private static func sampleGrid(depth: CVPixelBuffer, confidence: CVPixelBuffer) -> [DepthCell] {
        CVPixelBufferLockBaseAddress(depth, .readOnly); CVPixelBufferLockBaseAddress(confidence, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(confidence, .readOnly); CVPixelBufferUnlockBaseAddress(depth, .readOnly) }
        guard let dBase = CVPixelBufferGetBaseAddress(depth), let cBase = CVPixelBufferGetBaseAddress(confidence) else { return Array(repeating: DepthCell(meters: nil, confidence: 0), count: 9) }
        let width = CVPixelBufferGetWidth(depth), height = CVPixelBufferGetHeight(depth)
        let dStride = CVPixelBufferGetBytesPerRow(depth), cStride = CVPixelBufferGetBytesPerRow(confidence)
        var cells: [DepthCell] = []
        for row in 0..<3 { for col in 0..<3 {
            var values: [Float] = []; var confs: [UInt8] = []
            let x0 = col * width / 3, x1 = (col + 1) * width / 3
            let y0 = row * height / 3, y1 = (row + 1) * height / 3
            for y in stride(from: y0, to: y1, by: max(1, (y1 - y0) / 5)) {
                for x in stride(from: x0, to: x1, by: max(1, (x1 - x0) / 5)) {
                    let dPtr = dBase.advanced(by: y * dStride).assumingMemoryBound(to: Float.self)
                    let cPtr = cBase.advanced(by: y * cStride).assumingMemoryBound(to: UInt8.self)
                    values.append(dPtr[x]); confs.append(cPtr[x])
                }
            }
            let good = zip(values, confs).filter { $0.0.isFinite && $0.0 >= 0.35 && $0.0 <= 4 && $0.1 >= 1 }.map { Double($0.0) }.sorted()
            let median = good.isEmpty ? nil : good[good.count / 2]
            let confidenceValue = confs.isEmpty ? 0 : confs.map(Int.init).reduce(0, +) / confs.count
            cells.append(DepthCell(meters: median, confidence: confidenceValue))
        }}
        // ARKit depth/confidence maps are in the sensor's landscape orientation; the app runs in portrait
        // (UIInterfaceOrientation.portrait, i.e. the image is rotated 90° clockwise for display).
        // Raw grid index = rawRow*3 + rawCol. Portrait row = rawCol, portrait col = 2 - rawRow.
        // Evidence: device log 2026-11-14 18:06 (hand left→raw bottom row, center→middle, right→top).
        return Self.portraitCells(fromRaw: cells)
    }

    nonisolated static func portraitCells(fromRaw raw: [DepthCell]) -> [DepthCell] {
        guard raw.count == 9 else { return raw }
        return (0..<9).map { i in
            let pr = i / 3, pc = i % 3
            return raw[(2 - pc) * 3 + pr]
        }
    }
}

enum DepthFreshness {
    static func isStale(lastFrameAge: TimeInterval, timeout: TimeInterval = 0.5) -> Bool {
        !lastFrameAge.isFinite || lastFrameAge > timeout
    }
}
