import Foundation
import CoreGraphics

@main struct MenuBarOrganizerChecks {
    static func main() {
        precondition(!NUMenuLayout.canManageBundle("notch.test", ownBundle: "notch.test"))
        precondition(!NUMenuLayout.canManageBundle("com.apple.MenuBarAgent", ownBundle: "notch.test"))
        precondition(!NUMenuLayout.canManageBundle("", ownBundle: "notch.test"))
        precondition(NUMenuLayout.canManageBundle("com.apple.Passwords.MenuBarExtra", ownBundle: "notch.test"))
        precondition(NUMenuLayout.canManageBundle("example.TrayApp", ownBundle: "notch.test"))
        let screens = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: -1920, y: 100, width: 1920, height: 1080), CGRect(x: 0, y: -1080, width: 1920, height: 1080)]
        for screen in screens {
            let visible = screen.insetBy(dx: 0, dy: 40)
            for x in [screen.minX, screen.midX, screen.maxX] {
                let anchor = CGRect(x: x, y: screen.maxY - 33, width: 24, height: 24)
                for size in [CGSize(width: 100, height: 48), CGSize(width: 5000, height: 5000)] {
                    let frame = NUMenuLayout.panelFrame(anchor: anchor, screen: screen, visible: visible, size: size)
                    precondition(screen.contains(frame), "Panel must stay on the selected screen")
                    precondition(frame.maxY < anchor.minY, "Row must be below the menu bar")
                }
            }
        }
        print("PASS: second row fits normal, left-hand and vertically stacked screens; oversized rows stay below the menu bar")
    }
}
