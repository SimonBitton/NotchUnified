import SwiftUI
@preconcurrency import EventKit

@MainActor final class RemindersStore: ObservableObject {
    static let shared = RemindersStore()
    @Published private(set) var reminders: [EKReminder] = []
    @Published private(set) var lists: [EKCalendar] = []
    @Published private(set) var status = EKEventStore.authorizationStatus(for: .reminder)
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    private let store = EKEventStore()
    private var observer: NSObjectProtocol?
    private var fetch: Any?
    private var revision = UUID()
    init() {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }
    func requestAccess() {
        guard !loading else { return }
        loading = true
        Task {
            do { _ = try await store.requestFullAccessToReminders() }
            catch { self.error = error.localizedDescription }
            loading = false
            refresh()
        }
    }
    func refresh() {
        status = EKEventStore.authorizationStatus(for: .reminder)
        guard status == .fullAccess else { reminders = []; lists = []; return }
        if let fetch { store.cancelFetchRequest(fetch); self.fetch = nil }
        let token = UUID(); revision = token
        loading = true; error = nil
        lists = store.calendars(for: .reminder).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        fetch = store.fetchReminders(matching: predicate) { [weak self] result in
            Task { @MainActor in
                guard let self, self.revision == token else { return }
                self.reminders = (result ?? []).sorted {
                    let a = $0.dueDateComponents.flatMap { Calendar.current.date(from: $0) } ?? .distantFuture
                    let b = $1.dueDateComponents.flatMap { Calendar.current.date(from: $0) } ?? .distantFuture
                    if a != b { return a < b }
                    return ($0.title ?? "").localizedStandardCompare($1.title ?? "") == .orderedAscending
                }
                self.loading = false; self.fetch = nil
                if result == nil { self.error = "La lecture des rappels a échoué. Réessayez." }
            }
        }
    }
    func complete(_ reminder: EKReminder) {
        guard reminder.calendar.allowsContentModifications else { error = "Cette liste est en lecture seule."; return }
        reminder.isCompleted = true
        do { try store.save(reminder, commit: true); refresh() }
        catch { reminder.isCompleted = false; self.error = error.localizedDescription }
    }
}

struct RemindersModuleView: View {
    @ObservedObject private var model = RemindersStore.shared
    @State private var list = ""
    private var items: [EKReminder] { model.reminders.filter { list.isEmpty || $0.calendar.calendarIdentifier == list } }
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label("Rappels Apple", systemImage: "checklist").font(.headline)
                Spacer()
                if authorized {
                    Picker("Liste", selection: $list) {
                        Text("Toutes les listes").tag("")
                        ForEach(model.lists, id: \.calendarIdentifier) { Text($0.title).tag($0.calendarIdentifier) }
                    }.labelsHidden().frame(maxWidth: 220)
                    Button("Actualiser", systemImage: "arrow.clockwise") { model.refresh() }.labelStyle(.iconOnly)
                }
            }
            if let error = model.error { Text(error).font(.caption).foregroundStyle(.orange) }
            if !authorized {
                VStack(spacing: 8) {
                    Text("Affichez vos tâches en cours, y compris celles sans date.").font(.caption)
                    if model.status == .notDetermined {
                        Button("Autoriser l’accès à mes rappels") { model.requestAccess() }.disabled(model.loading)
                    } else {
                        Text("L’accès aux rappels est désactivé pour Notch Unified.").font(.caption)
                        Button("Ouvrir les autorisations Rappels") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") { NSWorkspace.shared.open(url) }
                        }
                    }
                }.frame(height: 95)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if model.loading { ProgressView("Lecture des rappels…") }
                        else if items.isEmpty { Text("Aucune tâche en cours dans cette sélection.").font(.caption) }
                        ForEach(items, id: \.calendarItemIdentifier) { reminder in
                            HStack(alignment: .top) {
                                Button { model.complete(reminder) } label: { Image(systemName: "circle").font(.title3) }
                                    .buttonStyle(.plain).help("Marquer comme terminé")
                                    .accessibilityLabel("Terminer : " + (reminder.title ?? "Rappel"))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(reminder.title ?? "Sans titre").font(.callout)
                                    HStack {
                                        Text(reminder.calendar.title)
                                        if let components = reminder.dueDateComponents, let date = Calendar.current.date(from: components) {
                                            Text(date, style: .date)
                                        } else { Text("Sans date") }
                                    }.font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 105)
            }
        }.foregroundStyle(.white)
        .onAppear { model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refresh() }
    }
    private var authorized: Bool { model.status == .fullAccess }
}
