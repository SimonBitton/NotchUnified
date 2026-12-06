import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class MenuBarOrganizer: NSObject, ObservableObject {
    static let shared = MenuBarOrganizer()
    @Published var isEnabled = UserDefaults.standard.bool(forKey: "notch.menu.organizer.enabled") {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "notch.menu.organizer.enabled")
            if isEnabled { start() } else { stop() }
        }
    }
    static let iconChoices = ["circle.fill", "ellipsis", "chevron.down", "square.grid.2x2.fill", "tray.fill", "sparkles", "star.fill"]
    static func iconName(_ symbol: String) -> String {
        switch symbol {
        case "circle.fill": "Point"
        case "ellipsis": "Trois points"
        case "chevron.down": "Chevron"
        case "square.grid.2x2.fill": "Grille"
        case "tray.fill": "Corbeille de rangement"
        case "sparkles": "Étincelles"
        default: "Étoile"
        }
    }
    @Published var iconSymbol = UserDefaults.standard.string(forKey: "notch.menu.organizer.icon") ?? "circle.fill" {
        didSet { UserDefaults.standard.set(iconSymbol, forKey: "notch.menu.organizer.icon"); updateControlIcon() }
    }
    @Published private(set) var iconError: String?
    private var customIconURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/MenuBarIcon.png")
    }
    private func updateControlIcon() {
        let custom = iconSymbol == "custom" ? NSImage(contentsOf: customIconURL) : nil
        let image = custom ?? NSImage(systemSymbolName: iconSymbol == "custom" ? "circle.fill" : iconSymbol, accessibilityDescription: "Icônes rangées")
        image?.size = NSSize(width: iconSymbol == "circle.fill" ? 7 : 16, height: iconSymbol == "circle.fill" ? 7 : 16)
        image?.isTemplate = custom == nil
        control?.button?.image = image
    }
    func chooseControlIcon() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.message = "Choisir une image pour le gestionnaire de barre des menus"
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do {
            let info = try url.resourceValues(forKeys: [.fileSizeKey])
            guard (info.fileSize ?? Int.max) <= 10_000_000, let source = NSImage(contentsOf: url), source.isValid else { throw CocoaError(.fileReadCorruptFile) }
            let image = NSImage(size: NSSize(width: 32, height: 32))
            image.lockFocus()
            let ratio = min(32 / max(1, source.size.width), 32 / max(1, source.size.height))
            let size = NSSize(width: source.size.width * ratio, height: source.size.height * ratio)
            source.draw(in: NSRect(x: (32-size.width)/2, y: (32-size.height)/2, width: size.width, height: size.height))
            image.unlockFocus()
            guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileReadCorruptFile) }
            try FileManager.default.createDirectory(at: customIconURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: customIconURL, options: .atomic)
            iconError = nil
            iconSymbol = "custom"
        } catch { iconError = "Cette image ne peut pas être utilisée. Choisissez une image de moins de 10 Mo." }
    }
    @Published private(set) var isExpanded = false
    @Published private(set) var isArranging = false
    @Published private(set) var items: [NUMenuMenuBarItem] = []
    @Published private(set) var message: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var hiddenBundles = Set(UserDefaults.standard.stringArray(forKey: "notch.menu.organizer.hiddenBundles") ?? [])
    let images = NUMenuItemImageCache()
    private var divider: NSStatusItem?
    private var control: NSStatusItem?
    private var restriction: NUMenuVisibilityRestriction?
    private var panel: NSPanel?
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var task: Task<Void, Never>?
    private var generation = 0
    private var recentlyClosed = Date.distantPast
    private var temporarilyAllowed: Set<String> = []
    private var temporarilyConcealed: Set<String> = []

    var usesNativeHiding: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 }
    var hiddenItems: [NUMenuMenuBarItem] {
        if usesNativeHiding { return items.filter { hiddenBundles.contains($0.bundleIdentifier ?? "") } }
        guard let marker = divider?.button?.window else { return [] }
        return items.filter { ($0.frame?.maxX ?? .greatestFiniteMagnitude) <= marker.frame.minX + 2 }
    }
    var configurableItems: [NUMenuMenuBarItem] {
        var seen = Set<String>()
        return items.filter { item in
            guard let bundle = item.bundleIdentifier, item.isManageable, NUMenuLayout.canManageBundle(bundle, ownBundle: Bundle.main.bundleIdentifier), !item.isOwn else { return false }
            return seen.insert(bundle).inserted
        }
    }

    func start() {
        guard isEnabled, control == nil else { return }
        let control = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        control.autosaveName = "NotchMenuOrganizerControl"
        control.button?.toolTip = "Afficher les icônes rangées sous la barre des menus"
        control.button?.setAccessibilityLabel("Afficher les icônes rangées")
        if #available(macOS 27, *) { control.expandedInterfaceDelegate = self }
        else { control.button?.target = self; control.button?.action = #selector(togglePanel) }
        self.control = control
        updateControlIcon()
        if usesNativeHiding {
            let backend = NUMenuVisibilityRestriction()
            backend.onFailure = { [weak self] _ in
                self?.message = "Le masquage n’a pas été confirmé par macOS. Les icônes ont été réaffichées."
            }
            restriction = backend
        } else {
            let divider = NSStatusBar.system.statusItem(withLength: 18)
            divider.autosaveName = "NotchMenuOrganizerDivider"
            divider.button?.title = "│"
            divider.button?.toolTip = "⌘ + glisser : icônes à ranger à gauche ; icône du gestionnaire à droite."
            self.divider = divider
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.closePanel() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.closePanel() }
        })
        refresh()
    }

    func stop() {
        cancelWork()
        closePanel()
        restriction?.stop()
        restriction = nil
        divider?.length = 18
        for item in [divider, control].compactMap({ $0 }) { NSStatusBar.system.removeStatusItem(item) }
        divider = nil; control = nil
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observers = []
        items = []; isArranging = false
        images.clear()
    }

    private func cancelWork() {
        generation += 1
        task?.cancel(); task = nil
        isRefreshing = false
        temporarilyAllowed = []; temporarilyConcealed = []
    }

    private func applyHiding() {
        guard isEnabled, control != nil else { return }
        if usesNativeHiding {
            restriction?.conceal(isArranging ? [] : hiddenBundles.union(temporarilyConcealed).subtracting(temporarilyAllowed))
            if !NUMenuVisibilityRestriction.isAvailable {
                message = "Le masquage est indisponible sur cette version de macOS. Aucune icône n’a été masquée."
            }
        } else { divider?.length = isArranging ? 18 : 10_000 }
    }

    func setArranging(_ arranging: Bool) {
        cancelWork(); closePanel()
        isArranging = arranging
        applyHiding()
        if !arranging { refresh() }
    }

    func setHidden(_ hidden: Bool, bundle: String) {
        guard NUMenuLayout.canManageBundle(bundle, ownBundle: Bundle.main.bundleIdentifier) else { return }
        cancelWork()
        if hidden { hiddenBundles.insert(bundle) } else { hiddenBundles.remove(bundle) }
        UserDefaults.standard.set(Array(hiddenBundles).sorted(), forKey: "notch.menu.organizer.hiddenBundles")
        refresh()
    }

    func refresh() {
        guard isEnabled, control != nil else { return }
        cancelWork()
        let token = generation
        isRefreshing = true
        task = Task { [weak self] in
            guard let self else { return }
            guard NUMenuPermissions.hasAccessibility else {
                self.message = "Autorisez l’accessibilité pour lire et ouvrir les icônes de vos applications."
                self.isRefreshing = false
                return
            }
            let fresh = await NUMenuItemScanner.scan()
            guard self.isCurrent(token) else { return }
            self.merge(fresh)
            self.message = nil
            // Capture only known drawn items, before a new hidden selection takes effect.
            if NUMenuPermissions.hasScreenRecording {
                let visible = fresh.items.filter { fresh.isOnScreen($0, concealed: self.restriction?.concealedKeys ?? []) }
                _ = await self.images.capture(visible)
                guard self.isCurrent(token) else { return }
            }
            self.applyHiding()
            if self.isExpanded && self.usesNativeHiding && NUMenuPermissions.hasScreenRecording {
                await self.captureMissingIcons(token: token)
                guard self.isCurrent(token) else { return }
            }
            self.isRefreshing = false
            if self.isExpanded { self.updatePanel() }
        }
    }

    private func captureMissingIcons(token: Int) async {
        guard hiddenItems.contains(where: { images.image(for: $0) == nil || images.isStale(for: $0) }) else { return }
        // macOS can redact the hosting-window capture while an assessment assertion
        // is live. Release it briefly rather than recording blank or neighbouring icons.
        restriction?.conceal([])
        for _ in 0..<4 {
            try? await Task.sleep(for: .milliseconds(150))
            guard isCurrent(token) else { return }
        }
        let snapshot = await NUMenuItemScanner.scan()
        guard isCurrent(token) else { return }
        let drawn = snapshot.items.filter { snapshot.isOnScreen($0, concealed: []) }
        _ = await images.capture(drawn)
        guard isCurrent(token) else { return }
        applyHiding()
    }

    private func isCurrent(_ token: Int) -> Bool { token == generation && !Task.isCancelled && isEnabled && control != nil }

    private func merge(_ snapshot: NUMenuMenuBarSnapshot) {
        let fresh = snapshot.items.filter { !$0.isOwn && $0.isPressable }
        let ids = Set(fresh.map(\.id))
        let retained = items.filter { !ids.contains($0.id) && NSRunningApplication(processIdentifier: $0.pid) != nil && hiddenBundles.contains($0.bundleIdentifier ?? "") }
        items = (fresh + retained).sorted { ($0.frame?.minX ?? 0, $0.id) < ($1.frame?.minX ?? 0, $1.id) }
    }

    @objc private func togglePanel() {
        if isExpanded { closePanel() } else if Date().timeIntervalSince(recentlyClosed) > 0.2 { showPanel() }
    }

    func setExpanded(_ expanded: Bool) { if expanded { showPanel() } else { closePanel() } }

    private func showPanel() {
        guard isEnabled, control != nil else { return }
        if isArranging { setArranging(false) }
        isExpanded = true
        updatePanel()
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            Task { @MainActor in self?.closePanel() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] event in
            let escape = event.type == .keyDown && event.keyCode == 53
            MainActor.assumeIsolated {
                guard let self else { return }
                if escape || (event.type != .keyDown && event.window !== self.panel) { self.closePanel() }
            }
            return escape ? nil : event
        }) { monitors.append(m) }
        refresh()
    }

    private func updatePanel() {
        guard let button = control?.button, let window = button.window, let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let width = min(max(CGFloat(hiddenItems.count) * 38 + 62, hiddenItems.isEmpty ? 320 : 100), screen.visibleFrame.width - 16)
        let height: CGFloat = message == nil && !hiddenItems.isEmpty ? 48 : 76
        let frame = NUMenuLayout.panelFrame(anchor: anchor, screen: screen.frame, visible: screen.visibleFrame, size: CGSize(width: width, height: height))
        let panel = self.panel ?? NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.title = "Notch · Icônes rangées"
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.contentView = NSHostingView(rootView: MenuBarOrganizerRow(organizer: self).frame(width: width, height: height))
        panel.setFrame(frame, display: true)
        self.panel = panel
        panel.orderFrontRegardless()
    }

    func closePanel() {
        let shouldCancelSession = isExpanded
        if isExpanded { recentlyClosed = Date() }
        isExpanded = false
        panel?.orderOut(nil); panel?.contentView = nil; panel = nil
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors = []
        if #available(macOS 27, *), shouldCancelSession { control?.expandedInterfaceSession?.cancel() }
        // Refresh/capture belongs to the panel, and is cancelled when it closes.
        cancelWork()
        applyHiding()
    }

    func openSettings() {
        closePanel()
        UserDefaults.standard.set("MenuIcons", forKey: "notch.settings.selectedTab")
        SettingsWindowController.shared.showWindow()
    }

    func activate(_ item: NUMenuMenuBarItem) {
        closePanel()
        guard NUMenuPermissions.hasAccessibility else { return }
        let token = generation
        task = Task { [weak self] in
            guard let self else { return }
            if self.usesNativeHiding, let bundle = item.bundleIdentifier {
                self.temporarilyAllowed = [bundle]
                self.applyHiding()
            } else { self.divider?.length = 18 }
            var target = item
            var drawn = false
            var previous: CGRect?
            for _ in 0..<12 {
                try? await Task.sleep(for: .milliseconds(150))
                guard self.isCurrent(token) else { return }
                let snap = await NUMenuItemScanner.scan()
                if let fresh = snap.item(id: item.id), snap.isOnScreen(fresh, concealed: self.restriction?.concealedKeys ?? []) {
                    target = fresh
                    if previous == fresh.frame { drawn = true; break }
                    previous = fresh.frame
                }
            }
            guard self.isCurrent(token) else { return }
            guard drawn else {
                // Leave everything accessible for a direct click if macOS cannot draw the target.
                self.isArranging = true
                self.message = "L’icône ne peut pas être ouverte ici. Les icônes sont réaffichées dans la barre principale."
                self.temporarilyAllowed = []; self.applyHiding()
                return
            }
            let baseline = NUMenuWindowWatch.ids()
            let state = NUMenuPressState()
            Task.detached { await NUMenuAX.press(target.element, id: target.id); await state.finish() }
            var sawPopup = false
            var quiet = 0
            for tick in 0..<600 {
                try? await Task.sleep(for: .milliseconds(200))
                guard self.isCurrent(token) else { return }
                if !NUMenuWindowWatch.newPopups(of: nil, since: baseline, screenTop: target.frame?.minY ?? 0).isEmpty {
                    sawPopup = true; quiet = 0
                } else if await state.isFinished {
                    quiet += 1
                    if (sawPopup && quiet >= 2) || (!sawPopup && tick >= 7) { break }
                }
            }
            guard self.isCurrent(token) else { return }
            self.temporarilyAllowed = []; self.applyHiding()
        }
    }
}

