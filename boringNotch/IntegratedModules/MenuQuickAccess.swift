import AppKit
import SwiftUI
import Combine

@MainActor final class MenuQuickAccess: NSObject, ObservableObject {
    static let shared = MenuQuickAccess()
    struct Shortcut: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let view: NotchViews
    }
    static let shortcuts: [Shortcut] = [
        .init(id: "music", title: "Musique", symbol: "music.note", view: .home),
        .init(id: "calendar", title: "Calendrier", symbol: "calendar", view: .calendar),
        .init(id: "agents", title: "Salle IA", symbol: "sparkles", view: .agents),
        .init(id: "time", title: "Minuterie, chronomètre et réveil", symbol: "timer", view: .timeTools),
        .init(id: "awake", title: "Anti-veille", symbol: "eye", view: .awake),
        .init(id: "quotas", title: "Quotas IA", symbol: "chart.bar.xaxis", view: .integrations),
        .init(id: "camera", title: "Caméra", symbol: "web.camera", view: .camera)
    ]
    @Published var enabled: [String] = UserDefaults.standard.stringArray(forKey: "notch.menu.shortcuts") ?? ["agents", "time"] {
        didSet { UserDefaults.standard.set(enabled, forKey: "notch.menu.shortcuts"); rebuild() }
    }
    private var items: [String: NSStatusItem] = [:]
    func start() { rebuild() }
    private func rebuild() {
        let wanted = Set(enabled)
        for id in Array(items.keys) where !wanted.contains(id) {
            if let item = items.removeValue(forKey: id) { NSStatusBar.system.removeStatusItem(item) }
        }
        for shortcut in Self.shortcuts where wanted.contains(shortcut.id) && items[shortcut.id] == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: shortcut.symbol, accessibilityDescription: shortcut.title)
            item.button?.toolTip = "Notch · " + shortcut.title
            item.button?.target = self; item.button?.action = #selector(openShortcut(_:))
            items[shortcut.id] = item
        }
    }
    @objc private func openShortcut(_ sender: NSStatusBarButton) {
        guard let id = items.first(where: { $0.value.button === sender })?.key,
              let shortcut = Self.shortcuts.first(where: { $0.id == id }) else { return }
        UnifiedModuleHost.shared.show(shortcut.view)
    }
}

struct MenuQuickAccessSettings: View {
    @ObservedObject private var shortcuts = MenuQuickAccess.shared
    var body: some View {
        Section("Accès rapides dans la barre des menus") {
            Text("Chaque icône ouvre son panneau dans votre Notch. Activez uniquement celles dont vous avez besoin ; aucun relevé supplémentaire n’est lancé.").font(.caption).foregroundStyle(.secondary)
            ForEach(MenuQuickAccess.shortcuts) { shortcut in
                Toggle(isOn: Binding(get: { shortcuts.enabled.contains(shortcut.id) }, set: { enabled in
                    shortcuts.enabled.removeAll { $0 == shortcut.id }
                    if enabled { shortcuts.enabled.append(shortcut.id) }
                })) { Label(shortcut.title, systemImage: shortcut.symbol) }
            }
        }
    }
}
