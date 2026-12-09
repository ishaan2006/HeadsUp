import UIKit

/// Debug aid: overwrites Documents/screen.jpg with the app's own window every second so a developer
/// connected by cable can see the screen. Local only; one file, always overwritten.
@MainActor
final class ScreenSnapshotter {
    static let shared = ScreenSnapshotter()
    private var timer: Timer?
    func start() {
        guard timer == nil else { return }
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("screen.jpg")
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated {
                guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
                      let window = scene.windows.first else { return }
                let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
                let img = renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
                if let data = img.jpegData(compressionQuality: 0.6) { try? data.write(to: url, options: .atomic) }
            }
        }
    }
    func stop() {
        timer?.invalidate(); timer = nil
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("screen.jpg")
        try? FileManager.default.removeItem(at: url)
    }
}
