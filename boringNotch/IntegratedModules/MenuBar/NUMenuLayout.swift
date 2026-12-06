import Foundation
import CoreGraphics

enum NUMenuLayout {
    static func canManageBundle(_ bundle: String, ownBundle: String?) -> Bool {
        !bundle.isEmpty && bundle != ownBundle && !["com.apple.MenuBarAgent", "com.apple.controlcenter", "com.apple.systemuiserver"].contains(bundle)
    }

    static func panelFrame(anchor: CGRect, screen: CGRect, visible: CGRect, size: CGSize) -> CGRect {
        let width = min(max(44, size.width), max(44, screen.width - 16))
        let height = min(max(32, size.height), max(32, visible.height - 16))
        let x = min(max(anchor.midX - width / 2, screen.minX + 8), screen.maxX - width - 8)
        let top = min(anchor.minY, visible.maxY) - 6
        return CGRect(x: x, y: max(visible.minY + 8, top - height), width: width, height: height)
    }
}
