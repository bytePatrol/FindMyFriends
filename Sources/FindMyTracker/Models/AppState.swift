import Foundation
import SwiftUI

enum TrackingStatus: String, Codable {
    case stopped = "Stopped"
    case running = "Running"
    case paused = "Paused"
    case sleeping = "Sleeping"
}

struct ExportableSettings: Codable {
    var trackedPeople: [TrackedPerson]
    var knownLocations: [KnownLocation]
    var mqttConfig: MQTTConfig
    var pollingIntervalMin: Int
    var pollingIntervalMax: Int
    var movementThresholdMeters: Double
    var sleepEnabled: Bool
    var sleepStartHour: Int
    var sleepStartMinute: Int
    var sleepEndHour: Int
    var sleepEndMinute: Int
}

@MainActor
class AppState: ObservableObject {
    @Published var trackedPeople: [TrackedPerson] = []
    @Published var knownLocations: [KnownLocation] = []
    @Published var mqttConfig: MQTTConfig = MQTTConfig()
    @Published var mqttConnectionStatus: MQTTConnectionStatus = .disconnected
    @Published var trackingStatus: TrackingStatus = .stopped
    @Published var nextPollCountdown: Int = 0
    @Published var pollingIntervalMin: Int = 60
    @Published var pollingIntervalMax: Int = 120
    @Published var movementThresholdMeters: Double = 50
    @Published var currentlyPollingPerson: String?

    @Published var hasAccessibilityPermission: Bool = false
    @Published var hasAutomationPermission: Bool = false

    @Published var sleepEnabled: Bool = false
    @Published var sleepStartHour: Int = 23
    @Published var sleepStartMinute: Int = 0
    @Published var sleepEndHour: Int = 7
    @Published var sleepEndMinute: Int = 0

    @Published var aiEnhancedLocationEnabled: Bool = false
    @Published var anthropicAPIKey: String = ""
    @Published var aiModelID: String = "claude-haiku-4-5-20251001"
    @Published var hasScreenRecordingPermission: Bool = false

    @Published var logEntries: [LogEntry] = []

    var permissionsGranted: Bool {
        hasAccessibilityPermission && hasAutomationPermission
    }

    var enabledPeople: [TrackedPerson] {
        trackedPeople.filter { $0.isEnabled }
    }

    var menuBarIcon: String {
        switch trackingStatus {
        case .running: return "location.fill"
        case .paused: return "location.slash"
        case .stopped: return "location"
        case .sleeping: return "moon.zzz"
        }
    }

    var isSleepTime: Bool {
        let calendar = Calendar.current
        let now = calendar.dateComponents([.hour, .minute], from: Date())
        guard let nowHour = now.hour, let nowMinute = now.minute else { return false }

        let nowMinutes = nowHour * 60 + nowMinute
        let startMinutes = sleepStartHour * 60 + sleepStartMinute
        let endMinutes = sleepEndHour * 60 + sleepEndMinute

        if startMinutes <= endMinutes {
            // Same-day range (e.g. 13:00–17:00)
            return nowMinutes >= startMinutes && nowMinutes < endMinutes
        } else {
            // Overnight range (e.g. 23:00–07:00)
            return nowMinutes >= startMinutes || nowMinutes < endMinutes
        }
    }

    var sleepStartFormatted: String {
        formatTime(hour: sleepStartHour, minute: sleepStartMinute)
    }

    var sleepEndFormatted: String {
        formatTime(hour: sleepEndHour, minute: sleepEndMinute)
    }

    var statusText: String {
        switch trackingStatus {
        case .running:
            let count = enabledPeople.count
            if let polling = currentlyPollingPerson {
                return "Polling \(polling)..."
            }
            return "Tracking \(count) \(count == 1 ? "person" : "people") · Next poll in \(nextPollCountdown)s"
        case .paused:
            return "Paused"
        case .stopped:
            return "Stopped"
        case .sleeping:
            return "Sleeping until \(sleepEndFormatted)"
        }
    }

    private let defaults = UserDefaults.standard
    private let peopleKey = "trackedPeople"
    private let locationsKey = "knownLocations"
    private let mqttKey = "mqttConfig"
    private let intervalMinKey = "pollingIntervalMin"
    private let intervalMaxKey = "pollingIntervalMax"
    private let thresholdKey = "movementThreshold"
    private let sleepEnabledKey = "sleepEnabled"
    private let sleepStartHourKey = "sleepStartHour"
    private let sleepStartMinuteKey = "sleepStartMinute"
    private let sleepEndHourKey = "sleepEndHour"
    private let sleepEndMinuteKey = "sleepEndMinute"
    private let aiEnabledKey = "aiEnhancedLocationEnabled"
    private let anthropicAPIKeyKey = "anthropicAPIKey"
    private let aiModelIDKey = "aiModelID"

