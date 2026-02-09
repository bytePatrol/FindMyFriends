import SwiftUI

struct SleepSettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    @State private var startTime: Date = Date()
    @State private var endTime: Date = Date()

    var body: some View {
        VStack(spacing: 16) {
            Text("Sleep Schedule")
                .font(.title2)
                .fontWeight(.bold)

            Toggle("Enable Sleep Schedule", isOn: $appState.sleepEnabled)

            if appState.sleepEnabled {
                Form {
                    DatePicker(
                        "Sleep starts at:",
                        selection: $startTime,
                        displayedComponents: .hourAndMinute
                    )

                    DatePicker(
                        "Sleep ends at:",
                        selection: $endTime,
                        displayedComponents: .hourAndMinute
                    )
                }

                Text("Tracking pauses \(appState.sleepStartFormatted) – \(appState.sleepEndFormatted)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            HStack {
                Spacer()
                Button("Done") {
                    syncToAppState()
                    appState.save()
                    dismiss()
                }
                .keyboardShortcut(.return)
            }
        }
        .padding(20)
        .frame(width: 350, height: 250)
        .onAppear {
            startTime = dateFrom(hour: appState.sleepStartHour, minute: appState.sleepStartMinute)
            endTime = dateFrom(hour: appState.sleepEndHour, minute: appState.sleepEndMinute)
        }
        .onChange(of: startTime) { _ in syncToAppState() }
        .onChange(of: endTime) { _ in syncToAppState() }
    }

    private func syncToAppState() {
        let calendar = Calendar.current
        let startComponents = calendar.dateComponents([.hour, .minute], from: startTime)
        let endComponents = calendar.dateComponents([.hour, .minute], from: endTime)
        appState.sleepStartHour = startComponents.hour ?? 23
        appState.sleepStartMinute = startComponents.minute ?? 0
        appState.sleepEndHour = endComponents.hour ?? 7
        appState.sleepEndMinute = endComponents.minute ?? 0
    }

    private func dateFrom(hour: Int, minute: Int) -> Date {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        components.minute = minute
        return calendar.date(from: components) ?? Date()
    }
}
