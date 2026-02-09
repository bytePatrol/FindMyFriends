import SwiftUI

struct PeopleListView: View {
    @EnvironmentObject var container: ServiceContainer
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Scan button
            Button(action: {
                container.trackingEngine.scanPeople()
            }) {
                Label("Scan People", systemImage: "person.crop.circle.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .disabled(appState.trackingStatus == .running)
            .padding(8)

            Divider()

            // People list
            if appState.trackedPeople.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "person.3")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("No people discovered yet")
                        .foregroundColor(.secondary)
                    Text("Click 'Scan People' to find friends in Find My")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(appState.trackedPeople.indices, id: \.self) { index in
                            PersonRow(person: $appState.trackedPeople[index])
                            Divider()
                        }
                    }
                }
            }

            Divider()

            // Bottom controls
            HStack(spacing: 4) {
                Button(action: { container.showMQTTSettings = true }) {
                    Image(systemName: "network")
                }
                .help("MQTT Settings")

                Button(action: { container.showZonesSettings = true }) {
                    Image(systemName: "mappin.and.ellipse")
                }
                .help("Zone Settings")

                Button(action: { container.showSleepSettings = true }) {
                    Image(systemName: "moon.zzz")
                }
                .help("Sleep Schedule")

                Button(action: { container.showAISettings = true }) {
                    Image(systemName: "brain")
                }
                .help("AI-Enhanced Location")

                Spacer()

                Button(action: {
                    ExportImport.exportSettings(appState.exportableSettings())
                }) {
                    Image(systemName: "square.and.arrow.up")
                }
                .help("Export Settings")

                Button(action: {
                    if let settings = ExportImport.importSettings() {
                        appState.applyImported(settings)
                    }
                }) {
                    Image(systemName: "square.and.arrow.down")
                }
                .help("Import Settings")
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
    }
}

struct PersonRow: View {
    @Binding var person: TrackedPerson

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: $person.isEnabled)
                .toggleStyle(.checkbox)
                .labelsHidden()

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(person.name)
                        .fontWeight(person.isEnabled ? .semibold : .regular)
                    if !person.isAvailable {
                        Image(systemName: "location.slash")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
                Text(person.sidebarSummary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                if !person.lastUpdatedText.isEmpty {
                    Text(person.lastUpdatedText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