private actor NUMenuPressState {
    private(set) var isFinished = false
    func finish() { isFinished = true }
}

@available(macOS 27, *)
extension MenuBarOrganizer: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin expandedInterfaceSession: NSStatusItemExpandedInterfaceSession) { showPanel() }
    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) { closePanel() }
}

private struct MenuBarOrganizerRow: View {
    @ObservedObject var organizer: MenuBarOrganizer
    var body: some View {
        HStack(spacing: 4) {
            if let message = organizer.message {
                Text(message).font(.caption).lineLimit(3)
            } else if organizer.hiddenItems.isEmpty {
                Text("Choisissez les applications à ranger dans les réglages.").font(.caption)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 2) {
                        ForEach(organizer.hiddenItems) { item in
                            Button { organizer.activate(item) } label: {
                                if let icon = organizer.images.image(for: item) {
                                    Image(nsImage: icon).resizable().scaledToFit().frame(width: min(max(icon.size.width, 16), 32), height: 22).frame(minWidth: 32, minHeight: 34)
                                } else if let icon = item.appIcon {
                                    Image(nsImage: icon).resizable().scaledToFit().frame(width: 22, height: 22).frame(width: 34, height: 34)
                                } else {
                                    Image(systemName: item.systemItem?.symbolName ?? "menubar.rectangle").frame(width: 34, height: 34)
                                }
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(item.displayName)
                            .help(item.displayName + (organizer.images.image(for: item) == nil ? " · icône de remplacement" : ""))
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            Divider().frame(height: 22)
            Button { organizer.openSettings() } label: { Image(systemName: "gearshape").frame(width: 28, height: 32) }
                .buttonStyle(.borderless).help("Configurer les icônes rangées").accessibilityLabel("Configurer les icônes rangées")
        }
        .padding(.horizontal, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.12)))
        .padding(2)
    }
}

struct MenuBarOrganizerSettings: View {
    @ObservedObject private var organizer = MenuBarOrganizer.shared
    @State private var hasAccessibility = NUMenuPermissions.hasAccessibility
    @State private var hasImages = NUMenuPermissions.hasScreenRecording
    @State private var search = ""

