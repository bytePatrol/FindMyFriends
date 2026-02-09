import SwiftUI

struct MainWindowView: View {
    @EnvironmentObject var container: ServiceContainer
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            if !appState.permissionsGranted {
                PermissionsView()
            } else {
                HSplitView {
                    // Left sidebar
                    PeopleListView()
                        .frame(minWidth: 200, idealWidth: 250, maxWidth: 300)

                    // Right content
                    VStack(spacing: 0) {
                        TrackingControlsView()
                        Divider()
                        LogView()
                    }
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { container.showMQTTSettings },
            set: { container.showMQTTSettings = $0 }
        )) {
            MQTTSettingsView()
        }
        .sheet(isPresented: Binding(
            get: { container.showZonesSettings },
            set: { container.showZonesSettings = $0 }
        )) {
            ZonesSettingsView()
        }
        .sheet(isPresented: Binding(
            get: { container.showSleepSettings },
            set: { container.showSleepSettings = $0 }
        )) {
            SleepSettingsView()
        }
        .sheet(isPresented: Binding(
            get: { container.showAISettings },
            set: { container.showAISettings = $0 }
        )) {
            AISettingsView()
        }
    }
}
