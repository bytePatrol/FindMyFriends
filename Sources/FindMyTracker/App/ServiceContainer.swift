import Foundation
import SwiftUI

@MainActor
class ServiceContainer: ObservableObject {
    let appState = AppState()

    @Published var showMQTTSettings = false
    @Published var showZonesSettings = false
    @Published var showSleepSettings = false
    @Published var showAISettings = false

    private(set) var permissionsService: PermissionsService!
    private(set) var findMyService: FindMyService!
    private(set) var geocodingService: GeocodingService!
    private(set) var mqttService: MQTTService!
    private(set) var visionLocationService: VisionLocationService!
    private(set) var trackingEngine: TrackingEngine!
    private(set) var logger: AppLogger!

    func setup() {
        logger = AppLogger.shared
        logger.appState = appState

        appState.load()

        permissionsService = PermissionsService()
        findMyService = FindMyService(logger: logger)
        geocodingService = GeocodingService(logger: logger)
        mqttService = MQTTService(config: appState.mqttConfig, logger: logger)
        visionLocationService = VisionLocationService(logger: logger)
        trackingEngine = TrackingEngine(
            appState: appState,
            findMyService: findMyService,
            geocodingService: geocodingService,
            mqttService: mqttService,
            visionLocationService: visionLocationService,
            logger: logger
        )

        mqttService.onConnectionStatusChanged = { [weak self] status in
            Task { @MainActor in
                self?.appState.mqttConnectionStatus = status
            }
        }

        Task {
            appState.hasAccessibilityPermission = permissionsService.checkAccessibility()
            appState.hasAutomationPermission = await permissionsService.checkAutomation()
        }
    }

    func teardown() {
        trackingEngine?.stopTracking()
        mqttService?.disconnect()
        appState.save()
    }
}
