import SwiftUI
import AppKit

/// Small, local tools. No capture, network access or background polling.
struct GadgetsModuleView: View {
    private enum Tool: String, CaseIterable, Identifiable {
        case breathe = "Respiration", dice = "Dés", coin = "Pile ou face", draw = "Tirage au sort"
        case counter = "Compteur", note = "Mémo", clocks = "Horloges", identifier = "Identifiant"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .breathe: return "wind"
            case .dice: return "dice"
            case .coin: return "circle.lefthalf.filled"
            case .draw: return "shuffle"
            case .counter: return "number"
            case .note: return "note.text"
            case .clocks: return "globe.europe.africa"
            case .identifier: return "number.square"
            }
        }
    }
    @Environment(\.notchModuleHeight) private var moduleHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tool: Tool = .breathe
    @State private var breathingSince: Date?
    @State private var dice = [1, 1]
    @State private var twoDice = false
    @State private var coin: String?
    @State private var choices = "Pizza\nSushi\nPâtes"
    @State private var winner: String?
    @AppStorage("notch.gadgets.counter") private var count = 0
    @AppStorage("notch.gadgets.note") private var note = ""
    @State private var identifier = UUID().uuidString
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Petits gadgets", systemImage: "wand.and.stars").font(.headline).foregroundStyle(.purple)
                Spacer()
                Picker("Gadget", selection: $tool) {
                    ForEach(Tool.allCases) { item in Label(item.rawValue, systemImage: item.symbol).tag(item) }
                }.labelsHidden().frame(width: 175)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: moduleHeight).tint(.purple).notchPanel()
        .onChange(of: tool) { _, _ in breathingSince = nil; copied = false }
        .onDisappear { breathingSince = nil }
    }

    @ViewBuilder private var content: some View {
        switch tool {
        case .breathe:
            if let start = breathingSince {
                TimelineView(.periodic(from: start, by: 1)) { context in
                    let elapsed = max(0, Int(context.date.timeIntervalSince(start)))
                    let phase = elapsed % 16
                    let inhale = phase < 4
                    let hold = phase >= 4 && phase < 8
                    let remaining = inhale ? 4 - phase : hold ? 8 - phase : 16 - phase
                    HStack(spacing: 18) {
                        Image(systemName: "wind").font(.system(size: 32))
                            .frame(width: 72, height: 72)
                            .background(.purple.opacity(inhale || hold ? 0.24 : 0.08), in: Circle())
                            .scaleEffect(reduceMotion ? 1 : inhale || hold ? 1.08 : 0.88)
                            .animation(reduceMotion ? nil : .easeInOut(duration: 3), value: inhale || hold)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(inhale ? "Inspirez" : hold ? "Retenez doucement" : "Expirez").font(.title3.weight(.semibold))
                            Text("\(remaining) s · cycle \(elapsed / 16 + 1)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Arrêter") { breathingSince = nil }
                    }.padding(8)
                }
            } else {
                Text("Une petite pause").font(.title3.weight(.semibold))
                Text("Inspirez 4 s, retenez 4 s, expirez 8 s. Suivez le texte ou le mouvement, à votre rythme.").font(.callout).foregroundStyle(.secondary)
                Button("Commencer") { breathingSince = Date() }.buttonStyle(NotchActionStyle(accent: .purple, prominent: true))
                caption("L’exercice s’arrête quand vous changez d’outil ou fermez la notch.")
            }
        case .dice:
            HStack(spacing: 14) {
                ForEach(0..<(twoDice ? 2 : 1), id: \.self) { index in
                    Image(systemName: "die.face.\(dice[index]).fill")
                        .font(.system(size: 48)).foregroundStyle(.purple)
                        .accessibilityLabel("Dé \(index + 1) : \(dice[index])")
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Toggle("Deux dés", isOn: $twoDice)
                    Button("Lancer") { dice = [Int.random(in: 1...6), Int.random(in: 1...6)] }
                        .buttonStyle(NotchActionStyle(accent: .purple, prominent: true))
                }
            }.padding(8)
            caption(twoDice ? "Total : \(dice.reduce(0, +))" : "Un dé à six faces, toujours à portée de clic.")
        case .coin:
            HStack {
                Text(coin ?? "À vous de jouer").font(.system(size: 30, weight: .semibold, design: .rounded))
                Spacer()
                Button("Lancer la pièce") { coin = Bool.random() ? "Pile" : "Face" }.buttonStyle(NotchActionStyle(accent: .purple, prominent: true))
            }.padding(.vertical, 16)
            caption("Une chance sur deux, sans historique.")
        case .draw:
            Text("Une option par ligne").font(.caption.weight(.medium))
            TextEditor(text: $choices).font(.callout).frame(height: 70)
                .accessibilityLabel("Options du tirage, une par ligne")
            HStack {
                Text(winner ?? "Qui sera choisi ?").font(.headline).lineLimit(2).textSelection(.enabled)
                Spacer()
                Button("Tirer au sort") { winner = options.randomElement() }
                    .buttonStyle(NotchActionStyle(accent: .purple, prominent: true)).disabled(options.isEmpty)
            }
            caption("\(options.count) options distinctes · tirage local")
        case .counter:
            HStack(spacing: 16) {
                Button { if count > Int.min { count -= 1 } } label: { Image(systemName: "minus") }
                    .accessibilityLabel("Diminuer le compteur")
                Text("\(count)").font(.system(size: 40, weight: .medium, design: .rounded)).monospacedDigit()
                    .frame(maxWidth: .infinity).contentTransition(.identity)
                Button { if count < Int.max { count += 1 } } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Augmenter le compteur")
            }.padding(10)
            Button("Remettre à zéro") { count = 0 }.disabled(count == 0)
            caption("Le compteur est conservé après fermeture de Notch.")
        case .note:
            TextEditor(text: $note).font(.callout).frame(minHeight: 90)
                .accessibilityLabel("Mémo personnel, enregistré automatiquement")
            HStack {
                caption("Enregistré sur ce Mac · \(note.count) caractères")
                Spacer()
                Button(copied ? "Copié" : "Copier") { copy(note) }.disabled(note.isEmpty)
            }
        case .clocks:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 8) {
                    ForEach(["Europe/Paris", "Europe/London", "America/New_York", "Asia/Tokyo"], id: \.self) { zone in
                        if let timeZone = TimeZone(identifier: zone) {
                            HStack {
                                Text(zone.split(separator: "/").last.map(String.init)?.replacingOccurrences(of: "_", with: " ") ?? zone)
                                Spacer()
                                Text(context.date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: timeZone))).foregroundStyle(.secondary)
                                Text(context.date.formatted(Date.FormatStyle(date: .omitted, time: .standard, timeZone: timeZone))).monospacedDigit()
                            }.font(.callout)
                        }
                    }
                }
            }
            caption("Heures locales, changements d’heure pris en compte. Actualisation uniquement à l’écran.")
        case .identifier:
            Text("Un UUID pour vos idées et projets").font(.subheadline.weight(.medium))
            Text(identifier).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                .background(.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            HStack {
                Button("Générer") { identifier = UUID().uuidString; copied = false }
                Button(copied ? "Copié" : "Copier") { copy(identifier) }.buttonStyle(NotchActionStyle(accent: .purple, prominent: true))
            }
            caption("Généré localement, sans compte ni connexion.")
        }
    }
    private var options: [String] {
        var seen = Set<String>()
        return choices.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
    private func caption(_ text: String) -> some View { Text(text).font(.caption).foregroundStyle(.secondary) }
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(text, forType: .string)
    }
}
