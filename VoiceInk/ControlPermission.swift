import AppKit
import ApplicationServices

/// Full cross-app control access used by global shortcuts, selected text, and text delivery.
enum ControlPermission {
    enum Status: Equatable, Sendable {
        case granted
        case chosenAppsOnly
        case notGranted
    }

    static var status: Status {
        evaluateStatus(
            isAccessibilityTrusted: AXIsProcessTrusted(),
            isTrustedForAllApplications: AXIsProcessTrustedWithOptions(
                ["AXTrustedCheckOptionTargetBundleIdentifier": "*"] as CFDictionary
            ),
            operatingSystemVersion: ProcessInfo.processInfo.operatingSystemVersion
        )
    }

    static var isGranted: Bool { status == .granted }

    static func evaluateStatus(
        isAccessibilityTrusted: Bool,
        isTrustedForAllApplications: Bool,
        operatingSystemVersion: OperatingSystemVersion
    ) -> Status {
        guard isAccessibilityTrusted else { return .notGranted }
        guard usesProtectionOverride(on: operatingSystemVersion) else { return .granted }
        return isTrustedForAllApplications ? .granted : .chosenAppsOnly
    }

    static func usesProtectionOverride(on version: OperatingSystemVersion) -> Bool {
        version.majorVersion > 27
            || (version.majorVersion == 27 && version.minorVersion >= 3)
    }

    static var usesProtectionOverride: Bool {
        usesProtectionOverride(on: ProcessInfo.processInfo.operatingSystemVersion)
    }

    static func settingsName(on version: OperatingSystemVersion) -> String {
        if usesProtectionOverride(on: version) {
            return String(localized: "System & App Protection Override")
        }
        if version.majorVersion >= 27 {
            return String(localized: "Device Control and Data Access")
        }
        return String(localized: "Accessibility")
    }

    static var settingsName: String {
        settingsName(on: ProcessInfo.processInfo.operatingSystemVersion)
    }

    static var statusNote: String? {
        status == .chosenAppsOnly
            ? String(localized: "VoiceInk CE needs full access to control every app.")
            : nil
    }

    static var diagnosticValue: String {
        switch status {
        case .granted: return "granted"
        case .chosenAppsOnly: return "chosen-apps-only"
        case .notGranted: return "not-granted"
        }
    }

    static func requestAccess() {
        let options: NSDictionary = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true,
        ]
        AXIsProcessTrustedWithOptions(options)
        openSettings()
    }

    static func openSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}
