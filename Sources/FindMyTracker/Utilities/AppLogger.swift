import Foundation

@MainActor
class AppLogger {
    static let shared = AppLogger()

    weak var appState: AppState?

    private let logQueue = DispatchQueue(label: "com.findmy.tracker.logger", qos: .utility)
    private let logFileURL: URL
    private let maxLogEntries = 1000

    private init() {
        let configDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/findmy-tracker")
        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
        logFileURL = configDir.appendingPathComponent("tracker.log")
    }

    func info(_ message: String) {
        log(level: .info, message: message)
    }

    func warn(_ message: String) {
        log(level: .warning, message: message)
    }

    func error(_ message: String) {
        log(level: .error, message: message)
    }

    func debug(_ message: String) {
        log(level: .debug, message: message)
    }

    private func log(level: LogLevel, message: String) {
        let entry = LogEntry(timestamp: Date(), level: level, message: message)

        appState?.logEntries.append(entry)
        if let count = appState?.logEntries.count, count > maxLogEntries {
            appState?.logEntries.removeFirst(count - maxLogEntries)
        }

        let line = entry.displayText
        logQueue.async { [logFileURL] in
            let data = (line + "\n").data(using: .utf8) ?? Data()
            if FileManager.default.fileExists(atPath: logFileURL.path) {
                if let handle = try? FileHandle(forWritingTo: logFileURL) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                try? data.write(to: logFileURL)
            }
        }
    }
}
