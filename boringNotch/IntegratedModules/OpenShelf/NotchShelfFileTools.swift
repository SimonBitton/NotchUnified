import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchShelfFileTools: View {
    let urls: [URL]
    @ObservedObject private var operations = PeripheralOperations.shared
    @State private var formats: [OutputFormat] = []
    @State private var volumes: [MetricsVolume] = []
    @State private var catalogReady = false
    @AppStorage(NotchShelfWheel.enabledKey) private var dragWheel = true

    var body: some View {
        HStack(spacing: 8) {
            if !urls.isEmpty {
                Text("\(urls.count) sélectionné(s)")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Menu("Convertir", systemImage: "arrow.triangle.2.circlepath") {
                    ForEach(formats, id: \.self) { format in
                        Button(format.title) { ConversionRunner.shared.convert(urls, to: format) }
                    }
                    Menu("Avec réglages…") {
                        ForEach(formats.filter { !OutputOptions(format: $0, urls: urls).isEmpty }, id: \.self) { format in
                            Button(format.title) { _ = ConvertOptionsView.present(urls, to: format) }
                        }
                    }
                    .disabled(!formats.contains { !OutputOptions(format: $0, urls: urls).isEmpty })
                }
                .disabled(!catalogReady || formats.isEmpty)

                Menu("Modifier", systemImage: "wand.and.stars") {
                    ForEach(FileTool.available(for: urls), id: \.self) { tool in
                        Button(tool.notchTitle, systemImage: tool.systemImage) { ToolLauncher.open(tool, with: urls) }
                    }
                }
                .disabled(FileTool.available(for: urls).isEmpty)

                Menu("Partager et déplacer", systemImage: "square.and.arrow.up") {
                    Button("AirDrop", systemImage: "airplay.audio") { FileActions.airDrop(urls) }
                    Button("Copier les fichiers") { FileActions.copyFiles(urls) }
                    Button("Copier les chemins") { FileActions.copyPaths(urls) }
                    Button("Afficher dans le Finder") { FileActions.reveal(urls) }
                    Button("Ouvrir le dossier dans Terminal") { FileActions.openInTerminal(urls) }
                    Button("Déplacer vers un dossier…") { Self.move(urls) }
                    Menu("Copier vers un disque") {
                        ForEach(volumes) { volume in
                            Button(volume.name) { operations.copy(urls, to: volume) }
                                .disabled(volume.readOnly == true)
                        }
                    }
                    .disabled(operations.busy || volumes.isEmpty)
                }
            }

            Spacer(minLength: 0)

            Button("Ajouter", systemImage: "plus") { chooseFiles() }
                .labelStyle(.iconOnly)
                .help("Ajouter des fichiers")

            Menu("Fichiers", systemImage: "ellipsis.circle") {
                Button("Palette d’actions…") { NotchShelfWheel.shared.present(for: urls) }
                    .disabled(urls.isEmpty)
                Button("Importer les étagères OpenShelf…") { chooseImport() }
                Toggle("Palettes pendant le glisser-déposer", isOn: $dragWheel)
            }
            .labelStyle(.iconOnly)
            .help("Options de l’onglet Fichiers")
        }
        .font(.caption)
        .onChange(of: dragWheel) { NotchShelfWheel.shared.refresh() }
        .task(id: urls) {
            let current = urls
            catalogReady = false
            guard !current.isEmpty else { return }
            let catalog = await Task.detached(priority: .userInitiated) {
                (ConversionCatalog.formats(for: current, tools: ExternalTools.current), PeripheralStorage.volumes())
            }.value
            guard !Task.isCancelled else { return }
            (formats, volumes) = catalog
            catalogReady = true
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification))
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didRenameVolumeNotification))) { _ in
            if !urls.isEmpty {
                Task {
                    volumes = await Task.detached(priority: .userInitiated) { PeripheralStorage.volumes() }.value
                }
            }
        }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Ajouter"
        NSApp.activate()
        panel.begin { response in
            if response == .OK { ShelfStateViewModel.shared.addFiles(panel.urls) }
        }
    }

    private func chooseImport() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = OpenShelfImport.defaultURL.deletingLastPathComponent()
        panel.prompt = "Importer"
        panel.message = "Choisis le fichier shelves.json d’OpenShelf."
        NSApp.activate()
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task {
                do {
                    let result = try await Task.detached { try OpenShelfImport.read(from: url) }.value
                    let added = ShelfStateViewModel.shared.addFiles(result.files)
                    ToastController.shared.show(Toast(
                        systemImage: "tray.and.arrow.down",
                        title: "\(added) élément(s) ajouté(s)",
                        subtitle: result.missing == 0 ? nil : "\(result.missing) élément(s) introuvable(s)"
                    ))
                } catch {
                    ToastController.shared.show(Toast(
                        systemImage: "exclamationmark.triangle",
                        title: "Import OpenShelf impossible",
                        subtitle: error.localizedDescription
                    ), for: .seconds(5))
                }
            }
        }
    }

    @MainActor static func move(_ urls: [URL]) {
        let shelf = ShelfStateViewModel.shared
        let oldURLs = shelf.items.compactMap { item in
            item.fileURL.map { (item, $0.standardizedFileURL) }
        }
        guard let result = FileActions.moveWithPrompt(urls) else { return }
        for (item, oldURL) in oldURLs {
            if let destination = result.moves[oldURL] {
                shelf.recordMove(of: item, to: destination)
            }
        }
    }
}

private extension FileTool {
    var notchTitle: String {
        switch self {
        case .compress, .compressPDF, .compressVideo: "Compresser"
        case .metadata, .pdfMetadata: "Métadonnées"
        case .edit: "Ajuster l’image"
        case .annotate: "Annoter"
        case .addBackground: "Ajouter un fond"
        case .crop, .cropVideo: "Recadrer"
        case .resize: "Redimensionner"
        case .removeBackground: "Détourer"
        case .redact: "Masquer une zone"
        case .readQR: "Lire le QR code"
        case .ocr: "Extraire le texte (OCR)"
        case .combinePDF: "Assembler en PDF"
        case .organizePages: "Réorganiser les pages"
        case .splitPDF, .splitMedia: "Découper"
        case .trim: "Rogner la durée"
        case .speed: "Modifier la vitesse"
        case .mute: "Supprimer le son"
        case .mergeMedia: "Assembler"
        case .rotateVideo: "Faire pivoter"
        }
    }
}
