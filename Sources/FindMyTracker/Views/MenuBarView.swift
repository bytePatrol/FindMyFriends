import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject var container: ServiceContainer
    @EnvironmentObject var appState: AppState
    @Environment(\.openWindow) var openWindow

    var body: some View {
        VStack(spacing: 0) {
            Text("FindMy Tracker")
                .font(.headline)
                .padding(.vertical, 4)

            Divider()

            // Status
            HStack {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                Text(appState.trackingStatus.rawValue)
                    .font(.caption)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)

            if appState.trackingStatus == .running {
                Text("\(appState.enabledPeople.count) people tracked")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
            }

            if appState.trackingStatus == .sleeping {
                Text("Until \(appState.sleepEndFormatted)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
            }

            Divider()

            // Toggle tracking
            if appState.trackingStatus == .running || appState.trackingStatus == .sleeping {
                Button("Pause Tracking") {
                    container.trackingEngine.pauseTracking()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            } else if appState.trackingStatus == .paused {
                Button("Resume Tracking") {
                    container.trackingEngine.resumeTracking()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }

            Divider()

            Button("Open Window") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)

            Divider()

            Button("Quit") {
                container.teardown()
                NSApp.terminate(nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
        .frame(width: 200)
    }

    var statusColor: Color {
        switch appState.trackingStatus {
        case .running: return .green
        case .paused: return .yellow
        case .stopped: return .red
        case .sleeping: return .purple
        }
    }
}
