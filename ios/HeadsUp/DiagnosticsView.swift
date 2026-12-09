import SwiftUI
import CoreImage
import UIKit
import AVFoundation

/// Debug-only camera preview + optional photo capture. Photos are saved only while the user turns the
/// "Save debug photos" switch on, at 1 per second, 360 px wide, in the app's Documents/frames folder.
final class PreviewRenderer {
    private let context = CIContext()
    private var lastPreview: TimeInterval = 0, lastSave: TimeInterval = 0
    private lazy var framesDir: URL = {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("frames", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d
    }()
    func render(_ buffer: CVPixelBuffer, now: TimeInterval, save: Bool, marker: String) -> UIImage? {
        guard now - lastPreview >= 0.2 else { return nil }
        lastPreview = now
        var img = CIImage(cvPixelBuffer: buffer).oriented(.right)
        let scale = 540 / img.extent.width
        img = img.transformed(by: CGAlphaFlip.scale(scale))
        guard let cg = context.createCGImage(img, from: img.extent) else { return nil }
        let ui = UIImage(cgImage: cg)
        if save, now - lastSave >= 1, let jpg = ui.jpegData(compressionQuality: 0.6) {
            lastSave = now
            let name = String(format: "f%.1f.jpg", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100000))
            try? jpg.write(to: framesDir.appendingPathComponent(name))
            SessionLog.shared.event("photo", ["file": name, "marker": marker])
        }
        return ui
    }
    func deleteSavedPhotos() { try? FileManager.default.removeItem(at: framesDir) }
}
enum CGAlphaFlip { static func scale(_ s: CGFloat) -> CGAffineTransform { CGAffineTransform(scaleX: s, y: s) } }

@MainActor
final class DiagnosticsModel: ObservableObject, DepthProviderDelegate {
    static let queryClasses = ["doorway", "door", "person", "chair", "table", "trash can", "exit sign", "stairs"]
    static let defaultBackendURL = "http://10.157.186.101:8000"
    @Published var reading = HazardReading(state: .sensorUncertain, validCoverage: 0, nearestMeters: nil, closingMetersPerSecond: nil, timeToContact: nil)
    @Published var message = "Starting camera and checking depth support…"
    @Published var running = false
    @Published var cells: [DepthCell] = []
    @Published var marker = "none"
    @Published var frames = 0
    @Published var preview: UIImage?
    @Published var savePhotos = false
    @Published var selectedTarget = "doorway"
    @Published var backendURL = UserDefaults.standard.string(forKey: "backendURL") ?? DiagnosticsModel.defaultBackendURL {
        didSet { UserDefaults.standard.set(backendURL, forKey: "backendURL") }
    }
    @Published var queryStatus = "No lookup yet"
    @Published var querying = false
    private let renderer = PreviewRenderer()
    private let provider = DepthProvider()
    private let alerts = AlertController()
    private let speech = AVSpeechSynthesizer()
    private let launchOptions = SimulationLaunchOptions(arguments: ProcessInfo.processInfo.arguments)
    private var autoQueryScheduled = false
    let belt = BeltBLEBridge()   // optional BLE belt link; belt alarms never depend on it

