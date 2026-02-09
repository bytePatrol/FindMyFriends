import AppKit
import Foundation

struct SidebarEntry {
    let name: String
    let description: String
}

struct FindMyExtractionResult {
    let primaryLabel: String?       // Person name (e.g. "John", "Jane")
    let secondaryLabel: String?     // Full street address (e.g. "1436 S Lombard Dr, Fullerton, CA 92832")
    let secondaryTitleLabel: String? // Custom location label (e.g. "Home", "Work") — NOT part of address
    let tertiaryLabel: String?      // Timestamp/status (e.g. "1 minute ago", "Live")

    /// Address suitable for geocoding — only the street address field
    var geocodableAddress: String {
        secondaryLabel ?? ""
    }

    /// Display address for the UI
    var displayAddress: String {
        [secondaryLabel, secondaryTitleLabel]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// Full string of all labels for logging
    var fullAddress: String {
        [primaryLabel, secondaryLabel, secondaryTitleLabel, tertiaryLabel]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

@MainActor
class FindMyService {
    private let logger: AppLogger
    private let scrollAreaPath = "scroll area 1 of group 2 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 2 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of window 1"

    init(logger: AppLogger) {
        self.logger = logger
    }

    func ensureFindMyRunning() {
        let script = """
            tell application id "com.apple.findmy"
                activate
            end tell
        """
        executeAppleScript(script)
    }

    func scanPeople() -> [SidebarEntry] {
        logger.info("Scanning Find My sidebar for people...")
        ensureFindMyRunning()

        let script = """
            delay 1
            tell application "System Events"
                tell process "FindMy"
                    set frontmost to true
                    delay 0.5

                    -- Click People tab
                    try
                        click radio button 1 of radio group 1 of group 2 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 2 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of window 1
                        delay 0.5
                    end try

                    set theScrollArea to \(scrollAreaPath)
                    set allRows to every group of theScrollArea
                    set resultText to ""

                    repeat with aRow in allRows
                        try
                            set personName to ""
                            set personDesc to ""
                            set rowTexts to every static text of aRow

                            -- Find name via AXIdentifier HomeCellTitleLabel, subtitle via HomeCellSubtitleLabel
                            repeat with t in rowTexts
                                try
                                    set axID to value of attribute "AXIdentifier" of t
                                    if axID is "HomeCellTitleLabel" then
                                        set personName to description of t
                                    else if axID is "HomeCellSubtitleLabel" then
                                        set personDesc to description of t
                                    end if
                                end try
                            end repeat

                            -- Fallback: use description of first two static texts
                            if personName is "" then
                                if (count of rowTexts) > 0 then
                                    repeat with t in rowTexts
                                        try
                                            set d to description of t
                                            if d is not "" and d is not "missing value" then
                                                if personName is "" then
                                                    set personName to d
                                                else if personDesc is "" then
                                                    set personDesc to d
                                                end if
                                            end if
                                        end try
                                    end repeat
                                end if
                            end if

                            if personName is not "" then
                                set resultText to resultText & personName & "|||" & personDesc & "\\n"
                            end if
                        end try
                    end repeat

                    return resultText
                end tell
            end tell
        """

        guard let result = executeAppleScript(script) else {
            logger.error("Failed to scan Find My sidebar")
            return []
        }

        let entries = result.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .compactMap { line -> SidebarEntry? in
                let parts = line.components(separatedBy: "|||")
                guard let name = parts.first, !name.isEmpty else { return nil }
                let desc = parts.count > 1 ? parts[1] : ""
                return SidebarEntry(name: name, description: desc)
            }
            .filter { $0.name != "Me" && !$0.name.isEmpty }

        logger.info("Found \(entries.count) people in Find My")
        return entries
    }

    func extractLocation(for personName: String) -> FindMyExtractionResult? {
        logger.info("Extracting location for \(personName)...")

        // Step 0: Reset to People list by clicking the People tab
        let resetScript = """
            tell application "System Events"
                tell process "FindMy"
                    set frontmost to true
                    delay 0.3
                    -- Click People tab to return to main sidebar
                    try
                        click radio button 1 of radio group 1 of group 2 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 2 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of group 1 of window 1
                    end try
                    -- Also press Escape to dismiss any detail view
                    key code 53
                    delay 0.5
                    return "ok"
                end tell
            end tell
        """
        executeAppleScript(resetScript)

        // Step 1: Click the person's name in the sidebar
        let clickScript = """
            tell application "System Events"
                tell process "FindMy"
                    set frontmost to true
                    delay 0.3

                    set theScrollArea to \(scrollAreaPath)
                    set allRows to every group of theScrollArea

                    repeat with aRow in allRows
                        try
                            set rowTexts to every static text of aRow
                            repeat with t in rowTexts
                                try
                                    if description of t is "\(personName)" then
                                        click t
                                        return "clicked"
                                    end if
                                end try
                            end repeat
                        end try
                    end repeat

                    return "not_found"
                end tell
            end tell
        """

        guard let clickResult = executeAppleScript(clickScript), clickResult == "clicked" else {
            logger.warn("Could not find \(personName) in sidebar")
            return nil
        }

        // Step 2: Click "More Info" button on the map callout
        let moreInfoScript = """
            delay 2
            tell application "System Events"
                tell process "FindMy"
                    -- Search entire window for "More Info" button
                    set allElements to entire contents of window 1
                    repeat with elem in allElements
                        try
                            if class of elem is button then
                                if description of elem is "More Info" then
                                    click elem
                                    return "clicked_info"
                                end if
                            end if
                        end try
                    end repeat
                    return "no_button"
                end tell
            end tell
        """

        var infoClicked = false
        if let infoResult = executeAppleScript(moreInfoScript), infoResult == "clicked_info" {
            infoClicked = true
        }

        if !infoClicked {
            logger.debug("Retrying More Info click with longer delay...")
            let retryScript = """
                delay 3
                tell application "System Events"
                    tell process "FindMy"
                        set allElements to entire contents of window 1
                        repeat with elem in allElements
                            try
                                if class of elem is button then
                                    if description of elem is "More Info" then
                                        click elem
                                        return "clicked_info"
                                    end if
                                end if
                            end try
                        end repeat
                        return "no_button"
                    end tell
                end tell
            """
            guard let retryResult = executeAppleScript(retryScript), retryResult == "clicked_info" else {
                logger.warn("Could not find More Info button for \(personName)")
                return nil
            }
            _ = retryResult
        }

        // Step 3: Read the location labels via AXIdentifier
        let readScript = """
            delay 2
            tell application "System Events"
                tell process "FindMy"
                    set primaryLabel to ""
                    set secondaryLabel to ""
                    set secondaryTitleLabel to ""
                    set tertiaryLabel to ""

                    -- Search entire window contents for labeled static texts
                    set allElements to entire contents of window 1
                    repeat with elem in allElements
                        try
                            if class of elem is static text then
                                set axID to value of attribute "AXIdentifier" of elem
                                set textVal to description of elem
                                if textVal is "missing value" or textVal is "" then
                                    set textVal to value of elem
                                end if
                                if textVal is "missing value" then set textVal to ""
                                if axID is "PrimaryLabel" then
                                    set primaryLabel to textVal
                                else if axID is "SecondaryLabel" then
                                    set secondaryLabel to textVal
                                else if axID is "SecondaryTitleLabel" then
                                    set secondaryTitleLabel to textVal
                                else if axID is "TertiaryLabel" then
                                    set tertiaryLabel to textVal
                                end if
                            end if
                        end try
                    end repeat

                    return primaryLabel & "|||" & secondaryLabel & "|||" & secondaryTitleLabel & "|||" & tertiaryLabel
                end tell
            end tell
        """

        guard let labels = executeAppleScript(readScript) else {
            logger.warn("Failed to read location labels for \(personName)")
            return nil
        }

        let parts = labels.components(separatedBy: "|||")
        let result = FindMyExtractionResult(
            primaryLabel: parts.count > 0 && !parts[0].isEmpty ? parts[0] : nil,
            secondaryLabel: parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil,
            secondaryTitleLabel: parts.count > 2 && !parts[2].isEmpty ? parts[2] : nil,
            tertiaryLabel: parts.count > 3 && !parts[3].isEmpty ? parts[3] : nil
        )

        if result.fullAddress.isEmpty {
            logger.warn("No location data found for \(personName)")
            return nil
        }

        logger.info("Got location for \(personName): \(result.fullAddress)")
        return result
    }

    @discardableResult
    private func executeAppleScript(_ source: String) -> String? {
        let script = NSAppleScript(source: source)
        var error: NSDictionary?
        let result = script?.executeAndReturnError(&error)

        if let error = error {
            let errorMsg = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
            logger.debug("AppleScript error: \(errorMsg)")
            return nil
        }

        return result?.stringValue
    }
}
