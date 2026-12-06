import SwiftUI
import UniformTypeIdentifiers

struct ClipboardHistoryModuleView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var monitor = ClipboardMonitor.shared
    @State private var searchText = ""
    @State private var showingFavoritesOnly = false
    @State private var selectedType: ClipboardItemType?
    @State private var copiedID: UUID?
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard").foregroundStyle(.brown)
                Text("Presse-papiers").font(.headline)
                Spacer()
                Button(monitor.isMonitoring ? "Pause" : "Activer") {
                    monitor.isMonitoring ? monitor.stop() : monitor.start()
                }
                Toggle("Favoris", isOn: $showingFavoritesOnly)
                    .toggleStyle(.button).frame(width: 70)
                Text("\(filteredItems.count)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 4)
            HStack(spacing: 6) {
                TextField("Rechercher dans l’historique", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                Menu {
                    Button("Tous les types") { selectedType = nil }
                    ForEach(ClipboardItemType.allCases, id: \.self) { type in
                        Button(type.rawValue) { selectedType = type }
                    }
                } label: { Label(selectedType?.rawValue ?? "Types", systemImage: "line.3.horizontal.decrease") }
                .fixedSize()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            if !monitor.isMonitoring {
                Label("Capture en pause · historique conservé", systemImage: "pause.circle")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
            }
            history
        }
        .frame(height: moduleHeight)
        .foregroundStyle(.white)
        .task(id: copiedID) {
            guard copiedID != nil else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            copiedID = nil
        }
    }

    @ViewBuilder
    private var history: some View {
        if filteredItems.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tray").font(.title).foregroundStyle(.secondary)
                Text(searchText.isEmpty && !showingFavoritesOnly ? "Aucun élément" : "Aucun résultat").font(.subheadline)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(filteredItems) { item in
                        ClipboardRow(item: item, copied: copiedID == item.id, onCopy: {
                            if monitor.copyToPasteboard(item) { copiedID = item.id }
                        },
                                     onToggleFavorite: { monitor.toggleFavorite(item) },
                                     onDelete: { monitor.remove(item) })
                    }
                }.padding(.horizontal, 8).padding(.bottom, 8)
            }
        }
    }
    private var filteredItems: [ClipboardItem] {
        monitor.items.filter { item in
            (searchText.isEmpty || (item.type != .image && item.content.localizedCaseInsensitiveContains(searchText)))
            && (!showingFavoritesOnly || item.isFavorite)
            && (selectedType == nil || selectedType == item.type)
        }
    }
}

struct ClipboardRow: View {
    let item: ClipboardItem
    var copied = false
    let onCopy: () -> Void
    let onToggleFavorite: () -> Void
    let onDelete: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.type.icon).foregroundStyle(item.type.color).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.preview).font(.system(size: 12)).lineLimit(1).truncationMode(.tail)
                Text(item.timestamp, style: .relative).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Group {
                Button(action: onToggleFavorite) {
                    Image(systemName: item.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(item.isFavorite ? .yellow : .secondary)
                        .frame(width: 22, height: 22)
                }.buttonStyle(.plain).help(item.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
                    .accessibilityLabel(item.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
                Button(action: onCopy) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc").foregroundStyle(copied ? .green : .primary).frame(width: 22, height: 22)
                }.buttonStyle(.plain).help("Copier dans le presse-papiers").accessibilityLabel("Copier dans le presse-papiers")
                Button(action: onDelete) {
                    Image(systemName: "trash").foregroundStyle(.red).frame(width: 22, height: 22)
                }.buttonStyle(.plain).help("Supprimer").accessibilityLabel("Supprimer")
            }
        }
        .padding(8)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .contextMenu {
            Button(item.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris") { onToggleFavorite() }
            Divider()
            Button("Copier") { onCopy() }
            Divider()
            Button("Supprimer", role: .destructive) { onDelete() }
        }
    }
}

enum ClipboardItemType: String, CaseIterable, Codable {
    case text = "Texte"
    case url = "URL"
    case image = "Image"
    case file = "Fichier"
    case other = "Autre"
    var icon: String {
        switch self {
        case .text: return "doc.text"
        case .url: return "link"
        case .image: return "photo"
        case .file: return "doc"
        case .other: return "doc.append"
        }
    }
    var color: Color {
        switch self {
        case .text: return .blue
        case .url: return .purple
        case .image: return .green
        case .file: return .orange
        case .other: return .gray
        }
    }
}

struct ClipboardItem: Identifiable, Codable, Equatable {
    let id: UUID
    let content: String
    let type: ClipboardItemType
    let timestamp: Date
    var isFavorite: Bool
    var preview: String {
        if type == .image { return "Image copiée" }
        if type == .file, let url = URL(string: content), url.isFileURL { return url.lastPathComponent }
        let maxLen = 80
        if content.count <= maxLen { return content }
        return String(content.prefix(maxLen)) + "…"
    }
}

