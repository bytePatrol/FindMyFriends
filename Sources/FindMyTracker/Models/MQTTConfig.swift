import Foundation

struct MQTTConfig: Codable {
    var broker: String = ""
    var port: UInt16 = 1883
    var username: String = ""
    var password: String = ""
    var useTLS: Bool = false
    var topicPrefix: String = "homeassistant"
    var clientID: String = "findmy_tracker_\(ProcessInfo.processInfo.hostName.prefix(8))"

    func discoveryTopic(for deviceID: String) -> String {
        "\(topicPrefix)/device_tracker/\(deviceID)/config"
    }

    func stateTopic(for deviceID: String) -> String {
        "\(topicPrefix)/device_tracker/\(deviceID)/state"
    }

    func attributesTopic(for deviceID: String) -> String {
        "\(topicPrefix)/device_tracker/\(deviceID)/attributes"
    }
}

enum MQTTConnectionStatus: String {
    case disconnected = "Disconnected"
    case connecting = "Connecting..."
    case connected = "Connected"
    case error = "Error"
}
