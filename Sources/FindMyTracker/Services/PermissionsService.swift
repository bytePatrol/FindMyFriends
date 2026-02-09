import AppKit
import Foundation

class PermissionsService {
    func checkAccessibility() -> Bool {
        AXIsProcessTrusted()
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    func checkAutomation() async -> Bool {
        await MainActor.run {
            let script = NSAppleScript(source: """
                tell application id "com.apple.findmy"
                    return "ok"
                end tell
            """)
            var error: NSDictionary?
            let result = script?.executeAndReturnError(&error)
            return result != nil && error == nil
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    func checkScreenRecording() -> Bool {
        if #available(macOS 15.0, *) {
            return CGPreflightScreenCaptureAccess()
        } else {
            // On older macOS, attempt a 1x1 capture to test permission
            let testImage = CGWindowListCreateImage(
                CGRect(x: 0, y: 0, width: 1, height: 1),
                .optionOnScreenOnly,
                kCGNullWindowID,
                []
            )
            return testImage != nil
        }
    }

    func requestScreenRecording() {
        if #available(macOS 15.0, *) {
            CGRequestScreenCaptureAccess()
        } else {
            // On older macOS, opening Privacy settings is the best we can do
            openScreenRecordingSettings()
        }
    }

    func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
