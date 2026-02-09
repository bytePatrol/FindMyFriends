import SwiftUI

@main
struct FindMyTrackerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Window("FindMy Tracker", id: "main") {
            MainWindowView()
                .environmentObject(appDelegate.container)
                .environmentObject(appDelegate.container.appState)
                .frame(minWidth: 700, minHeight: 500)
        }

        MenuBarExtra("FindMy Tracker", systemImage: appDelegate.container.appState.menuBarIcon) {
            MenuBarView()
                .environmentObject(appDelegate.container)
                .environmentObject(appDelegate.container.appState)
        }
    }
}
