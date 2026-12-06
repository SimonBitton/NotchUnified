import AppKit
import CoreAudio
import CoreGraphics
import IOKit
import SwiftUI

struct PeripheralCenterView: View {
    private enum Section: String, CaseIterable, Identifiable {
        case audio = "Audio"
        case video = "Vidéo"
        case storage = "Stockage"
        case ports = "Ports et câbles"

        var id: Self { self }
    }

    @State private var section = Section.storage
    @State private var volumes: [MetricsVolume] = []
    @State private var screens: [Display] = []
    @State private var outputs: [PeripheralAudio.Device] = []
    @State private var inputs: [PeripheralAudio.Device] = []
    @State private var outputID: AudioDeviceID = 0
    @State private var inputID: AudioDeviceID = 0
    @StateObject private var operations = PeripheralOperations.shared
    @State private var audioError: String?
    @State private var displayError: String?
    @Environment(\.notchModuleHeight) private var moduleHeight

    var body: some View {
        VStack(spacing: 8) {
            Picker("Centre périphérique", selection: $section) {
                ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if section == .ports {
                CableModuleView(headerAllowance: 31)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        switch section {
                        case .audio: audio
                        case .video: video
                        case .storage: storage
                        case .ports: EmptyView()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: max(75, moduleHeight - 33))
            }
        }
        .task(id: section) {
            switch section {
            case .audio:
                for await _ in PeripheralAudio.updates() {
                    guard !Task.isCancelled else { break }
                    refreshAudio()
                }
            case .video: screens = Display.current()
            case .storage: await refreshVolumes()
            case .ports: break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            if section == .video { screens = Display.current() }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification))
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didRenameVolumeNotification))) { _ in
            if section == .storage { Task { await refreshVolumes() } }
        }
        .onChange(of: operations.busy) { _, busy in
            if !busy, section == .storage { Task { await refreshVolumes() } }
        }
    }

    private var audio: some View {
        VStack(alignment: .leading, spacing: 9) {
            audioPicker(.output, devices: outputs, current: outputID)
            audioPicker(.input, devices: inputs, current: inputID)
            if let audioError { Text(audioError).font(.caption).foregroundStyle(.orange) }
            Button("Réglages Son…", systemImage: "gearshape") {
                openSettings("Sound")
            }
        }
    }

    private func audioPicker(_ direction: PeripheralAudio.Direction, devices: [PeripheralAudio.Device], current: AudioDeviceID) -> some View {
        HStack {
            Label(direction.rawValue, systemImage: direction == .output ? "speaker.wave.2" : "mic")
            Spacer()
            Picker(direction.rawValue, selection: Binding(get: { current }, set: { id in
                let result = PeripheralAudio.select(id, for: direction)
                audioError = result == noErr ? nil : "macOS a refusé le changement audio (\(result))."
                refreshAudio()
            })) {
                if !devices.contains(where: { $0.id == current }) {
                    Text("Indisponible").tag(current)
                }
                ForEach(devices) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .disabled(devices.isEmpty)
        }
        .padding(8)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
    }

    private var video: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(screens) { screen in
                HStack {
                    Label(screen.name, systemImage: screen.builtIn ? "laptopcomputer" : "display")
                    Spacer()
                    Text(screen.details).font(.caption).foregroundStyle(.secondary)
                    if !screen.main && !screen.mirrored {
                        Button("Utiliser comme écran principal") { makePrimary(screen) }
                            .lineLimit(1)
                    }
                }
                .padding(8)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            }
            if let displayError { Text(displayError).font(.caption).foregroundStyle(.orange) }
            NotchCameraSourcePicker()
            HStack {
                Button("Disposition et recopie…", systemImage: "display.2") {
                    openSettings("Displays")
                }
                Button("Aperçu caméra", systemImage: "video") {
                    UnifiedModuleHost.shared.show(.camera)
                }
            }
        }
    }

    private var storage: some View {
        VStack(alignment: .leading, spacing: 8) {
            if volumes.isEmpty {
                Label("Aucun volume externe monté", systemImage: "externaldrive")
                    .foregroundStyle(.secondary)
            }
            ForEach(volumes) { volume in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Label(volume.name, systemImage: "externaldrive")
                            .fontWeight(.medium)
                            .lineLimit(1)
                        Spacer()
                        Button("Ouvrir", systemImage: "folder") {
                            NSWorkspace.shared.open(URL(fileURLWithPath: volume.path, isDirectory: true))
                        }
                        Button("Copier…", systemImage: "doc.on.doc") { chooseFiles(for: volume) }
                            .disabled(volume.readOnly == true || operations.busy)
                        Button("Éjecter", systemImage: "eject") { operations.eject(volume) }
                            .disabled(operations.busy)
                    }
                    HStack {
                        Text([volume.connection, volume.format, volume.readOnly == true ? "Lecture seule" : nil]
                            .compactMap { $0 }.joined(separator: " · "))
                        Spacer()
                        Text("\(bytes(volume.free)) libres sur \(bytes(volume.total))")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    ProgressView(value: volume.usedFraction)
                        .accessibilityLabel("Espace utilisé")
                }
                .padding(8)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            }
            if operations.busy, let progress = operations.progress {
                ProgressView(value: progress)
            }
            if let message = operations.message {
                Text(message).font(.caption).foregroundStyle(operations.failed ? .orange : .secondary)
            }
            Button("Actualiser", systemImage: "arrow.clockwise") {
                Task { await refreshVolumes() }
            }
        }
    }

    private func refreshAudio() {
        outputs = PeripheralAudio.devices(for: .output)
        inputs = PeripheralAudio.devices(for: .input)
        outputID = PeripheralAudio.current(.output)
        inputID = PeripheralAudio.current(.input)
    }

    private func refreshVolumes() async {
        let values = await Task.detached(priority: .userInitiated) { PeripheralStorage.volumes() }.value
        if !Task.isCancelled { volumes = values }
    }

    private func chooseFiles(for volume: MetricsVolume) {
        let panel = NSOpenPanel()
        panel.message = "Choisis les éléments à copier vers \(volume.name)."
        panel.prompt = "Copier"
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        NSApp.activate()
        panel.begin { response in
            if response == .OK { operations.copy(panel.urls, to: volume) }
        }
    }

    private func bytes(_ value: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .file)
    }

    private func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.\(pane)-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func makePrimary(_ screen: Display) {
        displayError = nil
        let liveScreens = Display.current()
        guard liveScreens.contains(where: { $0.id == screen.id && !$0.mirrored }),
              !liveScreens.contains(where: \.mirrored) else {
            displayError = "Désactive la recopie vidéo avant de changer l’écran principal."
            return
        }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            displayError = "La configuration des écrans est indisponible."
            return
        }
        let base = CGDisplayBounds(screen.id).origin
        for display in liveScreens {
            let origin = CGDisplayBounds(display.id).origin
            let status = CGConfigureDisplayOrigin(config, display.id, Int32(origin.x - base.x), Int32(origin.y - base.y))
            if status != .success {
                CGCancelDisplayConfiguration(config)
                displayError = "macOS a refusé la disposition des écrans."
                return
            }
        }
        if CGCompleteDisplayConfiguration(config, .permanently) != .success {
            displayError = "macOS n’a pas appliqué le changement d’écran principal."
        }
        screens = Display.current()
    }

    private struct Display: Identifiable {
        let id: CGDirectDisplayID
        let name: String
        let builtIn: Bool
        let main: Bool
        let mirrored: Bool
        let details: String

        @MainActor static func current() -> [Self] {
            NSScreen.screens.compactMap { screen in
                guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
                let id = number.uint32Value
                let main = CGDisplayIsMain(id) != 0
                let mirrored = CGDisplayIsInMirrorSet(id) != 0
                var details = [String]()
                if main { details.append("Principal") }
                if mirrored { details.append("Recopie") }
                if let mode = CGDisplayCopyDisplayMode(id) {
                    details.append("\(mode.pixelWidth) × \(mode.pixelHeight)")
                    if mode.refreshRate > 0 { details.append("\(mode.refreshRate.formatted(.number.precision(.fractionLength(0...2)))) Hz") }
                }
                return Self(id: id, name: screen.localizedName, builtIn: CGDisplayIsBuiltin(id) != 0, main: main, mirrored: mirrored, details: details.joined(separator: " · "))
            }
        }
    }
}