    private var applications: [NUMenuMenuBarItem] {
        organizer.configurableItems
            .filter { search.isEmpty || $0.displayName.localizedCaseInsensitiveContains(search) }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        Group {
            Section("Gestionnaire d’icônes") {
                Toggle("Afficher le gestionnaire dans la barre des menus", isOn: $organizer.isEnabled)
                Text("Un clic sur l’icône ouvre vos icônes rangées sur une seconde ligne. Cliquez sur une icône pour ouvrir son menu ; cliquez ailleurs pour refermer la ligne.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Icône du gestionnaire") {
                    HStack(spacing: 5) {
                        ForEach(MenuBarOrganizer.iconChoices, id: \.self) { symbol in
                            Button { organizer.iconSymbol = symbol } label: {
                                Image(systemName: symbol).frame(width: 26, height: 26)
                                    .background(organizer.iconSymbol == symbol ? Color.accentColor.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .help(MenuBarOrganizer.iconName(symbol))
                            .accessibilityLabel(MenuBarOrganizer.iconName(symbol))
                            .accessibilityAddTraits(organizer.iconSymbol == symbol ? .isSelected : [])
                        }
                    }
                }
                Button("Choisir une image…") { organizer.chooseControlIcon() }
                if organizer.iconSymbol == "custom" { Text("Image personnelle sélectionnée").font(.caption).foregroundStyle(.secondary) }
                if let error = organizer.iconError { Text(error).font(.caption).foregroundStyle(.orange) }
                if organizer.isEnabled {
                    LabeledContent("Mode", value: organizer.isArranging ? "Barre principale" : "Seconde ligne")
                    if let message = organizer.message {
                        Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.orange)
                    }
                }
            }

            if organizer.isEnabled {
                Section("Autorisations macOS") {
                    permissionRow(title: "Accessibilité", detail: "Nécessaire pour lire les icônes et ouvrir leurs menus.", granted: hasAccessibility) {
                        if !hasAccessibility { NUMenuPermissions.requestAccessibility() }
                        NUMenuPermissions.openAccessibilitySettings()
                    }
                    permissionRow(title: "Images des icônes", detail: "Facultatif : reproduit les vraies icônes. Sinon, l’icône de l’application est utilisée.", granted: hasImages) {
                        if !hasImages { NUMenuPermissions.requestScreenRecording() }
                        NUMenuPermissions.openScreenRecordingSettings()
                    }
                    Text("Après avoir autorisé Notch dans macOS, revenez ici. Si macOS le demande, quittez et relancez Notch.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Toutes les autorisations…") { SettingsWindowController.shared.showPermissions() }
                }

                Section(organizer.usesNativeHiding ? "Applications à ranger" : "Choisir les icônes") {
                    if !hasAccessibility {
                        Label("Autorisez l’accessibilité pour afficher les applications disponibles.", systemImage: "lock")
                            .font(.callout).foregroundStyle(.secondary)
                    } else if organizer.usesNativeHiding {
                        Text("Activez une application pour placer ses icônes dans la seconde ligne. Les icônes d’une même application sont rangées ensemble.")
                            .font(.caption).foregroundStyle(.secondary)
                        if organizer.configurableItems.count > 6 {
                            TextField("Rechercher une application", text: $search)
                                .textFieldStyle(.roundedBorder)
                        }
                        ForEach(applications) { item in
                            if let bundle = item.bundleIdentifier {
                                Toggle(isOn: Binding(get: { organizer.hiddenBundles.contains(bundle) }, set: { organizer.setHidden($0, bundle: bundle) })) {
                                    HStack(spacing: 10) {
                                        if let icon = item.appIcon {
                                            Image(nsImage: icon).resizable().scaledToFit().frame(width: 24, height: 24).accessibilityHidden(true)
                                        }
                                        Text(item.displayName)
                                    }
                                }
                                .help(organizer.hiddenBundles.contains(bundle) ? "Rangée dans la seconde ligne" : "Conservée dans la barre principale")
                            }
                        }
                        if applications.isEmpty && !organizer.isRefreshing {
                            Text(search.isEmpty ? "Aucune application avec une icône compatible n’a été trouvée. Ouvrez l’application souhaitée, puis actualisez." : "Aucune application ne correspond à la recherche.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Activez « Tout réafficher » ci-dessous. Maintenez ensuite ⌘ et glissez les icônes à ranger à gauche du repère │ ; gardez le icône du gestionnaire à droite. Désactivez « Tout réafficher » pour terminer.")
                            .font(.callout)
                    }
                    HStack {
                        Button("Actualiser les applications") { refreshPermissions(); organizer.refresh() }
                            .disabled(!hasAccessibility || organizer.isRefreshing)
                        if organizer.isRefreshing { ProgressView().controlSize(.small).accessibilityLabel("Actualisation des applications") }
                    }
                }

                Section("Affichage et accès aux icônes") {
                    Button(organizer.isExpanded ? "Fermer la seconde ligne" : "Ouvrir la seconde ligne") {
                        organizer.setExpanded(!organizer.isExpanded)
                    }.disabled(!hasAccessibility)
                    Toggle("Tout réafficher dans la barre principale", isOn: Binding(get: { organizer.isArranging }, set: { organizer.setArranging($0) }))
                    Text("Permet d’accéder directement à toutes vos icônes. Vos choix restent mémorisés. Désactiver le gestionnaire ou quitter Notch les réaffiche également.")
                        .font(.caption).foregroundStyle(.secondary)
                    if organizer.usesNativeHiding {
                        Label("Mode expérimental sur macOS 27 : certains modules système et l’accès au centre de notifications peuvent être affectés. Utilisez « Tout réafficher » si nécessaire.", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Section {
                    DisclosureGroup("Fonctionnement et confidentialité") {
                        Text("Les images restent uniquement en mémoire. Aucun enregistrement du bureau ni flux de capture permanent. Une image manquante peut nécessiter un bref réaffichage de la barre principale ; une icône en débordement peut garder une image de remplacement. Le gestionnaire reste accessible lorsque la notch est fermée.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        // Refresh permission indicators on return from System Settings, without
        // cancelling an in-flight native menu when the grants have not changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            let accessibilityChanged = hasAccessibility != NUMenuPermissions.hasAccessibility
            let imagesChanged = hasImages != NUMenuPermissions.hasScreenRecording
            refreshPermissions()
            if accessibilityChanged || imagesChanged { organizer.refresh() }
        }
        .onAppear { refreshPermissions(); organizer.refresh() }
    }

    private func refreshPermissions() {
        hasAccessibility = NUMenuPermissions.hasAccessibility
        hasImages = NUMenuPermissions.hasScreenRecording
    }

    private func permissionRow(title: String, detail: String, granted: Bool, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(title, systemImage: granted ? "checkmark.circle.fill" : "lock.circle")
                    .foregroundStyle(granted ? Color.green : Color.primary)
                Spacer()
                Text(granted ? "Autorisée" : "À autoriser").font(.caption).foregroundStyle(.secondary)
                Button(granted ? "Gérer…" : "Autoriser…", action: action)
            }
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical, 3)
    }
}
