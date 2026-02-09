import Foundation
import AppKit
import CoreGraphics

    enum VisionResult {
        case coordinates(latitude: Double, longitude: Double)
        case address(String)
    }

    struct TestResult {
        let success: Bool
        let visionResult: VisionResult?
        let rawResponse: String?
        let error: String?
    }

actor VisionLocationService {
    private let logger: AppLogger
    private let session: URLSession

    private static let visionPrompt = """
        Analyze this Find My map screenshot. There is a pin showing someone's location.

        Respond with EXACTLY ONE line in one of these formats (no other text):
        GPS: <latitude>, <longitude>
        ADDRESS: <street number> <street name>, <city>, <state>
        INTERSECTION: <street1> and <street2>, <city>, <state>
        UNKNOWN

        Prefer GPS if you can estimate coordinates from visible street names and the pin position. \
        Use your knowledge of real-world street locations to estimate latitude and longitude. \
        Use ADDRESS if you can see a specific street number. \
        Use INTERSECTION if the pin is near a corner of two streets. \
        Use UNKNOWN only if you truly cannot determine anything.
        """

    init(logger: AppLogger) {
        self.logger = logger

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
    }

    static func isStreetAddress(_ address: String) -> Bool {
        address.range(of: #"^\d+\s+"#, options: .regularExpression) != nil
    }

    // MARK: - Response Parsing

    static func parseResponse(_ text: String) -> VisionResult? {
        let lines = text.components(separatedBy: .newlines)

        for line in lines {
            // Strip markdown bold/italic markers
            let clean = line.replacingOccurrences(of: "**", with: "")
                           .replacingOccurrences(of: "__", with: "")
                           .trimmingCharacters(in: .whitespaces)

            // Check for UNKNOWN
            if clean.uppercased() == "UNKNOWN" {
                return nil
            }

            // GPS: <lat>, <lon>
            if let match = clean.range(of: #"GPS:\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)"#, options: .regularExpression) {
                let gpsStr = String(clean[match])
                let numbers = gpsStr.replacingOccurrences(of: "GPS:", with: "")
                    .components(separatedBy: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                if numbers.count == 2, let lat = Double(numbers[0]), let lon = Double(numbers[1]),
                   (-90...90).contains(lat), (-180...180).contains(lon) {
                    return .coordinates(latitude: lat, longitude: lon)
                }
            }

            // ADDRESS: <address>
            if let match = clean.range(of: #"ADDRESS:\s*(.+)"#, options: .regularExpression) {
                let addr = String(clean[match])
                    .replacingOccurrences(of: #"^ADDRESS:\s*"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
                if !addr.isEmpty {
                    return .address(addr)
                }
            }

            // INTERSECTION: <street1> and <street2>, <city>, <state>
            if let match = clean.range(of: #"INTERSECTION:\s*(.+)"#, options: .regularExpression) {
                let intersection = String(clean[match])
                    .replacingOccurrences(of: #"^INTERSECTION:\s*"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
                if !intersection.isEmpty {
                    // Normalize "&" to "and" for Nominatim compatibility
                    let normalized = intersection.replacingOccurrences(of: " & ", with: " and ")
                    return .address(normalized)
                }
            }
        }

        // Fallback: scan entire response for coordinate-like patterns
        let fullClean = text.replacingOccurrences(of: "**", with: "")
                            .replacingOccurrences(of: "__", with: "")
        if let coordMatch = fullClean.range(of: #"(-?\d{1,3}\.\d{3,})\s*,\s*(-?\d{1,3}\.\d{3,})"#, options: .regularExpression) {
            let coordStr = String(fullClean[coordMatch])
            let parts = coordStr.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]),
               (-90...90).contains(lat), (-180...180).contains(lon) {
                return .coordinates(latitude: lat, longitude: lon)
            }
        }

        // Fallback: look for intersection pattern with "&" or "and" anywhere in response
        for line in lines {
            let clean = line.replacingOccurrences(of: "**", with: "")
                           .replacingOccurrences(of: "__", with: "")
                           .trimmingCharacters(in: .whitespaces)
            if clean.range(of: #"\w+\s+(Ave|St|Dr|Blvd|Rd|Way|Ln|Ct|Pl)\s*[&]\s*\w+"#, options: .regularExpression) != nil {
                let normalized = clean.replacingOccurrences(of: " & ", with: " and ")
                return .address(normalized)
            }
        }

        return nil
    }

    // MARK: - API Calls

    private func callAPI(screenshotData: Data, prompt: String, apiKey: String, modelID: String) async -> Result<String, APIError> {
        let base64Image = screenshotData.base64EncodedString()

        let requestBody: [String: Any] = [
            "model": modelID,
            "max_tokens": 150,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        [
                            "type": "image",
                            "source": [
                                "type": "base64",
                                "media_type": "image/jpeg",
                                "data": base64Image
                            ]
                        ],
                        [
                            "type": "text",
                            "text": prompt
                        ]
                    ]
                ]
            ]
        ]

        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            return .failure(.other("Invalid API URL"))
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")

        guard let httpBody = try? JSONSerialization.data(withJSONObject: requestBody) else {
            return .failure(.other("Failed to serialize request"))
        }
        request.httpBody = httpBody

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                return .failure(.other("Invalid response"))
            }

            guard httpResponse.statusCode == 200 else {
                if httpResponse.statusCode == 401 {
                    return .failure(.unauthorized)
                }
                return .failure(.httpError(httpResponse.statusCode))
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let content = json["content"] as? [[String: Any]],
                  let firstBlock = content.first,
                  let text = firstBlock["text"] as? String else {
                return .failure(.other("Failed to parse API response"))
            }

            return .success(text)
        } catch {
            return .failure(.other(error.localizedDescription))
        }
    }

    enum APIError: Error {
        case unauthorized
        case httpError(Int)
        case other(String)

        var message: String {
            switch self {
            case .unauthorized: return "Invalid API key (401 Unauthorized)"
            case .httpError(let code): return "API error \(code)"
            case .other(let msg): return msg
            }
        }
    }

    // MARK: - Public Methods

    func testVision(apiKey: String, modelID: String) async -> TestResult {
        guard let screenshotData = await captureScreenshot() else {
            return TestResult(success: false, visionResult: nil, rawResponse: nil, error: "Screenshot failed — Screen Recording permission may be needed, or Find My is not open")
        }

        let apiResult = await callAPI(
            screenshotData: screenshotData,
            prompt: Self.visionPrompt,
            apiKey: apiKey,
            modelID: modelID
        )

        switch apiResult {
        case .failure(let error):
            return TestResult(success: false, visionResult: nil, rawResponse: nil, error: error.message)
        case .success(let text):
            let parsed = Self.parseResponse(text)
            return TestResult(success: true, visionResult: parsed, rawResponse: text, error: parsed == nil ? "AI could not determine location from screenshot" : nil)
        }
    }

    func enhanceLocation(originalAddress: String, apiKey: String, modelID: String) async -> VisionResult? {
        guard let screenshotData = await captureScreenshot() else {
            await logger.warn("AI Vision: Screenshot capture failed (Screen Recording permission may be needed)")
            return nil
        }

        await logger.info("AI Vision: Captured screenshot (\(screenshotData.count / 1024)KB), sending to Claude API...")

        let prompt = Self.visionPrompt + "\nThe general area is: \(originalAddress)"

        let apiResult = await callAPI(
            screenshotData: screenshotData,
            prompt: prompt,
            apiKey: apiKey,
            modelID: modelID
        )

        switch apiResult {
        case .failure(let error):
            await logger.warn("AI Vision: \(error.message)")
            return nil
        case .success(let text):
            guard let result = Self.parseResponse(text) else {
                await logger.info("AI Vision: Could not determine location (raw: \(text.prefix(100)))")
                return nil
            }

            switch result {
            case .coordinates(let lat, let lon):
                await logger.info("AI Vision: Got GPS coordinates: \(lat), \(lon)")
            case .address(let addr):
                await logger.info("AI Vision: Got address: \(addr)")
            }
            return result
        }
    }

    @MainActor
    private func captureScreenshot() -> Data? {
        // Find the Find My window
        // CGWindowListCopyWindowInfo/CGWindowListCreateImage are deprecated in macOS 15
        // but ScreenCaptureKit requires async setup; these still work fine.
        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        var findMyWindowID: CGWindowID?
        var findMyBounds: CGRect?

        for window in windowList {
            guard let ownerName = window[kCGWindowOwnerName as String] as? String,
                  ownerName == "FindMy" || ownerName == "Find My",
                  let windowID = window[kCGWindowNumber as String] as? Int,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let x = bounds["X"] as? CGFloat,
                  let y = bounds["Y"] as? CGFloat,
                  let width = bounds["Width"] as? CGFloat,
                  let height = bounds["Height"] as? CGFloat,
                  width > 100 && height > 100 else { // Skip tiny windows like menu extras
                continue
            }

            findMyWindowID = CGWindowID(windowID)
            findMyBounds = CGRect(x: x, y: y, width: width, height: height)
            break
        }

        guard let windowID = findMyWindowID, let bounds = findMyBounds else {
            return nil
        }

        // Capture the specific window area
        guard let cgImage = CGWindowListCreateImage(
            bounds,
            .optionIncludingWindow,
            windowID,
            [.boundsIgnoreFraming]
        ) else {
            return nil
        }

        // Convert to JPEG
        let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
        return bitmapRep.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
}