    init() {
        provider.delegate = self
        belt.onFindObject = { [weak self] in self?.findObject(trigger: "ble") }
        startHealthLogging()
        if let override = launchOptions.backendURL { backendURL = override }
        // Opt-in for one launch only: the developer starts the app with `-debugCapture YES` (never the default).
        if UserDefaults.standard.bool(forKey: "debugCapture") { setSavePhotos(true) }
        else { ScreenSnapshotter.shared.stop(); renderer.deleteSavedPhotos() }  // normal launch: remove leftovers
    }
    func mark(_ name: String) { marker = name; SessionLog.shared.event("marker", ["marker": name]) }
    func setSavePhotos(_ enabled: Bool) {
        savePhotos = enabled
        if enabled { ScreenSnapshotter.shared.start() }
        else { ScreenSnapshotter.shared.stop(); renderer.deleteSavedPhotos() }
    }
    func toggle() {
        SessionLog.shared.event("toggle", ["wasRunning": running])
        if running { provider.pause(); running = false; message = "Monitoring paused" }
        else { provider.resume(); running = true; message = provider.supported ? "Waiting for scene depth…" : "Checking LiDAR support…" }
    }
    func depthProvider(_ provider: DepthProvider, didUpdate reading: HazardReading, message: String) {
        self.reading = reading; self.message = message; alerts.announce(reading.state)
        if reading.state == .caution || reading.state == .urgent { speech.stopSpeaking(at: .immediate) }
        cells = provider.lastCells; frames += 1
        if let snap = provider.lastSnapshot, let img = renderer.render(snap.capturedImage, now: snap.timestamp, save: savePhotos, marker: marker) { preview = img }
        SessionLog.shared.event("frame", [
            "state": reading.state.rawValue, "coverage": (reading.validCoverage * 1000).rounded() / 1000,
            "nearest_m": reading.nearestMeters as Any? ?? NSNull(), "closing_mps": reading.closingMetersPerSecond as Any? ?? NSNull(),
            "ttc_s": reading.timeToContact as Any? ?? NSNull(), "marker": marker, "msg": message,
            "cells_m": cells.map { $0.meters as Any? ?? NSNull() }, "cells_conf": cells.map { $0.confidence }])
    }

