import Foundation
import os

/// Developer diagnostics: appends one JSON object per line to Documents/headsup-<timestamp>.jsonl
/// and mirrors events to os.Logger (subsystem org.headsup.prototype, category session).
/// Stores only numbers and labels — never camera images.
final class SessionLog: @unchecked Sendable {
    static let shared = SessionLog()
    private let queue = DispatchQueue(label: "headsup.sessionlog")
    private let logger = Logger(subsystem: "org.headsup.prototype", category: "session")
    private var handle: FileHandle?
    private(set) var fileURL: URL?
    private let start = Date()
    static var sensorMode: String {
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-simulateSensors"), args.indices.contains(index + 1), args[index + 1] == "YES" { return "simulated" }
        return "device"
    }

    private init() {
        let fmt = DateFormatter(); fmt.dateFormat = "yyyyMMdd-HHmmss"; fmt.locale = Locale(identifier: "en_US_POSIX")
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = dir.appendingPathComponent("headsup-\(fmt.string(from: start)).jsonl")
        if FileManager.default.createFile(atPath: url.path, contents: nil) {
            handle = try? FileHandle(forWritingTo: url); fileURL = url
        }
        event("log_started", ["file": url.lastPathComponent])
    }

    func event(_ name: String, _ fields: [String: Any] = [:]) {
        var record = fields
        record["mode"] = Self.sensorMode
        record["event"] = name
        record["t"] = (Date().timeIntervalSince1970 * 1000).rounded() / 1000
        logger.info("\(name, privacy: .public) \(String(describing: record), privacy: .public)")
        queue.async { [weak self] in
            guard let self, let handle = self.handle,
                  JSONSerialization.isValidJSONObject(record),
                  let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) else { return }
            handle.write(data); handle.write(Data([0x0A]))
        }
    }
}
