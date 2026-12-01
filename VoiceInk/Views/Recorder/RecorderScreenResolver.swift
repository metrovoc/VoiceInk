import AppKit

@MainActor
enum RecorderScreenResolver {
    static func resolve(preferredDisplayID: CGDirectDisplayID? = nil) -> NSScreen? {
        let screens = NSScreen.screens
        if let preferredDisplayID,
           let retained = screens.first(where: { displayID(for: $0) == preferredDisplayID }) {
            return retained
        }

        let cursor = NSEvent.mouseLocation
        return screens.first(where: { $0.frame.contains(cursor) })
            ?? NSScreen.main
            ?? screens.first
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

@MainActor
struct RecorderScreenSelection {
    private var displayID: CGDirectDisplayID?

    mutating func resolve() -> NSScreen? {
        guard let screen = RecorderScreenResolver.resolve(preferredDisplayID: displayID) else {
            return nil
        }
        displayID = RecorderScreenResolver.displayID(for: screen)
        return screen
    }

    mutating func reset() {
        displayID = nil
    }
}
