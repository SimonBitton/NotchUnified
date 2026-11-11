import SwiftUI
import notchTelePrompt

@MainActor
final class UnifiedModuleHost {
    static let shared = UnifiedModuleHost()
    private var showModule: ((NotchViews) -> Void)?
    func configure(showModule: @escaping (NotchViews) -> Void) {
        self.showModule = showModule
        TeleprompterModule.shared.onShowInNotch = { showModule(.teleprompter) }
        TeleprompterModule.shared.onHideInNotch = { showModule(.home) }
        AIActionMonitor.shared.start()
        _ = AwakeSession.shared
    }
    func show(_ view: NotchViews) { showModule?(view) }
    func openLibrary() { TeleprompterModule.shared.openLibrary() }
    func shutdown() {
        AIActionMonitor.shared.stop()
        TeleprompterModule.shared.shutdown()
        AwakeSession.shared.stop()
        CableMonitor.shared.stop()
        MetricsMonitor.shared.stop()
        LocalSpeechSession.shared.stop()
        WebcamManager.shared.stopSession()
    }
}

struct UnifiedTeleprompterView: View {
    var body: some View {
        NotchTeleprompterView()
    }
}
