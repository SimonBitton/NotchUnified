import SwiftUI

/// Kept at the existing tab location; power assertions are owned directly by Notch.
struct InsomniaModuleView: View {
    var onConfirmationChanged: (Bool) -> Void = { _ in }
    var body: some View { AwakeModuleView() }
}

struct IntegrationPolling: ViewModifier {
    let scope: IntegrationScope
    let refreshID: UUID
    @ObservedObject private var settings = IntegrationSettings.shared
    func body(content: Content) -> some View {
        content.task(id: settings.refreshKey + scope.rawValue + refreshID.uuidString) {
            while !Task.isCancelled {
                await IntegrationManager.shared.refresh(settings: settings, scope: scope)
                do { try await Task.sleep(for: .seconds(settings.interval)) } catch { break }
            }
        }
    }
}
