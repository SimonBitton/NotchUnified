import AppKit

enum NotchShelfDragTriggers {
    static let values: [WheelKind: NSEvent.ModifierFlags] = [
        .convert: .shift,
        .tools: [.shift, .option],
        .actions: .control,
    ]
}

@MainActor
final class NotchShelfWheel {
    static let shared = NotchShelfWheel()
    static let enabledKey = "notch.fileTools.dragWheel"
    private nonisolated static let openShelfBundleID = "app.openshelf.OpenShelf"

    private let monitor = DragMonitor()
    private let wheel = WheelController()
    private var suspended = false
    private var workspaceObservers: [NSObjectProtocol] = []

    init() {
        wheel.itemsProvider = Self.items
        wheel.onDrop = { item, urls, modifiers in
            switch item.command {
            case .convert(let format):
                if modifiers.contains(.option), ConvertOptionsView.present(urls, to: format) { return }
                ConversionRunner.shared.convert(urls, to: format)
            case .tool(let tool):
                ToolLauncher.open(tool, with: urls)
            case .action(let action):
                Self.perform(action, with: urls)
            }
        }
        monitor.onTrigger = { [weak self] kind, location, urls in
            guard let self, self.canMonitor else { return }
            let items = Self.items(for: kind, urls: urls)
            if items.isEmpty {
                self.wheel.dismiss(after: .zero)
                ToastController.shared.show(Toast(systemImage: "doc", title: "Aucun outil pour ces fichiers"), near: location)
            } else {
                self.wheel.present(items, at: location)
            }
        }
        monitor.onDragEnded = { [weak self] in self?.wheel.dragDidEnd() }
        monitor.onStep = { [weak self] direction in self?.wheel.step(direction) }
        monitor.onArrowsBlocked = { [weak self] in
            self?.wheel.showHint("Relâche ⌃ ou ⌘ avant d’utiliser les flèches")
        }
        monitor.onConfirm = { [weak self] urls in self?.wheel.confirmHighlighted(with: urls) ?? false }
    }

    private var canMonitor: Bool {
        !suspended && (UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true)
            && !NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == Self.openShelfBundleID }
    }

    func start() {
        guard workspaceObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == Self.openShelfBundleID else { return }
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        let addResults: ([URL]) -> Void = { urls in ShelfStateViewModel.shared.addFiles(urls) }
        ConversionRunner.shared.onSaved = addResults
        EditorWindowController.onSaved = addResults
        refresh()
    }

    func refresh() {
        if canMonitor {
            monitor.start()
        } else {
            monitor.stop()
            wheel.dismiss(after: .zero)
        }
    }

    func suspend() {
        suspended = true
        refresh()
    }

    func resume() {
        suspended = false
        refresh()
    }

    func stop() {
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers.removeAll()
        monitor.stop()
        wheel.dismiss(after: .zero)
    }

    func present(for urls: [URL]) {
        _ = wheel.presentForKeyboard(urls: urls, at: NSEvent.mouseLocation)
    }

    private static func items(for kind: WheelKind, urls: [URL]) -> [WheelItem] {
        switch kind {
        case .convert:
            WheelOrdering.formats(ConversionCatalog.formats(for: urls, tools: .current), for: urls).map(WheelItem.convert)
        case .tools:
            WheelOrdering.tools(FileTool.available(for: urls)).map(WheelItem.tool)
        case .actions:
            FileAction.allCases.map(WheelItem.action)
        }
    }

    private static func perform(_ action: FileAction, with urls: [URL]) {
        switch action {
        case .addToShelf:
            ShelfStateViewModel.shared.addFiles(urls)
            UnifiedModuleHost.shared.show(.shelf)
        case .airDrop: FileActions.airDrop(urls)
        case .copy: FileActions.copyFiles(urls)
        case .move: NotchShelfFileTools.move(urls)
        case .copyPath: FileActions.copyPaths(urls)
        case .terminal: FileActions.openInTerminal(urls)
        }
    }
}
