import Foundation

struct GeocodingResult {
    let latitude: Double
    let longitude: Double
    let displayName: String
}

private struct NominatimResponse: Codable {
    let lat: String
    let lon: String
    let display_name: String
}

private struct CacheEntry: Codable {
    let result: CachedResult
    let timestamp: Date

    struct CachedResult: Codable {
        let latitude: Double
        let longitude: Double
        let displayName: String
    }

    var isExpired: Bool {
        Date().timeIntervalSince(timestamp) > 300 // 5 min TTL
    }

    func toGeocodingResult() -> GeocodingResult {
        GeocodingResult(latitude: result.latitude, longitude: result.longitude, displayName: result.displayName)
    }
}

actor GeocodingService {
    private let logger: AppLogger
    private var memoryCache: [String: CacheEntry] = [:]
    private var lastRequestTime: Date = .distantPast
    private let cacheFileURL: URL
    private let session: URLSession

    init(logger: AppLogger) {
        self.logger = logger

        let configDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/findmy-tracker")
        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
        cacheFileURL = configDir.appendingPathComponent("geocode_cache.json")

        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = ["User-Agent": "FindMyTracker/1.0"]
        session = URLSession(configuration: config)

        // Inline cache load to avoid actor isolation issue in init
        if let data = try? Data(contentsOf: cacheFileURL),
           let cache = try? JSONDecoder().decode([String: CacheEntry].self, from: data) {
            memoryCache = cache.filter { !$0.value.isExpired }
        }
    }

    func geocode(address: String) async -> GeocodingResult? {
        // Check cache first
        if let cached = memoryCache[address], !cached.isExpired {
            await logger.debug("Geocode cache hit for: \(address)")
            return cached.toGeocodingResult()
        }

        // Try fallback strategies
        let queries = buildQueries(from: address)
        for query in queries {
            if let result = await performGeocode(query: query) {
                let entry = CacheEntry(
                    result: CacheEntry.CachedResult(
                        latitude: result.latitude,
                        longitude: result.longitude,
                        displayName: result.displayName
                    ),
                    timestamp: Date()
                )
                memoryCache[address] = entry
                saveDiskCache()
                return result
            }
        }

        await logger.warn("Geocoding failed for all queries derived from: \(address)")
        return nil
    }

    private func buildQueries(from address: String) -> [String] {
        var queries = [address]

        // Try with ", USA" appended
        if !address.lowercased().contains("usa") && !address.lowercased().contains("united states") {
            queries.append("\(address), USA")
        }

        // Drop first component (often a neighborhood or place name)
        let parts = address.components(separatedBy: ", ")
        if parts.count > 2 {
            queries.append(parts.dropFirst().joined(separator: ", "))
        }

        // City + state only (last two components)
        if parts.count > 2 {
            queries.append(parts.suffix(2).joined(separator: ", "))
        }

        return queries
    }

    private func performGeocode(query: String) async -> GeocodingResult? {
        // Rate limiting
        let timeSinceLastRequest = Date().timeIntervalSince(lastRequestTime)
        if timeSinceLastRequest < 1.1 {
            try? await Task.sleep(nanoseconds: UInt64((1.1 - timeSinceLastRequest) * 1_000_000_000))
        }
        lastRequestTime = Date()

        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://nominatim.openstreetmap.org/search?q=\(encoded)&format=json&limit=1") else {
            return nil
        }

        do {
            let (data, response) = try await session.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return nil
            }

            let results = try JSONDecoder().decode([NominatimResponse].self, from: data)
            guard let first = results.first,
                  let lat = Double(first.lat),
                  let lon = Double(first.lon) else {
                return nil
            }

            return GeocodingResult(latitude: lat, longitude: lon, displayName: first.display_name)
        } catch {
            await logger.debug("Geocode request failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func loadDiskCache() {
        guard let data = try? Data(contentsOf: cacheFileURL),
              let cache = try? JSONDecoder().decode([String: CacheEntry].self, from: data) else {
            return
        }
        memoryCache = cache.filter { !$0.value.isExpired }
    }

    private func saveDiskCache() {
        let validCache = memoryCache.filter { !$0.value.isExpired }
        if let data = try? JSONEncoder().encode(validCache) {
            try? data.write(to: cacheFileURL)
        }
    }
}
