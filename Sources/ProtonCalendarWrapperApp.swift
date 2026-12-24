import SwiftUI
import UserNotifications

@main
struct ProtonCalendarWrapperApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // A single window, so opening a file never creates a second one.
        Window("Proton Calendar", id: Self.mainWindowID) {
            CalendarRootView()
                .frame(minWidth: 1100, minHeight: 720)
        }
        .windowStyle(.automatic)
        //.windowStyle(.hiddenTitleBar) // for hidden title bar
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        AppNotificationBridge.shared.requestAuthorizationIfNeeded()

        DockIconManager.shared.start()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        ICSImporter.shared.enqueue(urls)
    }

    // Clicking the Dock icon brings the window back after it was closed.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard !hasVisibleWindows else { return true }
        ICSImporter.shared.openMainWindow?()
        return false
    }

    // Single-window apps quit with their window by default; keep running for notifications.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

