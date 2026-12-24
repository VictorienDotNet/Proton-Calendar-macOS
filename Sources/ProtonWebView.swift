import SwiftUI
import WebKit
import AppKit
import UserNotifications

struct ProtonWebView: NSViewRepresentable {
    let initialURL: URL

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController.add(context.coordinator, name: NotificationForwardingScript.messageHandlerName)
        config.userContentController.addUserScript(
            WKUserScript(
                source: NotificationForwardingScript.source,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
        )

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        // Keep sign-in across restarts (persistent cookies/storage),
        // but clear volatile caches on launch to avoid "offline caching" behavior.
        let cacheTypes: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache
        ]
        WKWebsiteDataStore.default().removeData(ofTypes: cacheTypes, modifiedSince: .distantPast) {}

        webView.load(URLRequest(url: initialURL))
        ICSImporter.shared.webView = webView
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        private let allowedHostSuffixes: [String] = [
            "proton.me",
        ]

        private func isAllowedInWebView(_ url: URL) -> Bool {
            guard let scheme = url.scheme?.lowercased() else { return false }

            if scheme == "about" || scheme == "file" { return true }
            if scheme != "http" && scheme != "https" { return false }

            guard let host = url.host?.lowercased() else { return false }
            return allowedHostSuffixes.contains(where: { host == $0 || host.hasSuffix("." + $0) })
        }

        private func openExternally(_ url: URL) {
            NSWorkspace.shared.open(url)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            // If the page tries to open a new window (target=_blank), keep single-window
            // behavior by opening externally when it's not a Proton domain.
            if navigationAction.targetFrame == nil {
                if isAllowedInWebView(url) {
                    webView.load(URLRequest(url: url))
                } else {
                    openExternally(url)
                }
                decisionHandler(.cancel)
                return
            }

            // Open external links in the system browser instead of inside the webview.
            if navigationAction.navigationType == .linkActivated && !isAllowedInWebView(url) {
                openExternally(url)
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        // Without this, "Choose a file" buttons do nothing in a WKWebView.
        func webView(
            _ webView: WKWebView,
            runOpenPanelWith parameters: WKOpenPanelParameters,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping ([URL]?) -> Void
        ) {
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = parameters.allowsDirectories
            panel.allowsMultipleSelection = parameters.allowsMultipleSelection
            panel.begin { response in
                completionHandler(response == .OK ? panel.urls : nil)
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == NotificationForwardingScript.messageHandlerName else { return }

            if let payload = message.body as? [String: Any] {
                let title = (payload["title"] as? String) ?? ""
                let body = payload["body"] as? String
                if !title.isEmpty || (body?.isEmpty == false) {
                    AppNotificationBridge.shared.post(title: title.isEmpty ? "Notification" : title, body: body)
                }
            } else if let text = message.body as? String, !text.isEmpty {
                AppNotificationBridge.shared.post(title: "Notification", body: text)
            }
        }
    }
}