@MainActor
final class PeripheralOperations: ObservableObject {
    static let shared = PeripheralOperations()

    @Published private(set) var busy = false
    @Published private(set) var progress: Double?
    @Published private(set) var message: String?
    @Published private(set) var failed = false

    func eject(_ volume: MetricsVolume) {
        guard !busy else { return }
        busy = true
        failed = false
        message = "Éjection de \(volume.name)…"
        Task {
            do {
                let url = try await Task.detached { try PeripheralStorage.mountedURL(for: volume) }.value
                try NSWorkspace.shared.unmountAndEjectDevice(at: url)
                message = "\(volume.name) peut être débranché."
            } catch {
                failed = true
                message = error.localizedDescription
            }
            busy = false
        }
    }

    func copy(_ sources: [URL], to volume: MetricsVolume) {
        guard !busy, !sources.isEmpty else { return }
        busy = true
        failed = false
        progress = 0
        message = "Copie vers \(volume.name)…"
        Task {
            var errors: [String] = []
            for (index, source) in sources.enumerated() {
                do {
                    try await Task.detached(priority: .userInitiated) { try PeripheralStorage.copy(source, to: volume) }.value
                } catch {
                    errors.append("\(source.lastPathComponent) · \(error.localizedDescription)")
                }
                progress = Double(index + 1) / Double(sources.count)
            }
            failed = !errors.isEmpty
            message = (["\(sources.count - errors.count)/\(sources.count) éléments copiés vers \(volume.name)."] + errors).joined(separator: "\n")
            progress = nil
            busy = false
        }
    }
}
