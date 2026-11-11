import SwiftUI

struct AwakeModuleView: View {
    @ObservedObject private var session = AwakeSession.shared
    @State private var duration = 30.0
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(session.active ? "Mac maintenu éveillé" : "Veille normale", systemImage: session.active ? "cup.and.saucer.fill" : "moon")
                        .foregroundStyle(session.active ? .green : .white)
                    Spacer()
                    if let end = session.endDate { Text(end, style: .timer).monospacedDigit() }
                    if session.automatic { Text("Automatique").font(.caption) }
                }
                HStack {
                    Picker("Durée", selection: $duration) {
                        Text("15 min").tag(15.0); Text("30 min").tag(30.0)
                        Text("1 h").tag(60.0); Text("2 h").tag(120.0); Text("Illimitée").tag(0.0)
                    }.frame(width: 190)
                    Toggle("Écran éveillé", isOn: $session.keepDisplayAwake).disabled(session.active)
                    Spacer()
                    Button(session.active ? "Arrêter" : "Démarrer") {
                        if session.active { session.stop() } else { session.start(minutes: duration == 0 ? nil : duration) }
                    }.buttonStyle(.borderedProminent)
                }
                HStack {
                    Toggle("Seulement sur secteur", isOn: $session.requireAC)
                    Text("Arrêt batterie ≤ \(Int(session.minimumBattery)) %").font(.caption)
                    Slider(value: $session.minimumBattery, in: 5...50, step: 5).frame(width: 90)
                }
                HStack {
                    Toggle("Déclencher sur secteur", isOn: $session.triggerAC)
                    Menu("Déclencher avec une app") {
                        Button("Aucune") { session.triggerApplicationID = "" }
                        ForEach(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }, id: \.processIdentifier) { app in
                            if let id = app.bundleIdentifier { Button(app.localizedName ?? id) { session.triggerApplicationID = id } }
                        }
                    }
                    Text(session.triggerApplicationID).font(.caption).lineLimit(1)
                }
                if let error = session.error { Text(error).font(.caption).foregroundStyle(.orange) }
            }
        }.frame(height: 120).foregroundStyle(.white)
    }
}
