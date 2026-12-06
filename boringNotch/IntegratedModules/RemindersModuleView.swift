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
        if let fetch { store.cancelFetchRequest(fetch); self.fetch = nil }
        let token = UUID(); revision = token
        guard status == .fullAccess else {
            reminders = []
            lists = []
            loading = false
            return
        }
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
    var writableLists: [EKCalendar] { lists.filter(\.allowsContentModifications) }

    var preferredWritableListID: String? {
        guard let calendar = store.defaultCalendarForNewReminders(), calendar.allowsContentModifications else {
            return writableLists.first?.calendarIdentifier
        }
        return calendar.calendarIdentifier
    }

    func create(title: String, listID: String, dueDate: Date?) -> Bool {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            error = "L’accès aux rappels est requis."
            return false
        }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        guard let calendar = store.calendar(withIdentifier: listID),
              calendar.allowedEntityTypes.contains(.reminder), calendar.allowsContentModifications else {
            error = "Choisis une liste de rappels modifiable."
            return false
        }
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.calendar = calendar
        if let dueDate {
            reminder.dueDateComponents = Calendar.current.dateComponents([.calendar, .year, .month, .day], from: dueDate)
        }
        do {
            try store.save(reminder, commit: true)
            refresh()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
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
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var model = RemindersStore.shared
    @State private var list = ""
    @State private var creating = false
    @State private var title = ""
    @State private var newList = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @FocusState private var titleFocused: Bool
    var onEditingChanged: (Bool) -> Void = { _ in }
    private var items: [EKReminder] { model.reminders.filter { list.isEmpty || $0.calendar.calendarIdentifier == list } }
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label("Rappels Apple", systemImage: "checklist").font(.headline)
                Spacer()
                if authorized && !creating {
                    Button("Nouveau rappel", systemImage: "plus") { startDraft() }
                        .disabled(model.writableLists.isEmpty)
                        .accessibilityIdentifier("notch.reminders.create")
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
                }.frame(height: max(95, moduleHeight - 27))
            } else if creating {
                reminderForm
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
                }.frame(height: max(105, moduleHeight - 17))
            }
        }.foregroundStyle(.white)
        .onAppear { model.refresh() }
        .onChange(of: creating) { _, editing in onEditingChanged(editing) }
        .onDisappear { onEditingChanged(false) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refresh() }
    }
    private var reminderForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Titre du rappel", text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)
                .onSubmit(saveDraft)
                .accessibilityIdentifier("notch.reminders.title")
            HStack(spacing: 10) {
                Picker("Liste", selection: $newList) {
                    ForEach(model.writableLists, id: \.calendarIdentifier) {
                        Text($0.title).tag($0.calendarIdentifier)
                    }
                }
                .frame(maxWidth: 170)
                Toggle("Échéance", isOn: $hasDueDate).toggleStyle(.checkbox)
                if hasDueDate {
                    DatePicker("Date", selection: $dueDate, displayedComponents: .date)
                        .labelsHidden()
                        .accessibilityLabel("Date d’échéance")
                }
            }
            HStack {
                Spacer()
                Button("Annuler") { creating = false }
                Button("Ajouter", action: saveDraft)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || newList.isEmpty)
                    .accessibilityIdentifier("notch.reminders.save")
            }
        }
        .background(ReminderKeyboardHost { titleFocused = true })
    }

    private func startDraft() {
        let available = model.writableLists.map(\.calendarIdentifier)
        newList = available.contains(list) ? list : model.preferredWritableListID ?? available.first ?? ""
        title = ""
        dueDate = .now
        hasDueDate = false
        creating = true
    }

    private func saveDraft() {
        guard model.create(title: title, listID: newList, dueDate: hasDueDate ? dueDate : nil) else { return }
        if !list.isEmpty { list = newList }
        creating = false
    }

    private var authorized: Bool { model.status == .fullAccess }
}

private struct ReminderKeyboardHost: NSViewRepresentable {
    let focus: () -> Void

    func makeNSView(context: Context) -> KeyboardView {
        let view = KeyboardView()
        view.focus = focus
        return view
    }

    func updateNSView(_ nsView: KeyboardView, context: Context) { nsView.focus = focus }

    static func dismantleNSView(_ view: KeyboardView, coordinator: ()) { view.releaseKeyboard() }

    final class KeyboardView: NSView {
        var focus: (() -> Void)?
        private weak var panel: BoringNotchSkyLightWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            releaseKeyboard()
            guard let panel = window as? BoringNotchSkyLightWindow else { return }
            self.panel = panel
            panel.acceptsReminderKeyboard = true
            panel.makeKey()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.panel != nil else { return }
                self.focus?()
            }
        }

        func releaseKeyboard() {
            guard let panel else { return }
            self.panel = nil
            panel.acceptsReminderKeyboard = false
            if panel.isKeyWindow { panel.resignKey() }
        }
    }
}
