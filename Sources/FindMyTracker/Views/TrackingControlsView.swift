import SwiftUI

struct TrackingControlsView: View {
    @EnvironmentObject var container: ServiceContainer
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Top row: status + action buttons
            HStack(spacing: 8) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)

                Text(appState.statusText)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)

                Spacer()

                if appState.trackingStatus == .stopped {
                    Button("Start") {
                        container.trackingEngine.startTracking()
                    }
                    .disabled(appState.enabledPeople.isEmpty || appState.mqttConfig.broker.isEmpty)
                    .help(appState.enabledPeople.isEmpty ? "Enable at least one person" :
                          appState.mqttConfig.broker.isEmpty ? "Configure MQTT first" : "Start tracking")
                }

                if appState.trackingStatus == .running || appState.trackingStatus == .sleeping {
                    Button("Pause") {
                        container.trackingEngine.pauseTracking()
                    }
                }

                if appState.trackingStatus == .paused {
                    Button("Resume") {
                        container.trackingEngine.resumeTracking()
                    }
                }

                if appState.trackingStatus != .stopped {
                    Button("Stop") {
                        container.trackingEngine.stopTracking()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            Divider()

            // Bottom row: interval steppers
            HStack(spacing: 12) {
                Stepper(
                    "Min: \(appState.pollingIntervalMin)s",
                    value: $appState.pollingIntervalMin,
                    in: 30...appState.pollingIntervalMax,
                    step: 15
                )

                Stepper(
                    "Max: \(appState.pollingIntervalMax)s",
                    value: $appState.pollingIntervalMax,
                    in: appState.pollingIntervalMin...300,
                    step: 15
                )
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
        .background(Color(.controlBackgroundColor))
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
