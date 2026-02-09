import SwiftUI

struct AISettingsView: View {
    @EnvironmentObject var container: ServiceContainer
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    @State private var aiEnabled: Bool = false
    @State private var apiKey: String = ""
    @State private var selectedModel: String = "claude-haiku-4-5-20251001"
    @State private var hasScreenRecording: Bool = false
    @State private var isTesting: Bool = false
    @State private var testResultText: String?
    @State private var testSuccess: Bool?

    private let models: [(id: String, name: String)] = [
        ("claude-haiku-4-5-20251001", "Haiku 4.5 (Fast, ~$0.002/call)"),
        ("claude-sonnet-4-5-20250929", "Sonnet 4.5 (Accurate, ~$0.01/call)")
    ]

    var body: some View {
        VStack(spacing: 16) {
            Text("AI-Enhanced Location")
                .font(.title2)
                .fontWeight(.bold)

            Form {
                Toggle("Enable AI-enhanced location", isOn: $aiEnabled)

                SecureField("Anthropic API Key:", text: $apiKey)
                    .textFieldStyle(.roundedBorder)

                Picker("Model:", selection: $selectedModel) {
                    ForEach(models, id: \.id) { model in
                        Text(model.name).tag(model.id)
                    }
                }
            }

            // Screen Recording permission
            GroupBox {
                HStack {
                    Image(systemName: hasScreenRecording ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(hasScreenRecording ? .green : .red)
                    Text("Screen Recording Permission")
                        .font(.callout)

                    Spacer()

                    if !hasScreenRecording {
                        Button("Grant") {
                            container.permissionsService.requestScreenRecording()
                        }
                        .font(.callout)
                    }
                }
            }

            Text("When Find My shows only a neighborhood name instead of a street address, this feature captures a screenshot of the Find My map and uses Claude's vision to read the actual location from visible street names. Requires Screen Recording permission.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // Test result
            if isTesting || testResultText != nil {
                GroupBox {
                    HStack(spacing: 8) {
                        if isTesting {
                            ProgressView()
                                .controlSize(.small)
                            Text("Capturing screenshot and querying AI...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else if let text = testResultText {
                            Image(systemName: testSuccess == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(testSuccess == true ? .green : .red)
                            Text(text)
                                .font(.caption)
                                .foregroundColor(testSuccess == true ? .primary : .red)
                                .textSelection(.enabled)
                        }
                        Spacer()
                    }
                }
            }

            HStack {
                Button("Test AI Vision") {
                    testAIVision()
                }
                .disabled(apiKey.isEmpty || isTesting)

                Spacer()

                Button("Cancel") {
                    dismiss()
                }

                Button("Save") {
                    saveSettings()
                    dismiss()
                }
                .keyboardShortcut(.return)
            }
        }
        .padding(20)
        .frame(width: 480)
        .fixedSize(horizontal: true, vertical: true)
        .onAppear {
            aiEnabled = appState.aiEnhancedLocationEnabled
            apiKey = appState.anthropicAPIKey
            selectedModel = appState.aiModelID
            hasScreenRecording = container.permissionsService.checkScreenRecording()
        }
    }

    private func testAIVision() {
        isTesting = true
        testResultText = nil
        testSuccess = nil

        Task {
            let result = await container.visionLocationService.testVision(
                apiKey: apiKey,
                modelID: selectedModel
            )
            isTesting = false
            testSuccess = result.success
            if let visionResult = result.visionResult {
                switch visionResult {
                case .coordinates(let lat, let lon):
                    testResultText = "GPS: \(String(format: "%.6f", lat)), \(String(format: "%.6f", lon))"
                case .address(let addr):
                    testResultText = "Address: \(addr)"
                }
            } else if let error = result.error {
                testResultText = error
            } else {
                testResultText = "Test completed but no location detected"
            }
        }
    }

    private func saveSettings() {
        appState.aiEnhancedLocationEnabled = aiEnabled
        appState.anthropicAPIKey = apiKey
        appState.aiModelID = selectedModel
        appState.hasScreenRecordingPermission = container.permissionsService.checkScreenRecording()
        appState.save()
    }
}
