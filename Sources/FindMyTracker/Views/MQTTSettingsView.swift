import SwiftUI

struct MQTTSettingsView: View {
    @EnvironmentObject var container: ServiceContainer
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    @State private var broker: String = ""
    @State private var port: String = "1883"
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var useTLS: Bool = false
    @State private var topicPrefix: String = "homeassistant"
    @State private var testResult: TestResult?
    @State private var isTesting: Bool = false

    enum TestResult {
        case success
        case failure
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("MQTT Settings")
                .font(.title2)
                .fontWeight(.bold)

            Form {
                TextField("Broker:", text: $broker)
                    .textFieldStyle(.roundedBorder)

                TextField("Port:", text: $port)
                    .textFieldStyle(.roundedBorder)

                TextField("Username:", text: $username)
                    .textFieldStyle(.roundedBorder)

                SecureField("Password:", text: $password)
                    .textFieldStyle(.roundedBorder)

                Toggle("Use TLS", isOn: $useTLS)

                TextField("Topic Prefix:", text: $topicPrefix)
                    .textFieldStyle(.roundedBorder)
            }

            // Connection status
            HStack {
                Circle()
                    .fill(mqttStatusColor)
                    .frame(width: 8, height: 8)
                Text(appState.mqttConnectionStatus.rawValue)
                    .font(.caption)
                    .foregroundColor(.secondary)

                if let result = testResult {
                    Spacer()
                    Image(systemName: result == .success ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(result == .success ? .green : .red)
                    Text(result == .success ? "Connection successful" : "Connection failed")
                        .font(.caption)
                        .foregroundColor(result == .success ? .green : .red)
                }
            }

            HStack {
                Button("Test Connection") {
                    testConnection()
                }
                .disabled(broker.isEmpty || isTesting)

                Spacer()

                Button("Cancel") {
                    dismiss()
                }

                Button("Save") {
                    saveConfig()
                    dismiss()
                }
                .keyboardShortcut(.return)
            }
        }
        .padding(20)
        .frame(width: 450, height: 350)
        .onAppear {
            broker = appState.mqttConfig.broker
            port = String(appState.mqttConfig.port)
            username = appState.mqttConfig.username
            password = appState.mqttConfig.password
            useTLS = appState.mqttConfig.useTLS
            topicPrefix = appState.mqttConfig.topicPrefix
        }
    }

    var mqttStatusColor: Color {
        switch appState.mqttConnectionStatus {
        case .connected: return .green
        case .connecting: return .yellow
        case .disconnected: return .gray
        case .error: return .red
        }
    }

    private func saveConfig() {
        var config = appState.mqttConfig
        config.broker = broker
        config.port = UInt16(port) ?? 1883
        config.username = username
        config.password = password
        config.useTLS = useTLS
        config.topicPrefix = topicPrefix
        appState.mqttConfig = config
        container.mqttService.updateConfig(config)
        appState.save()
    }

    private func testConnection() {
        isTesting = true
        testResult = nil
        saveConfig()

        Task {
            let success = await container.mqttService.testConnection()
            isTesting = false
            testResult = success ? .success : .failure
        }
    }
}