@MainActor final class ClipboardMonitor: ObservableObject {
    static let shared = ClipboardMonitor()
    @Published private(set) var items: [ClipboardItem] = []
    @Published var isMonitoring: Bool {
        didSet { userDefaults.set(isMonitoring, forKey: "clipboard.monitoring") }
    }
    private var timer: Timer?
    private var lastChangeCount = 0
    private(set) var maxItems: Int
    private let userDefaults: UserDefaults
    private let pasteboard: NSPasteboard
    init(userDefaults: UserDefaults = .standard, pasteboard: NSPasteboard = .general) {
        self.userDefaults = userDefaults
        self.pasteboard = pasteboard
        let savedMax = userDefaults.integer(forKey: "clipboard.maxItems")
        self.maxItems = savedMax > 0 ? min(savedMax, 500) : 100
        self.isMonitoring = userDefaults.bool(forKey: "clipboard.monitoring")
        load()
        if isMonitoring { start() }
    }
    func start() {
        guard timer == nil else { return }
        isMonitoring = true
        lastChangeCount = pasteboard.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkPasteboard() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }
    func stop() {
        timer?.invalidate()
        timer = nil
        isMonitoring = false
    }
    func checkPasteboard() {
        guard isMonitoring else { return }
        let pb = pasteboard
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        guard let item = readPasteboard(pb) else { return }
        let existing = items.first { $0.content == item.content && $0.type == item.type }
        items.removeAll { $0.content == item.content && $0.type == item.type }
        items.insert(ClipboardItem(id: existing?.id ?? item.id, content: item.content,
                                   type: item.type, timestamp: item.timestamp,
                                   isFavorite: existing?.isFavorite ?? false), at: 0)
        trim()
        save()
    }

    private func trim() {
        let favorites = items.filter(\.isFavorite)
        let regular = items.filter { !$0.isFavorite }.prefix(max(0, maxItems - favorites.count))
        let kept = Set((favorites + Array(regular)).map(\.id))
        items.removeAll { !kept.contains($0.id) }
    }

    private func readPasteboard(_ pb: NSPasteboard) -> ClipboardItem? {
        if pb.types?.contains(.fileURL) == true,
           let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
           let file = urls.first, file.isFileURL {
            return ClipboardItem(id: UUID(), content: file.absoluteString, type: .file, timestamp: Date(), isFavorite: false)
        }
        if pb.canReadItem(withDataConformingToTypes: [UTType.image.identifier]),
           let data = pb.data(forType: .tiff) ?? pb.data(forType: .png) ?? pb.data(forType: NSPasteboard.PasteboardType("public.jpeg")) {
            let b64 = data.base64EncodedString()
            return ClipboardItem(id: UUID(), content: "image:" + b64, type: .image, timestamp: Date(), isFavorite: false)
        }
        if let string = pb.string(forType: .string), !string.isEmpty {
            let type: ClipboardItemType = string.hasPrefix("http://") || string.hasPrefix("https://") ? .url : .text
            return ClipboardItem(id: UUID(), content: string, type: type, timestamp: Date(), isFavorite: false)
        }
        return nil
    }
    @discardableResult
    func copyToPasteboard(_ item: ClipboardItem) -> Bool {
        let pb = pasteboard
        let image: Data?
        if item.type == .image {
            guard item.content.hasPrefix("image:"),
                  let data = Data(base64Encoded: String(item.content.dropFirst(6))),
                  let decoded = NSImage(data: data), let tiff = decoded.tiffRepresentation else { return false }
            image = tiff
        } else { image = nil }
        pb.clearContents()
        let success: Bool
        if let image { success = pb.setData(image, forType: .tiff) }
        else if item.type == .file {
            let url = URL(string: item.content)
            let file = url?.isFileURL == true ? url! : URL(fileURLWithPath: item.content)
            success = pb.writeObjects([file as NSURL])
        } else {
            success = pb.setString(item.content, forType: .string)
        }
        lastChangeCount = pb.changeCount
        return success
    }
    func toggleFavorite(_ item: ClipboardItem) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx].isFavorite.toggle()
            trim()
            save()
        }
    }
    func remove(_ item: ClipboardItem) {
        items.removeAll { $0.id == item.id }
        save()
    }
    func clear() {
        items.removeAll()
        save()
    }
    func setMaxItems(_ newMax: Int) {
        let clamped = min(max(newMax, 10), 500)
        if clamped != maxItems {
            maxItems = clamped
            userDefaults.set(clamped, forKey: "clipboard.maxItems")
            trim()
            save()
        }
    }
    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            userDefaults.set(data, forKey: "clipboard.history")
        }
    }
    private func load() {
        if let data = userDefaults.data(forKey: "clipboard.history"),
           let decoded = try? JSONDecoder().decode([ClipboardItem].self, from: data) {
            items = decoded
        }
    }
}