import SwiftUI
import UniformTypeIdentifiers
import WhatCableCore
import WhatCableDarwinBackend

@MainActor
final class CableMonitor: ObservableObject {
    static let shared = CableMonitor()
    struct Card: Identifiable {
        let id: String
        var connected: Bool {
            switch summary.status { case .empty: false; default: true }
        }
        let title: String
        let summary: PortSummary
    }
    @Published private(set) var cards: [Card] = []
    @Published private(set) var report = "Lecture des ports…"
    @Published private(set) var error: String?
    @Published private(set) var updated: Date?
    @Published private(set) var json = ""
    private let provider = DarwinSnapshotProvider()
    private var task: Task<Void, Never>?
    private var visibleConsumers = Set<UUID>()
    func attach(_ id: UUID) {
        visibleConsumers.insert(id)
        guard task == nil else { return }
        task = Task { [weak self] in
            guard let self else { return }
            do {
                for try await snapshot in provider.watch() {
                    guard !Task.isCancelled else { break }
                    apply(snapshot)
                }
            } catch { self.error = error.localizedDescription }
        }
    }
    func detach(_ id: UUID) {
        visibleConsumers.remove(id)
        if visibleConsumers.isEmpty { stop() }
    }
    func stop() { task?.cancel(); task = nil }
    func apply(_ snapshot: CableSnapshot) {
        error = nil
        let context = CableSnapshotContext(snapshot: snapshot)
        cards = context.portContexts.enumerated().map { index, p in
            Card(id: p.port.portKey ?? "port-\(index)", title: p.port.portDescription ?? p.port.serviceName,
                 summary: PortSummary(port: p.port, sources: p.portSources, identities: p.portIdentities,
                                      devices: p.matchedDevices, thunderboltSwitches: snapshot.thunderboltSwitches,
                                      federatedIdentities: snapshot.federatedIdentities, usb3Transports: p.portUSB3,
                                      trmTransports: p.portTRM, cioCapability: p.portCIO,
                                      accessoryIdentity: p.portAccessory, chargerWattageSource: p.chargerWattageSource,
                                      batteryFullyCharged: snapshot.batteryFullyCharged,
                                      batteryIsCharging: snapshot.batteryIsCharging, batteryChargeState: snapshot.batteryChargeState,
                                      adapter: snapshot.adapter))
        }
        cards.sort { a, b in
            if a.connected != b.connected { return a.connected }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
        report = TextFormatter.render(ports: snapshot.ports, sources: snapshot.powerSources, identities: snapshot.identities, showRaw: true, adapter: snapshot.adapter, thunderboltSwitches: snapshot.thunderboltSwitches, isDesktopMac: snapshot.isDesktopMac, batteryFullyCharged: snapshot.batteryFullyCharged, batteryIsCharging: snapshot.batteryIsCharging, batteryChargeState: snapshot.batteryChargeState, federatedIdentities: snapshot.federatedIdentities, usb3Transports: snapshot.usb3Transports, trmTransports: snapshot.trmTransports, cioCapabilities: snapshot.cioCapabilities, accessoryIdentities: snapshot.accessoryIdentities, usbDevices: snapshot.usbDevices, displayPorts: snapshot.displayPorts)
        do {
            json = try JSONFormatter.render(ports: snapshot.ports, sources: snapshot.powerSources, identities: snapshot.identities, showRaw: true, adapter: snapshot.adapter, thunderboltSwitches: snapshot.thunderboltSwitches, isDesktopMac: snapshot.isDesktopMac, batteryFullyCharged: snapshot.batteryFullyCharged, batteryIsCharging: snapshot.batteryIsCharging, batteryChargeState: snapshot.batteryChargeState, federatedIdentities: snapshot.federatedIdentities, usb3Transports: snapshot.usb3Transports, trmTransports: snapshot.trmTransports, cioCapabilities: snapshot.cioCapabilities, accessoryIdentities: snapshot.accessoryIdentities, usbDevices: snapshot.usbDevices, displayPorts: snapshot.displayPorts)
        } catch { self.error = error.localizedDescription; json = "" }
        updated = Date()
    }
    func refresh() {
        Task {
            do { apply(try await provider.snapshot()) }
            catch { self.error = error.localizedDescription }
        }
    }
    func export(jsonFormat: Bool) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [jsonFormat ? .json : .plainText]
        panel.nameFieldStringValue = jsonFormat ? "diagnostic-cables.json" : "diagnostic-cables.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try (jsonFormat ? json : report).write(to: url, atomically: true, encoding: .utf8) }
        catch { self.error = error.localizedDescription }
    }
}

struct CableModuleView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var monitor = CableMonitor.shared
    @State private var consumer = UUID()
    @State private var details = false
    var headerAllowance: CGFloat = 0
    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Label("USB-C · Thunderbolt · Charge · Écran", systemImage: "cable.connector")
                Spacer()
                Button("Actualiser", systemImage: "arrow.clockwise") { monitor.refresh() }.labelStyle(.iconOnly)
                Toggle("Détails", isOn: $details).toggleStyle(.button)
                Menu("Exporter") {
                    Button("Rapport texte…") { monitor.export(jsonFormat: false) }
                    Button("Rapport JSON…") { monitor.export(jsonFormat: true) }
                    Button("Copier le rapport") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(monitor.report, forType: .string) }
                }.disabled(monitor.updated == nil)
            }.font(.caption)
            HStack {
                Text("\(monitor.cards.filter { $0.connected }.count) port(s) connecté(s) · \(monitor.cards.count) ports détectés")
                Spacer()
                if let updated = monitor.updated { Text(updated, style: .time) }
            }.font(.system(size: 10)).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if let error = monitor.error { Text(error).foregroundStyle(.orange) }
                    if details || monitor.cards.isEmpty {
                        Text(monitor.report).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    } else {
                        ForEach(monitor.cards) { card in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Circle().fill(card.connected ? .green : .gray).frame(width: 6, height: 6)
                                    Text(card.title).font(.caption).foregroundStyle(.secondary)
                                    if !card.connected { Spacer(); Text(card.summary.headline).font(.caption) }
                                }
                                if card.connected {
                                    Text(card.summary.headline).font(.headline)
                                    Text(card.summary.subtitle).font(.caption)
                                    ForEach(Array(card.summary.bullets.enumerated()), id: \.offset) { _, line in Text("• \(line)").font(.caption) }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(8).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: max(105, moduleHeight - 17 - headerAllowance))
        }.foregroundStyle(.white)
        .onAppear { monitor.attach(consumer) }
        .onDisappear { monitor.detach(consumer) }
    }
}
