import SwiftUI
import AppKit

@MainActor
class MiniWindowManager {
    private var windowController: NSWindowController?
    private var panel: MiniRecorderPanel?

    private let makeView: () -> AnyView

    init(
        presentation: RecorderPresentationModel,
        recorder: Recorder,
        assistantSession: AssistantSession,
        onRecordButtonTapped: @escaping () -> Void,
        onCloseTapped: @escaping () -> Void,
        onAssistantFollowUp: @escaping (String) -> Void
    ) {
        self.makeView = {
            AnyView(
                MiniRecorderView(
                    presentation: presentation,
                    audioMeterSource: recorder.audioMeterSource,
                    assistantSession: assistantSession,
                    onRecordButtonTapped: onRecordButtonTapped,
                    onCloseTapped: onCloseTapped,
                    onAssistantFollowUp: onAssistantFollowUp
                )
            )
        }
    }

    func prepare(on screen: NSScreen? = nil) {
        if panel == nil { initializeWindow(on: screen) }
    }

    func show(on screen: NSScreen? = nil) {
        prepare(on: screen)
        panel?.show(on: screen)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func destroyWindow() {
        deinitializeWindow()
    }

    private func initializeWindow(on screen: NSScreen?) {
        deinitializeWindow()
        let metrics = MiniRecorderPanel.calculateWindowMetrics(screen: screen)
        let newPanel = MiniRecorderPanel(contentRect: metrics)
        let view = makeView()
        let hostingController = NSHostingController(rootView: view)
        hostingController.sizingOptions = []
        newPanel.contentView = hostingController.view
        panel = newPanel
        windowController = NSWindowController(window: newPanel)
    }

    private func deinitializeWindow() {
        panel?.orderOut(nil)
        windowController?.close()
        windowController = nil
        panel = nil
    }
}
