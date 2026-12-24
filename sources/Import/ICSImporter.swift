import AppKit
import WebKit

/// Hands `.ics` files opened from macOS (Finder, Dock icon, Mail…) to Proton Calendar.
///
/// Files wait in a queue until the calendar accepts a drop: the page may still be
/// loading, the user may need to sign in, or another import dialog may be open.
/// Proton then shows its own import dialog, so nothing is imported without confirmation.
@MainActor
final class ICSImporter {
    static let shared = ICSImporter()

    private struct PendingFile {
        let name: String
        let data: Data
    }

    /// Set by `ProtonWebView`. Weak, so it becomes nil once the window is gone.
    weak var webView: WKWebView?
    /// Set by the root view, to bring the window back if it was closed.
    var openMainWindow: (() -> Void)?

    private var queue: [PendingFile] = []
    private var deliveryTask: Task<Void, Never>?

    private init() {}

    func enqueue(_ urls: [URL]) {
        for url in urls where url.isFileURL {
            do {
                // Read now: files opened from other apps can be temporary.
                queue.append(PendingFile(name: url.lastPathComponent, data: try Data(contentsOf: url)))
            } catch {
                NSAlert(error: error).runModal()
            }
        }

        guard !queue.isEmpty else { return }
        openMainWindow?()
        startDelivery()
    }

    private func startDelivery() {
        guard deliveryTask == nil else { return }
        deliveryTask = Task {
            while let file = queue.first {
                if await deliver(file) {
                    queue.removeFirst()
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            deliveryTask = nil
        }
    }

    /// Returns false when the calendar isn't ready, so the caller can retry.
    private func deliver(_ file: PendingFile) async -> Bool {
        guard await run(ICSDropScript.prepare) else { return false }
        return await run(ICSDropScript.drop, arguments: [
            "name": file.name,
            "base64": file.data.base64EncodedString()
        ])
    }

    private func run(_ script: String, arguments: [String: Any] = [:]) async -> Bool {
        // Never expose the file to any page other than the calendar itself.
        guard let webView,
              webView.url?.scheme == "https",
              webView.url?.host == ICSDropScript.host else { return false }

        let result = try? await webView.callAsyncJavaScript(
            script,
            arguments: arguments,
            contentWorld: .page
        )
        return result as? Bool ?? false
    }
}