    private var healthTimer: Timer?
    /// R3 evidence: thermal state and battery every 30 s (numbers only).
    func startHealthLogging() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let log = {
            let thermal: String
            switch ProcessInfo.processInfo.thermalState {
            case .nominal: thermal = "nominal"; case .fair: thermal = "fair"
            case .serious: thermal = "serious"; case .critical: thermal = "critical"
            @unknown default: thermal = "unknown"
            }
            SessionLog.shared.event("health", ["thermal": thermal, "battery": Double(UIDevice.current.batteryLevel),
                                              "charging": UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full])
        }
        log()
        healthTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in log() }
    }

    @Published var signStatus = "No sign read yet"
    @Published var readingSign = false

    /// On-device sign reading (Apple Vision, offline) on ONE frozen camera frame. No network, no image stored.
    func readSign(trigger: String = "manual") {
        guard !readingSign else { return }
        guard let snapshot = provider.lastSnapshot else {
            signStatus = "Camera frame unavailable"
            SessionLog.shared.event("sign_result", ["trigger": trigger, "outcome": "unavailable", "reason": "no_frame"])
            return
        }
        readingSign = true
        let started = Date()
        SessionLog.shared.event("sign_start", ["trigger": trigger, "snapshot_timestamp": snapshot.timestamp])
        Task { @MainActor in
            let outcome = await SignReader.read(pixelBuffer: snapshot.capturedImage, orientation: snapshot.orientation)
            let phrase = SignSpeechFormatter.speech(for: outcome)
            var fields: [String: Any] = ["trigger": trigger, "ms": Int(Date().timeIntervalSince(started) * 1000), "phrase": phrase]
            switch outcome {
            case .found(let items): fields["outcome"] = "found"; fields["texts"] = items.prefix(5).map { $0.text }
            case .none: fields["outcome"] = "none"
            case .unavailable(let reason): fields["outcome"] = "unavailable"; fields["reason"] = reason
            }
            SessionLog.shared.event("sign_result", fields)
            signStatus = phrase; readingSign = false
            if reading.state != .caution && reading.state != .urgent {
                let utterance = AVSpeechUtterance(string: phrase); utterance.rate = 0.46; speech.speak(utterance)
            }
        }
    }

    func findObject() {
        findObject(trigger: "manual")
    }

    func findObject(trigger: String) {
        guard !querying else { return }
        let target = selectedTarget
        let snapshot = provider.lastSnapshot // Freeze the single snapshot at the tap.
        let started = Date()
        SessionLog.shared.event("query_start", ["label": target, "trigger": trigger, "snapshot_timestamp": snapshot?.timestamp as Any? ?? NSNull()])
        querying = true
        queryStatus = "Looking for \(target)…"
        Task { @MainActor in
            let result: ObjectQueryResult
            if let snapshot, let url = URL(string: backendURL.trimmingCharacters(in: .whitespacesAndNewlines)),
               ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil {
                let controller = LocalObjectQueryController(baseURL: url)
                result = await controller.query(snapshot: snapshot, target: target)
            } else {
                result = ObjectQueryResult(outcome: .networkUnavailable, roundTripMilliseconds: Int(Date().timeIntervalSince(started) * 1000))
            }
            querying = false
            let phrase = QueryResultFormatter.speech(for: result.outcome, target: target)
            queryStatus = phrase
            var fields: [String: Any] = [
                "outcome": QueryResultFormatter.outcomeName(result.outcome),
                "trigger": trigger,
                "ms": result.roundTripMilliseconds,
                "label": NSNull(), "bearing": result.bearingRadians as Any? ?? NSNull(), "distance": NSNull()
            ]
            if case let .identified(label, _, distance) = result.outcome {
                fields["label"] = label
                fields["distance"] = distance as Any? ?? NSNull()
            }
            SessionLog.shared.event("query_result", fields)
            if reading.state != .caution && reading.state != .urgent {
                let utterance = AVSpeechUtterance(string: phrase)
                utterance.rate = 0.46
                utterance.preUtteranceDelay = 0
                speech.speak(utterance)
            }
        }
    }

    func scheduleAutoReadSignIfRequested() {
        guard UserDefaults.standard.bool(forKey: "autoReadSign") else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            for _ in 0..<3 { readSign(trigger: "auto"); try? await Task.sleep(nanoseconds: 4_000_000_000) }
        }
    }

    func scheduleAutoQueryIfRequested() {
        guard !autoQueryScheduled, let label = launchOptions.autoQueryLabel else { return }
        autoQueryScheduled = true
        selectedTarget = label
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(launchOptions.autoQueryDelay * 1_000_000_000))
            for index in 0..<launchOptions.autoQueryRepeat {
                while querying { try? await Task.sleep(nanoseconds: 100_000_000) }
                if SessionLog.sensorMode == "device" {
                    let deadline = ProcessInfo.processInfo.systemUptime + 5
                    while provider.lastSnapshot == nil && ProcessInfo.processInfo.systemUptime < deadline {
                        try? await Task.sleep(nanoseconds: 100_000_000)
                    }
                    if provider.lastSnapshot == nil {
                        SessionLog.shared.event("auto_query_no_snapshot", ["label": label, "trigger": "auto", "index": index + 1])
                    }
                }
                SessionLog.shared.event("auto_query_scheduled", ["label": label, "trigger": "auto", "index": index + 1])
                findObject(trigger: "auto")
                while querying { try? await Task.sleep(nanoseconds: 100_000_000) }
                if index + 1 < launchOptions.autoQueryRepeat {
                    try? await Task.sleep(nanoseconds: UInt64(launchOptions.autoQueryInterval * 1_000_000_000))
                }
            }
        }
    }
}

