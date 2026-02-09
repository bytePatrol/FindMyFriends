import SwiftUI

struct ZonesSettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @State private var showAddZone = false
    @State private var selectedZoneID: UUID?

    var body: some View {
        VStack(spacing: 16) {
            Text("Known Zones")
                .font(.title2)
                .fontWeight(.bold)

            if appState.knownLocations.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "mappin.slash")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("No zones configured")
                        .foregroundColor(.secondary)
                    Text("Add zones to determine home/not_home state")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxHeight: .infinity)
            } else {
                Table(appState.knownLocations, selection: $selectedZoneID) {
                    TableColumn("Name", value: \.name)
                    TableColumn("Latitude") { zone in
                        Text(String(format: "%.6f", zone.latitude))
                    }
                    TableColumn("Longitude") { zone in
                        Text(String(format: "%.6f", zone.longitude))
                    }
                    TableColumn("Radius (m)") { zone in
                        Text(String(format: "%.0f", zone.radiusMeters))
                    }
                }
            }

            HStack {
                Button("Add Zone") {
                    showAddZone = true
                }

                Button("Remove Selected") {
                    if let id = selectedZoneID {
                        appState.knownLocations.removeAll { $0.id == id }
                        appState.save()
                        selectedZoneID = nil
                    }
                }
                .disabled(selectedZoneID == nil)

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.return)
            }
        }
        .padding(20)
        .frame(width: 600, height: 400)
        .sheet(isPresented: $showAddZone) {
            ZoneEditorView { zone in
                appState.knownLocations.append(zone)
                appState.save()
            }
        }
    }
}

struct ZoneEditorView: View {
    @Environment(\.dismiss) var dismiss
    @State private var name: String = ""
    @State private var latitude: String = ""
    @State private var longitude: String = ""
    @State private var radius: String = "100"

    var onSave: (KnownLocation) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("Add Zone")
                .font(.title3)
                .fontWeight(.bold)

            Form {
                TextField("Name:", text: $name)
                    .textFieldStyle(.roundedBorder)
                TextField("Latitude:", text: $latitude)
                    .textFieldStyle(.roundedBorder)
                TextField("Longitude:", text: $longitude)
                    .textFieldStyle(.roundedBorder)
                TextField("Radius (meters):", text: $radius)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Add") {
                    guard let lat = Double(latitude),
                          let lon = Double(longitude),
                          let rad = Double(radius),
                          !name.isEmpty else { return }
                    let zone = KnownLocation(name: name, latitude: lat, longitude: lon, radiusMeters: rad)
                    onSave(zone)
                    dismiss()
                }
                .keyboardShortcut(.return)
                .disabled(name.isEmpty || Double(latitude) == nil || Double(longitude) == nil)
            }
        }
        .padding(20)
        .frame(width: 350, height: 250)
    }
}
