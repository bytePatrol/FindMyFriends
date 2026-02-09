import SwiftUI

struct PermissionsView: View {
    @EnvironmentObject var container: ServiceContainer
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 24) {
            Text("FindMy Tracker Setup")
                .font(.title)
                .fontWeight(.bold)

            Text("This app needs Accessibility and Automation permissions to read location data from the Find My app.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .frame(maxWidth: 400)

            VStack(spacing: 16) {
                PermissionRow(
                    title: "Accessibility",
                    description: "Required to interact with Find My UI elements",
                    isGranted: appState.hasAccessibilityPermission,
                    grantAction: {
                        container.permissionsService.requestAccessibility()
                    },
                    checkAction: {
                        appState.hasAccessibilityPermission = container.permissionsService.checkAccessibility()
                    },
                    openSettingsAction: {
                        container.permissionsService.openAccessibilitySettings()
                    }
                )

                PermissionRow(
                    title: "Automation (Find My)",
                    description: "Required to send commands to Find My app",
                    isGranted: appState.hasAutomationPermission,
                    grantAction: {
                        Task {
                            appState.hasAutomationPermission = await container.permissionsService.checkAutomation()
                        }
                    },
                    checkAction: {
                        Task {
                            appState.hasAutomationPermission = await container.permissionsService.checkAutomation()
                        }
                    },
                    openSettingsAction: {
                        container.permissionsService.openAutomationSettings()
                    }
                )
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.controlBackgroundColor)))

            if appState.permissionsGranted {
                Text("All permissions granted!")
                    .foregroundColor(.green)
                    .fontWeight(.medium)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PermissionRow: View {
    let title: String
    let description: String
    let isGranted: Bool
    let grantAction: () -> Void
    let checkAction: () -> Void
    let openSettingsAction: () -> Void

    var body: some View {
        HStack {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(isGranted ? .green : .red)
                .font(.title2)

            VStack(alignment: .leading) {
                Text(title)
                    .fontWeight(.medium)
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !isGranted {
                Button("Grant") { grantAction() }
                Button("Check") { checkAction() }
                Button("Settings") { openSettingsAction() }
            }
        }
        .padding(.vertical, 4)
    }
}