/// A top-to-bottom view of the nine sampled sectors. Dot size and color encode range;
/// the text gives the measured value, including an explicit unknown state.
private struct SimulatedDepthPanel: View {
    let cells: [DepthCell]
    let reading: HazardReading
    let message: String
    private let amber = Color(red: 1, green: 0.74, blue: 0.38)
    private let mint = Color(red: 0.68, green: 0.88, blue: 0.82)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack { title; Spacer(); source }
                VStack(alignment: .leading, spacing: 6) { title; source }
            }
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text("Depth field").font(.title2.weight(.semibold))
                Spacer()
                Text("METERS").font(.caption.monospaced()).foregroundStyle(mint)
            }
            HStack(spacing: 4) {
                ForEach(["Left", "Forward", "Right"], id: \.self) { label in
                    Text(label).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 4) {
                ForEach(0..<3) { row in
                    HStack(spacing: 4) {
                        ForEach(0..<3) { column in
                            sector(row: row, column: column)
                        }
                    }
                }
            }
            HStack {
                Image(systemName: "waveform.path.ecg").foregroundStyle(mint)
                Text(reading.state.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.headline)
                Spacer()
                Text("\(Int(reading.validCoverage * 100))% coverage").font(.subheadline.monospacedDigit())
            }
            Divider()
            LabeledContent("Nearest patch", value: reading.nearestMeters.map { String(format: "%.2f m", $0) } ?? "Unknown")
            LabeledContent("Closing rate", value: reading.closingMetersPerSecond.map { String(format: "%.2f m/s", $0) } ?? "Unknown")
            LabeledContent("Estimated approach time", value: reading.timeToContact.map { String(format: "%.1f s", $0) } ?? "Unknown")
            Text(message).font(.footnote).foregroundStyle(.secondary)
        }
        .monospacedDigit()
    }

    private var title: some View { Text("HeadsUp").font(.largeTitle.weight(.bold)) }
    private var source: some View {
        Label("Simulated sensors", systemImage: "cpu")
            .font(.subheadline.weight(.semibold)).foregroundStyle(amber)
            .accessibilityIdentifier("simulatedSensorsBanner")
    }

    private func sector(row: Int, column: Int) -> some View {
        let index = row * 3 + column
        let cell = cells.indices.contains(index) ? cells[index] : nil
        let meters = cell.flatMap { $0.confidence >= 1 ? $0.meters : nil }
        let near = meters.map { max(0, min(1, (4 - $0) / 3.65)) } ?? 0
        let ink = meters == nil ? Color.gray : (near > 0.65 ? amber : mint)
        return VStack(alignment: .leading, spacing: 10) {
            Canvas { context, size in
                guard meters != nil else { return }
                let pitch = size.width / 9
                let radius = min(pitch * 0.37, 1.0 + CGFloat(near) * 2.8)
                for y in 0..<3 {
                    for x in 0..<9 {
                        let cx = (CGFloat(x) + 0.5) * pitch
                        let cy = (CGFloat(y) + 0.5) * size.height / 3
                        let rect = CGRect(x: cx-radius, y: cy-radius, width: 2*radius, height: 2*radius)
                        context.fill(Path(ellipseIn: rect), with: .color(ink.opacity(0.85)))
                    }
                }
            }.frame(height: 28).accessibilityHidden(true)
            Text(meters.map { String(format: "%.2f", $0) } ?? "—")
                .font(.system(.title2, design: .monospaced).weight(.medium))
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(ink.opacity(0.13), in: RoundedRectangle(cornerRadius: 5))
        .foregroundStyle(ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Row \(row+1), column \(column+1), \(meters.map { String(format: "%.2f meters", $0) } ?? "unknown")")
    }
}

struct DiagnosticsView: View {
    @StateObject private var model = DiagnosticsModel()
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 14) {
            if SessionLog.sensorMode == "simulated" {
                SimulatedDepthPanel(cells: model.cells, reading: model.reading, message: model.message)
                Text("Fixture image").font(.headline)
            } else {
            Text("HeadsUp").font(.largeTitle.bold())
            Text("Research prototype · awareness aid").font(.subheadline).foregroundStyle(.secondary)
            Text(model.reading.state.rawValue).font(.system(size: 30, weight: .bold, design: .rounded))
                .accessibilityLabel("Sensor state: \(model.reading.state.rawValue)")
            Text(model.message).font(.body).accessibilityLabel(model.message)
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 12) {
                GridRow { Text("Sample coverage"); Text("\(Int(model.reading.validCoverage * 100))%") }
                GridRow { Text("Nearest patch"); Text(model.reading.nearestMeters.map { String(format: "%.2f m", $0) } ?? "Unknown") }
                GridRow { Text("Closing rate"); Text(model.reading.closingMetersPerSecond.map { String(format: "%.2f m/s", $0) } ?? "Unknown") }
                GridRow { Text("Estimated approach time"); Text(model.reading.timeToContact.map { String(format: "%.1f s", $0) } ?? "Unknown") }
            }.font(.headline).accessibilityElement(children: .contain)
            }
            Group {
                if let img = model.preview {
                    Image(uiImage: img).resizable().scaledToFit()
                        .overlay(GeometryReader { g in
                            Path { p in
                                for i in 1...2 {
                                    let x = g.size.width * CGFloat(i) / 3, y = g.size.height * CGFloat(i) / 3
                                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: g.size.height))
                                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y))
                                }
                            }.stroke(Color.yellow.opacity(0.8), lineWidth: 1)
                        })
                } else { Color.gray.opacity(0.2) }
            }.frame(maxWidth: .infinity, maxHeight: 440).accessibilityHidden(true)
            Toggle("Save debug photos and screen snapshots (stay on this phone)", isOn: Binding(get: { model.savePhotos }, set: { model.setSavePhotos($0) })).font(.caption)
            VStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 4) { ForEach(0..<3, id: \.self) { c in
                        let i = r * 3 + c
                        let m = i < model.cells.count ? model.cells[i].meters : nil
                        Text(m.map { String(format: "%.2f", $0) } ?? "—").font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 44).background(Color.gray.opacity(0.25)).cornerRadius(6)
                            .accessibilityLabel("Row \(r + 1) column \(c + 1): \(m.map { String(format: "%.2f meters", $0) } ?? "unknown")")
                    } }
                }
                Text("Depth grid in meters (top-left = upper-left of view) · frames \(model.frames)").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                ForEach(["nothing", "left covered", "center covered", "right covered"], id: \.self) { name in
                    Button(name.replacingOccurrences(of: " covered", with: "")) { model.mark(name) }
                        .buttonStyle(.bordered).tint(model.marker == name ? .green : .gray)
                }
            }
            Text("Tap a marker BEFORE you cover that side · current: \(model.marker)").font(.caption)
            if let url = SessionLog.shared.fileURL { ShareLink("Share log file", item: url) }
            Button(model.running ? "Pause monitoring" : "Start monitoring") { model.toggle() }
                .buttonStyle(.borderedProminent).controlSize(.large)
            Text("Experimental prototype. Do not rely on this app for mobility or hazard avoidance. Use your cane, guide dog, training, and judgment.")
                .font(.footnote).foregroundStyle(.secondary)
            Divider()
            BeltLinkRow(belt: model.belt)
            Text("Find object").font(.title2.bold())
            Picker("Object class", selection: $model.selectedTarget) {
                ForEach(DiagnosticsModel.queryClasses, id: \.self) { Text($0.capitalized).tag($0) }
            }.pickerStyle(.menu)
            TextField("Backend URL", text: $model.backendURL)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                .textFieldStyle(.roundedBorder).accessibilityLabel("Backend URL")
            Button(model.querying ? "Looking…" : "Find") { model.findObject() }.accessibilityIdentifier("findObjectButton")
            Button(model.readingSign ? "Reading…" : "Read sign") { model.readSign() }
                .buttonStyle(.bordered).accessibilityIdentifier("readSignButton")
            Text(model.signStatus).font(.footnote).accessibilityLabel("Sign reading: \(model.signStatus)")
                .disabled(model.querying).buttonStyle(.borderedProminent).controlSize(.large)
            Text(model.queryStatus).font(.headline).accessibilityLabel(model.queryStatus)
            Text("Handheld lookup sends one image to the configured local server.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .topLeading) }
        .preferredColorScheme(.dark)
        .onAppear { model.toggle(); model.scheduleAutoQueryIfRequested(); model.scheduleAutoReadSignIfRequested() }
    }
}


/// Shows the optional BLE belt link. A stale or missing link means "belt link lost", never that the belt or path is fine.
struct BeltLinkRow: View {
    @ObservedObject var belt: BeltBLEBridge
    var body: some View {
        let text: String = {
            switch belt.connectionState {
            case .linked:
                let age = belt.linkAge.map { String(format: "%.1f s", $0) } ?? "?"
                return "Belt link: connected · \(belt.lastState.map { "\($0)" } ?? "state unknown") · heartbeat \(age) ago"
            case .stale: return "Belt link lost (belt alarms still run on the belt)"
            case .scanning, .connecting: return "Belt link: searching (optional)"
            case .unavailable: return "Belt link: Bluetooth unavailable (optional)"
            }
        }()
        Text(text).font(.footnote).foregroundStyle(.secondary).accessibilityLabel(text)
    }
}
