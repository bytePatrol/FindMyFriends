import Foundation

@MainActor
class TrackingEngine: ObservableObject {
    private let appState: AppState
    private let findMyService: FindMyService
    private let geocodingService: GeocodingService
    private let mqttService: MQTTService
    private let visionLocationService: VisionLocationService
    private let logger: AppLogger

    private var pollingTask: Task<Void, Never>?
    private var countdownTask: Task<Void, Never>?
    private var publishedSinceStart: Set<UUID> = []

    init(
        appState: AppState,
        findMyService: FindMyService,
        geocodingService: GeocodingService,
        mqttService: MQTTService,
        visionLocationService: VisionLocationService,
        logger: AppLogger
    ) {
        self.appState = appState
        self.findMyService = findMyService
        self.geocodingService = geocodingService
        self.mqttService = mqttService
        self.visionLocationService = visionLocationService
        self.logger = logger
    }

    func scanPeople() {
        let entries = findMyService.scanPeople()
        var updatedPeople = appState.trackedPeople

        for entry in entries {
            if !updatedPeople.contains(where: { $0.name == entry.name }) {
                let person = TrackedPerson(name: entry.name)
                updatedPeople.append(person)
                logger.info("Discovered new person: \(entry.name)")
            }
        }

        // Mark people as unavailable if not in sidebar
        let sidebarNames = Set(entries.map { $0.name })
        for i in updatedPeople.indices {
            updatedPeople[i].isAvailable = sidebarNames.contains(updatedPeople[i].name)
        }

        appState.trackedPeople = updatedPeople
        appState.save()
    }

