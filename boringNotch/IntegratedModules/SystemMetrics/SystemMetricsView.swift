import SwiftUI

private enum MetricsPage: String, CaseIterable, Identifiable {
    case overview = "Vue d’ensemble", cpu = "CPU et GPU", memory = "Mémoire", disk = "Disque", network = "Réseau", battery = "Batterie", sensors = "Capteurs"
    var id: Self { self }
    var icon: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .disk: "internaldrive"
        case .network: "network"
        case .battery: "battery.75percent"
        case .sensors: "thermometer.medium"
        }
    }
}

struct SystemMetricsView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var batteryStatus = BatteryStatusViewModel.shared
    @ObservedObject private var monitor = MetricsMonitor.shared
    @State private var consumer = UUID()
    @State private var page = MetricsPage.overview
    @State private var selectedVolumeID: String?
    private var snapshot: MetricsSnapshot? { monitor.snapshot }
    private let unavailable = "Indisponible"
    var body: some View {
        VStack(spacing: 4) {
            HStack {
                if page != .overview {
                    Button { page = .overview } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(.plain).help("Vue d’ensemble").accessibilityLabel("Revenir à la vue d’ensemble")
                }
                Label(page.rawValue, systemImage: page.icon).font(.caption.weight(.semibold))
                Spacer()
                if let timestamp = snapshot?.timestamp {
                    Text(timestamp, style: .time).font(.system(size: 9)).foregroundStyle(.secondary)
                }
                Circle().fill(monitor.isSampling ? .green : .gray).frame(width: 5, height: 5)
                Text("Direct · ~1 s").font(.system(size: 9)).foregroundStyle(.secondary)
                Button { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/Applications/Utilities/Activity Monitor.app"), configuration: NSWorkspace.OpenConfiguration()) } label: {
                    Image(systemName: "chart.xyaxis.line").font(.system(size: 10, weight: .medium))
                }
                .buttonStyle(.plain)
                .help("Ouvrir le Moniteur d’activité")
                .accessibilityLabel("Ouvrir le Moniteur d’activité")
            }
            if let s = snapshot {
                if page == .overview { overview(s) }
                else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 7) { details(s) }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 3)
                    }.frame(maxHeight: .infinity)
                }
            } else {
                ProgressView("Lecture des mesures locales…").font(.caption).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: max(143, moduleHeight + 21)).foregroundStyle(.white)
        .onAppear { monitor.attach(consumer) }
        .onDisappear { monitor.detach(consumer) }
    }
    private func percent(_ value: Double?) -> String { value.map { String(format: "%.0f %%", $0) } ?? "—" }
    private func temperature(_ value: Double?) -> String { value.map { String(format: "%.1f °C", $0) } ?? "—" }
    private func frequency(_ value: Double?) -> String { value.map { String(format: "%.2f GHz", $0 / 1000) } ?? "Repos / non fourni" }
    private func bytes(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(min(value, Double(Int64.max - 1024))), countStyle: .memory)
    }
    private func rate(_ value: Double?) -> String { value.map { bytes($0) + "/s" } ?? "…" }
    private func total(_ rows: [MetricsIO], _ field: KeyPath<MetricsIO, Double?>) -> Double? {
        let values = rows.compactMap { $0[keyPath: field] }
        return values.isEmpty ? nil : values.reduce(0,+)
    }
    private func pressure(_ value: Int?) -> String {
        switch value { case 1: "Normale"; case 2: "Élevée"; case 4: "Critique"; default: unavailable }
    }
    private func fanText(_ s: MetricsSnapshot) -> String {
        guard s.sensorsReady else { return "Lecture des capteurs…" }
        let values = s.sensors.filter { $0.unit == "tr/min" }
        if s.fanCount == 0 { return "Sans ventilateur" }
        return values.isEmpty ? "Ventilateurs : non fournis" : values.map { String(format: "%.0f", $0.value) }.joined(separator: " / ") + " tr/min"
    }
    private func overview(_ s: MetricsSnapshot) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            card(.cpu, "CPU \(percent(s.cpu)) · GPU \(percent(s.gpus.compactMap(\.load).max()))", "CPU \(temperature(s.cpuTemperature)) · GPU \(temperature(s.gpuTemperature))", .mint)
            card(.memory, "\(bytes(s.memory?.used)) / \(bytes(s.memory?.total))", "\(bytes(s.memory?.available)) disponibles", .purple)
            card(.disk, "\(bytes(s.volumes.first?.free)) libres", "\(s.volumes.filter(\.isExternal).count) ext. · L \(rate(total(s.disk, \.read))) · É \(rate(total(s.disk, \.write)))", .orange)
            card(.network, "↓ \(rate(total(s.network, \.read)))", "↑ \(rate(total(s.network, \.write))) · \(s.network.count) interfaces", .cyan)
            card(.battery, s.battery.map { percent($0.level) + ($0.charging ? " · en charge" : "") } ?? "Sans batterie", s.battery.map { "Santé \(percent($0.health)) · \($0.cycles.map(String.init) ?? "—") cycles" } ?? "Aucune batterie interne détectée", .green)
            card(.sensors, fanText(s), s.sensorsReady ? "\(s.sensors.count) mesures disponibles" : "Initialisation du SMC…", .pink)
        }
    }
    private func card(_ destination: MetricsPage, _ value: String, _ detail: String, _ color: Color) -> some View {
        Button { page = destination } label: {
            VStack(alignment: .leading, spacing: 3) {
                Label(destination.rawValue, systemImage: destination.icon).foregroundStyle(color).font(.system(size: 9, weight: .semibold))
                Text(value).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(detail).font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
            }.frame(maxWidth: .infinity, minHeight: 43, alignment: .leading).padding(5)
                .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).help("Ouvrir : " + destination.rawValue)
    }
    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) { Text(label).foregroundStyle(.secondary); Spacer(minLength: 6); Text(value).monospacedDigit().multilineTextAlignment(.trailing) }.font(.system(size: 10))
    }
    private func note(_ value: String) -> some View { Text(value).font(.system(size: 9)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    private func chart(_ values: [Double?], unit: String, maximum: Double? = nil) -> some View {
        let valid = values.compactMap { $0 }
        let peak = maximum ?? max(valid.max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 2) {
            MetricsSparkline(values: values, maximum: peak).stroke(.mint, lineWidth: 1.4).frame(height: 30)
            Text("\(values.count) dernières mesures · échelle 0–\(String(format: "%.0f", peak)) \(unit)").font(.system(size: 8)).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private func details(_ s: MetricsSnapshot) -> some View {
        switch page {
        case .overview: EmptyView()
        case .cpu:
            row(s.cpuName, "\(s.cores.count) cœurs logiques · \(percent(s.cpu))")
            chart(monitor.history.map(\.cpu), unit: "%", maximum: 100)
            row("CPU · température moyenne des zones", temperature(s.cpuTemperature))
            row("CPU · cœurs économes, fréquence active", frequency(s.frequencies["e"]))
            row("CPU · cœurs performants, fréquence active", frequency(s.frequencies["p"]))
            if s.frequencies["m"] != nil { row("CPU · cluster supplémentaire", frequency(s.frequencies["m"])) }
            if s.gpus.isEmpty { row("GPU", unavailable) }
            ForEach(s.gpus) { gpu in
                row(gpu.name, percent(gpu.load))
                row("GPU · fréquence active moyenne", frequency(gpu.mhz ?? s.frequencies["g"]))
                row("GPU · température moyenne des zones", temperature(gpu.temperature ?? s.gpuTemperature))
            }
            ForEach(Array(s.cores.enumerated()), id: \.offset) { index, load in row("Cœur logique \(index + 1)", percent(load)) }
            note("Fréquences moyennes pendant les états actifs, mesurées par IOReport ; un cluster au repos peut ne fournir aucune fréquence. La mémoire GPU Apple Silicon est partagée avec la RAM.")
        case .memory:
            row("RAM utilisée / totale", "\(bytes(s.memory?.used)) / \(bytes(s.memory?.total))")
            row("Disponible (cache récupérable compris)", bytes(s.memory?.available))
            chart(monitor.history.map { $0.memory.map { $0.used / $0.total * 100 } }, unit: "%", maximum: 100)
            row("Pression mémoire", pressure(s.memory?.pressure))
            row("Mémoire compressée", bytes(s.memory?.compressed))
            row("Mémoire câblée", bytes(s.memory?.wired))
            row("Cache fichiers / purgeable", bytes(s.memory?.cached))
            row("Swap utilisé", bytes(s.memory?.swap))
            note("Lecture Mach VM. Disponible signifie réutilisable par les applications, pas seulement les pages physiquement libres. Les catégories VM restent une estimation proche du Moniteur d’activité.")
        case .disk:
            storage(s)
        case .network:
            if s.network.isEmpty { note("Aucune interface Wi-Fi/Ethernet active ou compteurs indisponibles.") }
            ForEach(s.network) { interface in row(interface.name, "↓ \(rate(interface.read)) · ↑ \(rate(interface.write))") }
            chart(monitor.history.map { total($0.network, \.read).map { $0 / 1048576 } }, unit: "Mio/s en réception")
            row("Total réception", rate(total(s.network, \.read)))
            row("Total émission", rate(total(s.network, \.write)))
            note("Trafic local des interfaces physiques en*, en octets/s. Les interfaces VPN, ponts et loopback ne sont pas additionnées pour éviter les doubles comptes. Ce n’est pas un test du débit maximal Internet ; aucun serveur n’est contacté.")
        case .battery:
            if let battery = s.battery {
                row("Niveau", percent(battery.level))
                row("Alimentation", battery.external ? (battery.charging ? "Secteur · en charge" : "Secteur · charge suspendue/complète") : "Sur batterie")
                row("Durée estimée", batteryStatus.timeEstimate.detailText)
                row("Santé estimée", percent(battery.health))
                row("Usure estimée", percent(battery.health.map { 100 - $0 }))
                row("Cycles", battery.cycles.map(String.init) ?? unavailable)
                row("Température batterie", temperature(battery.temperature))
                row("Tension", battery.voltage.map { String(format: "%.2f V", $0) } ?? unavailable)
                row("Puissance batterie (+ charge / − décharge)", battery.watts.map { String(format: "%+.1f W", $0) } ?? unavailable)
                if let condition = battery.condition { row("État publié par macOS", condition) }
                note("Santé = capacité maximale mesurée / capacité de conception, plafonnée à 100 %. Cette estimation peut différer de Santé de la batterie dans macOS. Aucun réglage de charge n’est modifié.")
            } else { note("Aucune batterie interne détectée. Les Mac de bureau ne fournissent pas ces mesures.") }
        case .sensors:
            row("État thermique macOS", [0: "Normal", 1: "Modéré", 2: "Élevé", 3: "Critique"][s.thermalState] ?? unavailable)
            row("Ventilation", fanText(s))
            row("Temps depuis le démarrage", Duration.seconds(s.uptime).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated)))
            note("Zones thermiques SMC, actualisées environ toutes les 2 s : elles ne correspondent pas individuellement aux cœurs CPU/GPU. Les codes identifient les capteurs ; leur rôle peut varier selon le modèle. Lecture seule, sans contrôle des ventilateurs.")
            if !s.sensorsReady { note("Première mesure en cours…") }
            else if !s.smcAvailable { note("Le contrôleur SMC n’est pas accessible sur ce Mac. Aucun capteur n’est inventé.") }
            else if s.sensors.isEmpty { note("Aucune mesure lisible fournie par le SMC.") }
            ForEach(s.sensors) { sensor in row(sensor.name, String(format: "%.1f %@", sensor.value, sensor.unit)) }
        }
    }
    @ViewBuilder private func storage(_ s: MetricsSnapshot) -> some View {
        HStack {
            Text("Volumes montés (\(s.volumes.count))").font(.system(size: 10, weight: .semibold))
            Spacer()
            Text("\(s.volumes.filter(\.isExternal).count) externe(s) / amovible(s)").font(.system(size: 9)).foregroundStyle(.secondary)
        }
        ScrollView(.horizontal, showsIndicators: true) {
            HStack(spacing: 7) {
                ForEach(s.volumes) { volume in
                    Button { selectedVolumeID = volume.id } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Label(volume.name, systemImage: volume.virtual ? "opticaldiscdrive" : (volume.isExternal ? "externaldrive" : "internaldrive"))
                                .font(.system(size: 10, weight: .semibold)).lineLimit(1)
                            Text("\(volume.location) · \(volume.connection ?? "Connexion non fournie")")
                                .font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(1)
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.12))
                                    Capsule().fill(volume.lowSpace ? Color.orange : Color.mint)
                                        .frame(width: geometry.size.width * volume.usedFraction)
                                }
                            }.frame(height: 5).accessibilityHidden(true)
                            Text("\(bytes(volume.free)) libres / \(bytes(volume.total))")
                                .font(.system(size: 8)).lineLimit(1)
                        }.frame(width: 178, alignment: .leading).padding(7)
                            .background(.white.opacity(MetricsVolume.selection(selectedVolumeID, in: s.volumes)?.id == volume.id ? 0.13 : 0.055), in: RoundedRectangle(cornerRadius: 8))
                            .overlay { RoundedRectangle(cornerRadius: 8).stroke(MetricsVolume.selection(selectedVolumeID, in: s.volumes)?.id == volume.id ? Color.mint.opacity(0.7) : .clear, lineWidth: 1) }
                    }.buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(volume.name), \(volume.location), \(bytes(volume.free)) libres sur \(bytes(volume.total))")
                        .accessibilityAddTraits(.isButton)
                        .help("Afficher les détails de " + volume.name)
                }
            }.padding(.vertical, 2)
        }.frame(height: 77)
        if !s.volumes.contains(where: \.isExternal) {
            note("Aucun volume externe monté. Les disques USB, Thunderbolt et cartes mémoire montés apparaissent automatiquement ici.")
        }
        if let volume = MetricsVolume.selection(selectedVolumeID, in: s.volumes) {
            row(volume.name, percent(volume.usedFraction * 100) + " utilisés")
            if volume.lowSpace {
                Label("Espace faible : moins de 10 % disponible", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10)).foregroundStyle(.orange)
            }
            row("Utilisé / capacité du volume", "\(bytes(volume.used)) / \(bytes(volume.total))")
            row("Espace libre alloué", bytes(volume.free))
            row("Format", volume.format?.uppercased() ?? unavailable)
            row("Connexion", volume.connection ?? unavailable)
            row("Support", volume.solidState.map { $0 ? "SSD" : "Disque dur" } ?? "Type non publié")
            if let model = volume.model, !model.isEmpty { row("Modèle", model) }
            row("Accès", volume.readOnly.map { $0 ? "Lecture seule" : "Lecture et écriture" } ?? unavailable)
            row("Chiffrement du volume", volume.encrypted.map { $0 ? "Oui" : "Non" } ?? unavailable)
            row("Éjectable", volume.ejectable.map { $0 ? "Oui" : "Non" } ?? unavailable)
            row("Identifiant macOS", volume.bsdName ?? unavailable)
            row("Point de montage", volume.path)
            if let activity = volume.activity(in: s.disk) {
                row("Lecture du support", rate(activity.read))
                row("Écriture du support", rate(activity.write))
                chart(monitor.history.map { $0.disk.first { $0.id == activity.id }?.read.map { $0 / 1048576 } }, unit: "Mio/s en lecture")
                chart(monitor.history.map { $0.disk.first { $0.id == activity.id }?.write.map { $0 / 1048576 } }, unit: "Mio/s en écriture")
            } else { row("Activité du support", "Non publiée / association indisponible") }
            Button("Ouvrir dans le Finder", systemImage: "folder") { NSWorkspace.shared.open(URL(fileURLWithPath: volume.path)) }
                .font(.system(size: 10))
        }
        Divider()
        row("Tous les supports physiques · lecture", rate(total(s.disk, \.read)))
        row("Tous les supports physiques · écriture", rate(total(s.disk, \.write)))
        note("Faire défiler horizontalement pour choisir un volume, verticalement pour ses détails. Les débits concernent le support physique : plusieurs volumes APFS peuvent partager les mêmes mesures. Leurs capacités ne sont pas additionnées. Les images disque sont identifiées séparément et exclues des débits matériels. Le libre exclut l’espace purgeable potentiel. Les volumes non montés ou inaccessibles ne sont pas listés.")
    }

}

private struct MetricsSparkline: Shape {
    var values: [Double?]
    var maximum: Double
    func path(in rect: CGRect) -> Path {
        var path = Path(); var connected = false
        for (index, value) in values.enumerated() {
            guard let value, value.isFinite else { connected = false; continue }
            let x = rect.width * Double(index) / Double(max(1, values.count - 1))
            let y = rect.height * (1 - min(1, max(0, value / max(1, maximum))))
            if connected { path.addLine(to: CGPoint(x: x, y: y)) }
            else { path.move(to: CGPoint(x: x, y: y)); connected = true }
        }
        return path
    }
}
