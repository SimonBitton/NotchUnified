import SwiftUI

/// Shared content height lets modules use the extra room without changing their lifecycle.
private struct NotchModuleHeightKey: EnvironmentKey { static let defaultValue: CGFloat = 122 }
extension EnvironmentValues {
    var notchModuleHeight: CGFloat {
        get { self[NotchModuleHeightKey.self] }
        set { self[NotchModuleHeightKey.self] = newValue }
    }
}
enum NotchPresentationGeometry {
    static func size(screen: CGSize) -> CGSize {
        let target = CGSize(width: 640, height: 280)
        return CGSize(width: min(target.width, max(100, screen.width - 32)), height: min(target.height, max(120, screen.height - 60)))
    }
}
