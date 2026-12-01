import Foundation
import IOKit.pwr_mgt
import os

@MainActor
final class ScreenSleepPreventer {
    static let shared = ScreenSleepPreventer()

    private let logger = Logger(subsystem: "com.metrovoc.voiceink", category: "ScreenSleepPreventer")
    private var assertionID: IOPMAssertionID = 0

    private init() {}

    func start() {
        guard assertionID == 0 else { return }

        var newAssertionID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "VoiceInk CE is recording" as CFString,
            &newAssertionID
        )
        guard result == kIOReturnSuccess else {
            logger.error("Could not prevent display sleep during recording status=\(result, privacy: .public)")
            return
        }
        assertionID = newAssertionID
    }

    func stop() {
        guard assertionID != 0 else { return }
        let releasingID = assertionID
        assertionID = 0
        let result = IOPMAssertionRelease(releasingID)
        if result != kIOReturnSuccess {
            logger.error("Could not release recording display-sleep assertion status=\(result, privacy: .public)")
        }
    }
}
