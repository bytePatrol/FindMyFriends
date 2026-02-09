import Foundation

struct TrackedPerson: Codable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var isEnabled: Bool = false
    var deviceID: String

    var lastAddress: String?
    var lastLatitude: Double?
    var lastLongitude: Double?
    var lastState: String?
    var lastUpdated: Date?
    var lastMQTTPublish: Date?

    var isAvailable: Bool = true

    var sidebarSummary: String {
        if !isAvailable {
            return "Unavailable"
        }
        if let address = lastAddress {
            return address
        }
        return "No location"
    }

    var lastUpdatedText: String {
        guard let date = lastUpdated else { return "" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    static func sanitizedDeviceID(from name: String) -> String {
        let lowered = name.lowercased()
        let sanitized = lowered.map { char -> Character in
            if char.isLetter || char.isNumber {
                return char
            }
            return "_"
        }
        let result = String(sanitized)
            .components(separatedBy: "_")
            .filter { !$0.isEmpty }
            .joined(separator: "_")
        return "findmy_\(result)"
    }

    init(name: String, isEnabled: Bool = false) {
        self.id = UUID()
        self.name = name
        self.isEnabled = isEnabled
        self.deviceID = Self.sanitizedDeviceID(from: name)
    }
}
