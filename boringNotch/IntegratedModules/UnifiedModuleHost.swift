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
    }
    func show(_ view: NotchViews) { showModule?(view) }
    func openLibrary() { TeleprompterModule.shared.openLibrary() }
    func shutdown() {
        TeleprompterModule.shared.shutdown()
        AgentSessionManager.shared.stop()
        AgentMonitor.shared.stop()
        FocusTimer.shared.cancel()
        TimeTools.shared.shutdown()
        AwakeSession.shared.stop()
        CableMonitor.shared.stop()
        MetricsMonitor.shared.stop()
        LocalSpeechSession.shared.stop()
        WebcamManager.shared.stopSession()
    }
}

struct UnifiedTeleprompterView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    var body: some View {
        NotchTeleprompterView(viewportHeight: max(80, moduleHeight - 68))
    }
}
