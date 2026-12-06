import SwiftUI

struct NotchActionStyle: ButtonStyle {
    var accent: Color = .cyan
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let color = configuration.role == .destructive ? Color.red : accent
        let shape = Capsule()
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(prominent ? Color.black : scheme == .dark ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                shape.fill(
                    LinearGradient(
                        colors: prominent
                            ? [color.opacity(0.95), color.opacity(0.72)]
                            : [color.opacity(scheme == .dark ? 0.22 : 0.14), color.opacity(0.07)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
            }
            .overlay {
                shape.strokeBorder(color.opacity(prominent ? 0.80 : 0.38))
                    .allowsHitTesting(false)
            }
            .shadow(color: prominent ? color.opacity(0.15) : .clear, radius: 5, y: 2)
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.38)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct NotchModeButton: View {
    let title: String
    let selected: Bool
    var accent: Color = .cyan
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(NotchActionStyle(accent: accent, prominent: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
