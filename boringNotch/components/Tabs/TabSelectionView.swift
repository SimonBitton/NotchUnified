//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import SwiftUI
import Defaults

struct TabModel: Identifiable {
    let id = UUID()
    let label: String
    let icon: String
    let view: NotchViews
}

let tabs = [
    TabModel(label: "Accueil", icon: "house.fill", view: .home),
    TabModel(label: "Fichiers", icon: "tray.fill", view: .shelf),
    TabModel(label: "Téléprompteur", icon: "text.bubble", view: .teleprompter),
    TabModel(label: "Anti-veille", icon: "cup.and.saucer", view: .awake),
    TabModel(label: "Câbles", icon: "cable.connector", view: .cables),
    TabModel(label: "Rappels", icon: "checklist", view: .reminders),
    TabModel(label: "Système", icon: "gauge.with.dots.needle.50percent", view: .systemMetrics),
    TabModel(label: "IA", icon: "bubble.left.and.exclamationmark.bubble.right", view: .ai)
]

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var ai = AIActionMonitor.shared
    @Namespace var animation
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs.filter { $0.view != .shelf || Defaults[.boringShelf] }) { tab in
                    Button {
                        withAnimation(.smooth) {
                            coordinator.currentView = tab.view
                        }
                    }
                    label: { Image(systemName: tab.icon).font(.system(size: 14)).frame(width: 38) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.label)
                    .help(tab.label)
                    .accessibilityValue(tab.view == .ai ? "\(ai.pending.count) demande(s)" : "")
                    .overlay(alignment: .topTrailing) {
                        if tab.view == .ai && !ai.pending.isEmpty {
                            Text("\(min(ai.pending.count, 99))")
                                .font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                                .padding(.horizontal, 3).background(.orange, in: Capsule())
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(height: 26)
                    .foregroundStyle(tab.view == coordinator.currentView ? .white : .gray)
                    .background {
                        if tab.view == coordinator.currentView {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                    }
            }
        }
        .clipShape(Capsule())
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
