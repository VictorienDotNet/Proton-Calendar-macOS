import SwiftUI

struct CalendarRootView: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ProtonWebView(
            initialURL: URL(string: "https://calendar.proton.me/")!
           
            //https://account.proton.me/calendar
        )
        .background(WindowTitleHider())
        .ignoresSafeArea()
        .onAppear {
            ICSImporter.shared.openMainWindow = { openWindow(id: ProtonCalendarWrapperApp.mainWindowID) }
        }
    }
}