    func save() {
        if let data = try? JSONEncoder().encode(trackedPeople) {
            defaults.set(data, forKey: peopleKey)
        }
        if let data = try? JSONEncoder().encode(knownLocations) {
            defaults.set(data, forKey: locationsKey)
        }
        if let data = try? JSONEncoder().encode(mqttConfig) {
            defaults.set(data, forKey: mqttKey)
        }
        defaults.set(pollingIntervalMin, forKey: intervalMinKey)
        defaults.set(pollingIntervalMax, forKey: intervalMaxKey)
        defaults.set(movementThresholdMeters, forKey: thresholdKey)
        defaults.set(sleepEnabled, forKey: sleepEnabledKey)
        defaults.set(sleepStartHour, forKey: sleepStartHourKey)
        defaults.set(sleepStartMinute, forKey: sleepStartMinuteKey)
        defaults.set(sleepEndHour, forKey: sleepEndHourKey)
        defaults.set(sleepEndMinute, forKey: sleepEndMinuteKey)
        defaults.set(aiEnhancedLocationEnabled, forKey: aiEnabledKey)
        defaults.set(anthropicAPIKey, forKey: anthropicAPIKeyKey)
        defaults.set(aiModelID, forKey: aiModelIDKey)
    }

    func load() {
        if let data = defaults.data(forKey: peopleKey),
           let people = try? JSONDecoder().decode([TrackedPerson].self, from: data) {
            trackedPeople = people
        }
        if let data = defaults.data(forKey: locationsKey),
           let locations = try? JSONDecoder().decode([KnownLocation].self, from: data) {
            knownLocations = locations
        }
        if let data = defaults.data(forKey: mqttKey),
           let config = try? JSONDecoder().decode(MQTTConfig.self, from: data) {
            mqttConfig = config
        }
        if defaults.object(forKey: intervalMinKey) != nil {
            pollingIntervalMin = defaults.integer(forKey: intervalMinKey)
        }
        if defaults.object(forKey: intervalMaxKey) != nil {
            pollingIntervalMax = defaults.integer(forKey: intervalMaxKey)
        }
        if defaults.object(forKey: thresholdKey) != nil {
            movementThresholdMeters = defaults.double(forKey: thresholdKey)
        }
        if defaults.object(forKey: sleepEnabledKey) != nil {
            sleepEnabled = defaults.bool(forKey: sleepEnabledKey)
        }
        if defaults.object(forKey: sleepStartHourKey) != nil {
            sleepStartHour = defaults.integer(forKey: sleepStartHourKey)
        }
        if defaults.object(forKey: sleepStartMinuteKey) != nil {
            sleepStartMinute = defaults.integer(forKey: sleepStartMinuteKey)
        }
        if defaults.object(forKey: sleepEndHourKey) != nil {
            sleepEndHour = defaults.integer(forKey: sleepEndHourKey)
        }
        if defaults.object(forKey: sleepEndMinuteKey) != nil {
            sleepEndMinute = defaults.integer(forKey: sleepEndMinuteKey)
        }
        if defaults.object(forKey: aiEnabledKey) != nil {
            aiEnhancedLocationEnabled = defaults.bool(forKey: aiEnabledKey)
        }
        if let key = defaults.string(forKey: anthropicAPIKeyKey) {
            anthropicAPIKey = key
        }
        if let model = defaults.string(forKey: aiModelIDKey) {
            aiModelID = model
        }
    }

    func exportableSettings() -> ExportableSettings {
        ExportableSettings(
            trackedPeople: trackedPeople,
            knownLocations: knownLocations,
            mqttConfig: mqttConfig,
            pollingIntervalMin: pollingIntervalMin,
            pollingIntervalMax: pollingIntervalMax,
            movementThresholdMeters: movementThresholdMeters,
            sleepEnabled: sleepEnabled,
            sleepStartHour: sleepStartHour,
            sleepStartMinute: sleepStartMinute,
            sleepEndHour: sleepEndHour,
            sleepEndMinute: sleepEndMinute
        )
    }

    func applyImported(_ settings: ExportableSettings) {
        trackedPeople = settings.trackedPeople
        knownLocations = settings.knownLocations
        mqttConfig = settings.mqttConfig
        pollingIntervalMin = settings.pollingIntervalMin
        pollingIntervalMax = settings.pollingIntervalMax
        movementThresholdMeters = settings.movementThresholdMeters
        sleepEnabled = settings.sleepEnabled
        sleepStartHour = settings.sleepStartHour
        sleepStartMinute = settings.sleepStartMinute
        sleepEndHour = settings.sleepEndHour
        sleepEndMinute = settings.sleepEndMinute
        save()
    }

    private func formatTime(hour: Int, minute: Int) -> String {
        let period = hour >= 12 ? "PM" : "AM"
        let displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour)
        return String(format: "%d:%02d %@", displayHour, minute, period)
    }
}
