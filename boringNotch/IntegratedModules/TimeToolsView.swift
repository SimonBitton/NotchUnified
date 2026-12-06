import SwiftUI

struct TimeToolsView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var tools = TimeTools.shared
    @ObservedObject private var countdown = FocusTimer.shared
    @State private var mode = "Minuterie"
    @State private var minutes = 25.0
    @State private var alarmTime = Date()
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Outil de temps", selection: $mode) {
                ForEach(["Minuterie", "Chronomètre", "Réveil"], id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            if let ringing = tools.ringing {
                HStack { Label(ringing, systemImage: "bell.fill").foregroundStyle(.orange); Spacer(); Button("Arrêter l’alerte") { tools.acknowledge() } }
            }
            if mode == "Minuterie" {
                if let end = countdown.endDate {
                    Text(end, style: .timer).font(.system(size: 38, weight: .medium, design: .rounded)).monospacedDigit()
                    Button("Annuler") { countdown.cancel() }
                } else {
                    HStack {
                        TextField("Minutes", value: $minutes, format: .number).textFieldStyle(.roundedBorder).frame(width: 80)
                        Text("minutes")
                        ForEach([5, 15, 25], id: \.self) { value in Button("\(value)") { minutes = Double(value) } }
                        Spacer()
                        Button("Démarrer") { countdown.start(minutes: minutes) }.disabled(!countdown.enabled || !minutes.isFinite || minutes < 1 || minutes > 1440)
                    }
                    if !countdown.enabled { Button("Activer la minuterie") { countdown.enabled = true } }
                    Text("De 1 minute à 24 heures. Continue lorsque la notch est fermée.").font(.caption).foregroundStyle(.secondary)
                }
            } else if mode == "Chronomètre" {
                TimelineView(.periodic(from: .now, by: tools.stopwatchStart == nil ? 1 : 0.1)) { _ in
                    Text(Self.duration(tools.elapsed)).font(.system(size: 38, weight: .medium, design: .rounded)).monospacedDigit()
                }
                HStack {
                    Button(tools.stopwatchStart == nil ? "Démarrer / reprendre" : "Pause") {
                        if tools.stopwatchStart == nil { tools.resumeStopwatch() } else { tools.pauseStopwatch() }
                    }
                    Button("Remettre à zéro") { tools.resetStopwatch() }
                }
            } else {
                HStack {
                    DatePicker("Heure", selection: $alarmTime, displayedComponents: .hourAndMinute).frame(width: 160)
                    Spacer()
                    if tools.alarmDate == nil { Button("Programmer") { tools.scheduleAlarm(time: alarmTime) } }
                    else { Button("Annuler le réveil") { tools.cancelAlarm() } }
                }
                if let date = tools.alarmDate { Text("Prévu : \(date.formatted(date: .abbreviated, time: .shortened))").font(.caption) }
                Text("Prochaine occurrence de cette heure. Notch doit rester ouverte en arrière-plan ; le réveil ne réveille pas un Mac en veille et n’est pas conservé après avoir quitté l’app.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }.frame(height: moduleHeight).tint(.orange).notchPanel()
    }
    static func duration(_ seconds: TimeInterval) -> String {
        let value = max(0, Int(seconds))
        return String(format: "%02d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
    }
}

struct TimeToolsSettings: View {
    @ObservedObject private var tools = TimeTools.shared
    @ObservedObject private var timer = FocusTimer.shared
    var body: some View {
        Section("Minuterie, chronomètre et réveil") {
            Toggle("Activer la minuterie", isOn: $timer.enabled)
            Toggle("Son à la fin de la minuterie et au réveil", isOn: $tools.sound)
            Button("Ouvrir l’onglet Temps") { UnifiedModuleHost.shared.show(.timeTools) }
            Text("Le chronomètre et les échéances continuent avec la notch fermée. Quitter Notch les arrête. Le réveil ne sort pas le Mac de veille.").font(.caption).foregroundStyle(.secondary)
        }
    }
}
