import CocoaMQTT
import Foundation

class MQTTService: CocoaMQTTDelegate {
    private var mqtt: CocoaMQTT?
    private var config: MQTTConfig
    private let logger: AppLogger
    private var reconnectAttempts = 0
    private var maxReconnectDelay: TimeInterval = 60
    private var reconnectTask: DispatchWorkItem?

    var onConnectionStatusChanged: ((MQTTConnectionStatus) -> Void)?

    private var pendingTestContinuation: CheckedContinuation<Bool, Never>?

    init(config: MQTTConfig, logger: AppLogger) {
        self.config = config
        self.logger = logger
    }

    func updateConfig(_ newConfig: MQTTConfig) {
        config = newConfig
    }

    func connect() {
        disconnect()

        guard !config.broker.isEmpty else {
            Task { @MainActor in
                logger.warn("MQTT broker not configured")
            }
            return
        }

        let clientID = config.clientID
        let mqtt = CocoaMQTT(clientID: clientID, host: config.broker, port: config.port)
        mqtt.username = config.username.isEmpty ? nil : config.username
        mqtt.password = config.password.isEmpty ? nil : config.password
        mqtt.enableSSL = config.useTLS
        mqtt.keepAlive = 60
        mqtt.autoReconnect = false // We handle reconnection ourselves
        mqtt.delegate = self
        mqtt.allowUntrustCACertificate = true

        self.mqtt = mqtt

        Task { @MainActor in
            logger.info("Connecting to MQTT broker \(config.broker):\(config.port)...")
        }
        onConnectionStatusChanged?(.connecting)

        _ = mqtt.connect()
    }

    func disconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        mqtt?.disconnect()
        mqtt = nil
    }

    func publishDiscovery(for person: TrackedPerson) {
        let topic = config.discoveryTopic(for: person.deviceID)
        let payload: [String: Any] = [
            "name": NSNull(),  // null = inherit device name, prevents doubled entity IDs
            "unique_id": person.deviceID,
            "object_id": person.deviceID,  // controls entity_id: device_tracker.findmy_<name>
            "state_topic": config.stateTopic(for: person.deviceID),
            "json_attributes_topic": config.attributesTopic(for: person.deviceID),
            "payload_home": "home",
            "payload_not_home": "not_home",
            "source_type": "gps",
            "device": [
                "identifiers": [person.deviceID],
                "name": "FindMy \(person.name)",
                "manufacturer": "FindMy Tracker",
                "model": "Friend Location",
            ],
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let jsonString = String(data: data, encoding: .utf8)
        else {
            return
        }

        let message = CocoaMQTTMessage(topic: topic, string: jsonString, qos: .qos1, retained: true)
        mqtt?.publish(message)

        Task { @MainActor in
            logger.debug("Published discovery for \(person.name)")
        }
    }

    func publishState(for person: TrackedPerson, state: String) {
        let topic = config.stateTopic(for: person.deviceID)
        let message = CocoaMQTTMessage(topic: topic, string: state, qos: .qos1, retained: true)
        mqtt?.publish(message)

        Task { @MainActor in
            logger.debug("Published state '\(state)' for \(person.name)")
        }
    }

    func publishAttributes(for person: TrackedPerson) {
        let topic = config.attributesTopic(for: person.deviceID)
        var attrs: [String: Any] = [
            "source_type": "gps",
            "friendly_name": person.name,
        ]

        if let lat = person.lastLatitude {
            attrs["latitude"] = lat
        }
        if let lon = person.lastLongitude {
            attrs["longitude"] = lon
        }
        if let address = person.lastAddress {
            attrs["address"] = address
        }
        attrs["gps_accuracy"] = 100

        if let updated = person.lastUpdated {
            let formatter = ISO8601DateFormatter()
            attrs["last_updated"] = formatter.string(from: updated)
        }

        guard let data = try? JSONSerialization.data(withJSONObject: attrs),
              let jsonString = String(data: data, encoding: .utf8)
        else {
            return
        }

        let message = CocoaMQTTMessage(topic: topic, string: jsonString, qos: .qos1, retained: true)
        mqtt?.publish(message)
    }

    func testConnection() async -> Bool {
        return await withCheckedContinuation { continuation in
            self.pendingTestContinuation = continuation

            let clientID = "findmy_test_\(Int.random(in: 1000...9999))"
            let testMqtt = CocoaMQTT(clientID: clientID, host: config.broker, port: config.port)
            testMqtt.username = config.username.isEmpty ? nil : config.username
            testMqtt.password = config.password.isEmpty ? nil : config.password
            testMqtt.enableSSL = config.useTLS
            testMqtt.keepAlive = 10
            testMqtt.delegate = self
            testMqtt.allowUntrustCACertificate = true

            // Timeout after 10 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                if let cont = self?.pendingTestContinuation {
                    self?.pendingTestContinuation = nil
                    cont.resume(returning: false)
                }
                testMqtt.disconnect()
            }

            _ = testMqtt.connect()
        }
    }

    private func scheduleReconnect() {
        reconnectTask?.cancel()
        let delay = min(pow(2.0, Double(reconnectAttempts)), maxReconnectDelay)
        reconnectAttempts += 1

        Task { @MainActor in
            logger.info("Reconnecting to MQTT in \(Int(delay))s (attempt \(reconnectAttempts))...")
        }

        let item = DispatchWorkItem { [weak self] in
            self?.connect()
        }
        reconnectTask = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    // MARK: - CocoaMQTTDelegate

    func mqtt(_ mqtt: CocoaMQTT, didConnectAck ack: CocoaMQTTConnAck) {
        if ack == .accept {
            reconnectAttempts = 0

            // Handle test connection
            if let cont = pendingTestContinuation {
                pendingTestContinuation = nil
                mqtt.disconnect()
                cont.resume(returning: true)
                return
            }

            Task { @MainActor in
                logger.info("MQTT connected successfully")
            }
            onConnectionStatusChanged?(.connected)
        } else {
            if let cont = pendingTestContinuation {
                pendingTestContinuation = nil
                cont.resume(returning: false)
                return
            }

            Task { @MainActor in
                logger.error("MQTT connection rejected: \(ack)")
            }
            onConnectionStatusChanged?(.error)
        }
    }

    func mqttDidDisconnect(_ mqtt: CocoaMQTT, withError err: (any Error)?) {
        if let cont = pendingTestContinuation {
            pendingTestContinuation = nil
            cont.resume(returning: false)
            return
        }

        if let error = err {
            Task { @MainActor in
                logger.error("MQTT disconnected: \(error.localizedDescription)")
            }
            onConnectionStatusChanged?(.error)
            // Only auto-reconnect if this is our main connection
            if mqtt === self.mqtt {
                scheduleReconnect()
            }
        } else {
            onConnectionStatusChanged?(.disconnected)
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didStateChangeTo state: CocoaMQTTConnState) {}
    func mqtt(_ mqtt: CocoaMQTT, didPublishMessage message: CocoaMQTTMessage, id: UInt16) {}
    func mqtt(_ mqtt: CocoaMQTT, didPublishAck id: UInt16) {}
    func mqtt(_ mqtt: CocoaMQTT, didReceiveMessage message: CocoaMQTTMessage, id: UInt16) {}
    func mqtt(_ mqtt: CocoaMQTT, didSubscribeTopics success: NSDictionary, failed: [String]) {}
    func mqtt(_ mqtt: CocoaMQTT, didUnsubscribeTopics topics: [String]) {}
    func mqttDidPing(_ mqtt: CocoaMQTT) {}
    func mqttDidReceivePong(_ mqtt: CocoaMQTT) {}
}
