//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import SwiftUI
import Defaults

struct TabModel: Identifiable {
    var id: NotchViews { view }
    let label: String
    let icon: String
    let view: NotchViews
}

let tabs = [
    TabModel(label: "Musique", icon: "music.note", view: .home),
    TabModel(label: "Calendrier", icon: "calendar", view: .calendar),
    TabModel(label: "AI Agents", icon: "sparkles", view: .agents),
    TabModel(label: "Minuteurs", icon: "timer", view: .timeTools),
    TabModel(label: "Gadgets", icon: "wand.and.stars", view: .gadgets),
    TabModel(label: "Fichiers", icon: "tray.fill", view: .shelf),
    TabModel(label: "Téléprompteur", icon: "text.bubble", view: .teleprompter),
    TabModel(label: "Anti-veille", icon: "eye", view: .awake),
    TabModel(label: "Périphériques", icon: "externaldrive.connected.to.line.below", view: .cables),
    TabModel(label: "Rappels", icon: "checklist", view: .reminders),
    TabModel(label: "Quotas IA", icon: "chart.bar.xaxis", view: .integrations),
    TabModel(label: "Système", icon: "gauge.with.dots.needle.50percent", view: .systemMetrics),
    TabModel(label: "Presse-papiers", icon: "doc.on.clipboard", view: .clipboardHistory)
]

private let cameraTab = TabModel(label: "Caméra", icon: "web.camera", view: .camera)

extension TabModel {
    static func forView(_ view: NotchViews) -> TabModel {
        tabs.first { $0.view == view } ?? cameraTab
    }
}

struct TabSelectionView: View {
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var style = NotchStyle.shared
    @Default(.boringShelf) private var shelfEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs.filter {
                style.isVisible($0.view) && ($0.view != .shelf || shelfEnabled)
            }) { tab in
                let selected = coordinator.currentView == tab.view
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                        coordinator.currentView = tab.view
                    }
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 14, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? style.tint(tab.view) : .white.opacity(0.65))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                        .background {
                            if selected {
                                Capsule().fill(style.tint(tab.view).opacity(0.14))
                                    .padding(.horizontal, 2)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help(tab.label)
                .accessibilityLabel(tab.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Onglets")
    }
}