    func startTracking() {
        guard appState.trackingStatus != .running && appState.trackingStatus != .sleeping else { return }

        logger.info("Starting tracking...")
        publishedSinceStart.removeAll()
        mqttService.connect()

        appState.trackingStatus = .running

        // Wait for MQTT connection, then publish discovery + start polling
        pollingTask = Task { [weak self] in
            guard let self = self else { return }

            // Wait up to 10s for MQTT to connect
            for _ in 0..<20 {
                if appState.mqttConnectionStatus == .connected { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }

            if appState.mqttConnectionStatus == .connected {
                logger.info("MQTT connected, publishing discovery...")
                for person in appState.enabledPeople {
                    mqttService.publishDiscovery(for: person)
                }
            } else {
                logger.warn("MQTT not connected yet, discovery will publish on first poll")
            }

            // Start the actual polling loop
            await runPollingLoop()
        }
    }

    func pauseTracking() {
        guard appState.trackingStatus == .running || appState.trackingStatus == .sleeping else { return }
        logger.info("Pausing tracking...")
        pollingTask?.cancel()
        countdownTask?.cancel()
        appState.trackingStatus = .paused
        appState.currentlyPollingPerson = nil
    }

    func resumeTracking() {
        guard appState.trackingStatus == .paused else { return }
        logger.info("Resuming tracking...")
        appState.trackingStatus = .running

        pollingTask?.cancel()
        countdownTask?.cancel()
        pollingTask = Task { [weak self] in
            guard let self = self else { return }
            await runPollingLoop()
        }
    }

    func stopTracking() {
        logger.info("Stopping tracking...")
        pollingTask?.cancel()
        countdownTask?.cancel()
        pollingTask = nil
        countdownTask = nil
        mqttService.disconnect()
        appState.trackingStatus = .stopped
        appState.nextPollCountdown = 0
        appState.currentlyPollingPerson = nil
    }

    private func runPollingLoop() async {
        while !Task.isCancelled {
            // Check sleep schedule
            if appState.sleepEnabled && appState.isSleepTime {
                appState.trackingStatus = .sleeping
                appState.currentlyPollingPerson = nil
                logger.info("Sleep mode active until \(appState.sleepEndFormatted)")

                while appState.sleepEnabled && appState.isSleepTime && !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 60_000_000_000) // Check every 60s
                }

                guard !Task.isCancelled else { return }
                logger.info("Sleep ended, resuming tracking")
                appState.trackingStatus = .running

                // Re-publish discovery for all enabled people after waking
                if appState.mqttConnectionStatus == .connected {
                    for person in appState.enabledPeople {
                        mqttService.publishDiscovery(for: person)
                    }
                }
            }

            let enabledPeople = appState.enabledPeople
            guard !enabledPeople.isEmpty else {
                logger.warn("No people enabled for tracking")
                let sleepInterval = Int.random(in: appState.pollingIntervalMin...appState.pollingIntervalMax)
                startCountdown(seconds: sleepInterval)
                try? await Task.sleep(nanoseconds: UInt64(sleepInterval) * 1_000_000_000)
                continue
            }

            let totalInterval = Int.random(in: appState.pollingIntervalMin...appState.pollingIntervalMax)
            let intervalPerPerson = max(totalInterval / enabledPeople.count, 10)
            logger.debug("Next cycle: \(totalInterval)s total (\(intervalPerPerson)s per person)")

            for person in enabledPeople {
                guard !Task.isCancelled else { return }

                // Re-publish discovery if MQTT reconnected
                if appState.mqttConnectionStatus == .connected {
                    if !publishedSinceStart.contains(person.id) {
                        mqttService.publishDiscovery(for: person)
                    }
                }

                appState.currentlyPollingPerson = person.name
                await pollPerson(person)
                appState.currentlyPollingPerson = nil

                guard !Task.isCancelled else { return }

                startCountdown(seconds: intervalPerPerson)
                try? await Task.sleep(nanoseconds: UInt64(intervalPerPerson) * 1_000_000_000)
            }
        }
    }

    private func pollPerson(_ person: TrackedPerson) async {
        logger.info("Polling \(person.name)...")

        // Extract location from Find My
        guard let extraction = findMyService.extractLocation(for: person.name) else {
            logger.warn("Could not extract location for \(person.name)")
            if let index = appState.trackedPeople.firstIndex(where: { $0.id == person.id }) {
                appState.trackedPeople[index].isAvailable = false
            }
            return
        }

        var geocodableAddress = extraction.geocodableAddress
        let displayAddress = extraction.displayAddress

        // AI-enhanced location: when address is a neighborhood (not a street address),
        // capture Find My screenshot and use Claude vision to read the actual location
        var aiCoordinates: (latitude: Double, longitude: Double)?
        if appState.aiEnhancedLocationEnabled,
           !appState.anthropicAPIKey.isEmpty,
           !VisionLocationService.isStreetAddress(geocodableAddress) {
            logger.info("Neighborhood detected for \(person.name): \"\(geocodableAddress)\" — trying AI vision...")
            if let visionResult = await visionLocationService.enhanceLocation(
                originalAddress: geocodableAddress,
                apiKey: appState.anthropicAPIKey,
                modelID: appState.aiModelID
            ) {
                switch visionResult {
                case .coordinates(let lat, let lon):
                    logger.info("AI vision GPS for \(person.name): \(lat), \(lon)")
                    aiCoordinates = (lat, lon)
                case .address(let addr):
                    logger.info("AI enhanced address for \(person.name): \(addr)")
                    geocodableAddress = addr
                }
            }
        }

        // Geocode the address, or use AI-provided coordinates directly
        let geocodeResult: GeocodingResult?
        if let coords = aiCoordinates {
            geocodeResult = GeocodingResult(latitude: coords.latitude, longitude: coords.longitude, displayName: geocodableAddress)
        } else {
            geocodeResult = await geocodingService.geocode(address: geocodableAddress)
        }

        guard let index = appState.trackedPeople.firstIndex(where: { $0.id == person.id }) else {
            return
        }

        let previousLat = appState.trackedPeople[index].lastLatitude
        let previousLon = appState.trackedPeople[index].lastLongitude
        let previousAddress = appState.trackedPeople[index].lastAddress

        // Update person data
        appState.trackedPeople[index].lastAddress = displayAddress
        appState.trackedPeople[index].lastUpdated = Date()
        appState.trackedPeople[index].isAvailable = true

        if let geo = geocodeResult {
            appState.trackedPeople[index].lastLatitude = geo.latitude
            appState.trackedPeople[index].lastLongitude = geo.longitude

            let state = Haversine.determineState(
                latitude: geo.latitude,
                longitude: geo.longitude,
                zones: appState.knownLocations
            )
            appState.trackedPeople[index].lastState = state

            // Always publish on first poll since tracking started
            let isFirstPublish = !publishedSinceStart.contains(person.id)

            // Check if location changed significantly
            var shouldPublish = isFirstPublish
            if !shouldPublish {
                if let prevLat = previousLat, let prevLon = previousLon {
                    let distance = Haversine.distance(
                        lat1: prevLat, lon1: prevLon,
                        lat2: geo.latitude, lon2: geo.longitude
                    )
                    if distance > appState.movementThresholdMeters {
                        logger.info("\(person.name) moved \(Int(distance))m")
                        shouldPublish = true
                    }
                } else {
                    shouldPublish = true // First location ever
                }

                if displayAddress != previousAddress {
                    shouldPublish = true
                }
            }

            if shouldPublish {
                let updatedPerson = appState.trackedPeople[index]
                mqttService.publishState(for: updatedPerson, state: state)
                mqttService.publishAttributes(for: updatedPerson)
                appState.trackedPeople[index].lastMQTTPublish = Date()
                publishedSinceStart.insert(person.id)
                logger.info("Published \(person.name): \(state) at \(displayAddress)")
            } else {
                logger.debug("No significant change for \(person.name), skipping publish")
            }
        } else {
            logger.warn("Geocoding failed for \(person.name), publishing address only")
            let updatedPerson = appState.trackedPeople[index]
            mqttService.publishState(for: updatedPerson, state: "unknown")
            mqttService.publishAttributes(for: updatedPerson)
        }

        appState.save()
    }

    private func startCountdown(seconds: Int) {
        countdownTask?.cancel()
        appState.nextPollCountdown = seconds

        countdownTask = Task { [weak self] in
            guard let self = self else { return }
            var remaining = seconds
            while remaining > 0 && !Task.isCancelled {
                appState.nextPollCountdown = remaining
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                remaining -= 1
            }
            if !Task.isCancelled {
                appState.nextPollCountdown = 0
            }
        }
    }
}
