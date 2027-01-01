import SwiftUI
import AppKit

@MainActor
class NotchWindowManager {
    private var windowController: NSWindowController?
    private var panel: NotchRecorderPanel?
    private var metricsModel: NotchRecorderMetricsModel?

    private let makeView: (NotchRecorderMetricsModel) -> AnyView

    init(
        presentation: RecorderPresentationModel,
        recorder: Recorder,
        assistantSession: AssistantSession,
        onRecordButtonTapped: @escaping () -> Void,
        onCloseTapped: @escaping () -> Void,
        onAssistantFollowUp: @escaping (String) -> Void
    ) {
        self.makeView = { metricsModel in
            AnyView(
                NotchRecorderView(
                    presentation: presentation,
                    audioMeterSource: recorder.audioMeterSource,
                    assistantSession: assistantSession,
                    metrics: metricsModel,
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
        let metrics = NotchRecorderPanel.calculateWindowMetrics(screen: screen)
        let newMetricsModel = NotchRecorderMetricsModel(metrics: metrics)
        let newPanel = NotchRecorderPanel(contentRect: metrics.frame)
        newPanel.onMetricsChanged = { [weak newMetricsModel] metrics in
            newMetricsModel?.update(metrics)
        }
        let view = makeView(newMetricsModel)
        let hostingController = NotchRecorderHostingController(rootView: view)
        hostingController.sizingOptions = []
        newPanel.contentView = hostingController.view
        metricsModel = newMetricsModel
        panel = newPanel
        windowController = NSWindowController(window: newPanel)
    }

    private func deinitializeWindow() {
        panel?.orderOut(nil)
        windowController?.close()
        windowController = nil
        panel = nil
        metricsModel = nil
    }

}
