import SwiftUI
import Charts

/// Quotas and local cost history remain separate: they have different sources and timestamps.
struct CodexBarModuleView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var manager = IntegrationManager.shared
    @ObservedObject private var settings = IntegrationSettings.shared
    @State private var section = "Quotas"
    @State private var refreshID = UUID()
    @State private var showProviders = false
    @EnvironmentObject private var vm: BoringViewModel
    @State private var openingMessage: String?
    init(initialSection: String = "Quotas") { _section = State(initialValue: initialSection) }
    private var provider: AIProviderUsage? { manager.providers.first { ProviderConnection.same($0.provider, settings.selectedProvider) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "chart.bar.xaxis").foregroundStyle(settings.selectedProvider == "claude" ? .orange : .cyan)
                Picker("Fournisseur", selection: $settings.provider) {
                    ForEach(settings.enabledProviders, id: \.self) { id in
                        Text(id.capitalized).tag(id)
                    }
                }.labelsHidden().frame(width: 125)
                Spacer()
                if manager.aiStatus == .refreshing || manager.costStatus == .refreshing {
                    Text("Actualisation…").font(.caption2).foregroundStyle(.secondary)
                }
                Button { refreshID = UUID() } label: { Image(systemName: "arrow.clockwise") }
                    .accessibilityLabel("Actualiser les quotas")
                Button("Fournisseurs") { showProviders = true }
                Button("Connexion") { showProviders = true }

            }
            if settings.codexBarEnabled {
                Picker("Informations du compte", selection: $section) {
                    ForEach(["Quotas", "Coûts", "Détails"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if let openingMessage {
                            HStack(alignment: .top) {
                                Text(openingMessage).font(.caption)
                                Spacer(minLength: 4)
                                Button { self.openingMessage = nil } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel("Masquer le message d’ouverture")
                            }
                        }
                        if section == "Quotas" { quotas }
                        else if section == "Coûts" { costs }
                        else { details }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 4)
                }
            } else {
                Text("Quotas Codex et Claude, sans application externe.").font(.caption).foregroundStyle(.secondary)
                Button("Activer les quotas IA") { settings.codexBarEnabled = true }
            }
        }
        .frame(height: moduleHeight, alignment: .top)
        .foregroundStyle(.primary)
        .tint(settings.selectedProvider == "claude" ? .orange : .cyan)
        .notchPanel()
        .sheet(isPresented: $showProviders) { ProviderManagementView(initialProvider: settings.selectedProvider) }
        .onChange(of: showProviders) { _, visible in vm.isIntegrationConfirmationPresented = visible }
        .onDisappear { vm.isIntegrationConfirmationPresented = false }
        .modifier(IntegrationPolling(scope: .codex, refreshID: refreshID))
    }
    @ViewBuilder private var quotas: some View {
        if manager.aiStatus != .ready {
            Text(manager.aiStatus.text).font(.caption).foregroundStyle(.orange)
            if provider != nil { Text("Dernières données connues").font(.caption2).foregroundStyle(.secondary) }
        }
        if let provider, let usage = provider.usage {
            let windows = [usage.primary, usage.secondary, usage.tertiary]
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                ForEach(0..<windows.count, id: \.self) { index in
                    if let window = windows[index], window.isSyntheticPlaceholder != true {
                        quota(window, index: index, pace: provider.pace?.window(index))
                    }
                }
            }
            if usage.windows.isEmpty { Text("Quotas indisponibles dans cette source.").font(.caption) }
            if let credits = provider.credits?.validRemaining {
                HStack { Label("Crédits", systemImage: "circle.stack"); Spacer(); Text("\(credits.formatted()) restants").monospacedDigit() }.font(.caption)
            }
            if let date = usage.updatedAt {
                Text("Mesure : \(date.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(.secondary)
                if Date().timeIntervalSince(date) >= settings.interval * 2 { Text("Données obsolètes").font(.caption).foregroundStyle(.orange) }
            } else { Text("Date de mesure inconnue").font(.caption2).foregroundStyle(.orange) }
        } else if manager.aiStatus == .ready { Text("Aucun quota disponible.").font(.caption) }
    }
    private func quota(_ window: AIUsageWindow, index: Int, pace: AIPace?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(window.title ?? (index == 0 ? "Session" : window.windowMinutes == 10080 ? "Hebdomadaire" : "Période \(index + 1)"))
                Spacer()
                if let used = window.validPercent {
                    Text("\(max(0, 100 - used).formatted(.number.precision(.fractionLength(0)))) % restants").monospacedDigit()
                } else { Text("Quota inconnu") }
            }.font(.caption.weight(.medium))
            if let used = window.validPercent {
                GeometryReader { geometry in
                    Capsule().fill(.primary.opacity(0.08))
                        .overlay(alignment: .leading) {
                            Capsule().fill(used >= 90 ? Color.red : used >= 70 ? Color.orange : Color.mint)
                                .frame(width: geometry.size.width * min(100, max(0, used)) / 100)
                        }
                }.frame(height: 5)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Consommation : \(used.formatted()) pour cent")
            }
            if let reset = window.resetsAt {
                HStack(spacing: 4) {
                    Text(reset > Date() ? "Réinitialisation" : "Réinitialisation prévue")
                    Text(reset, style: .relative)
                    Spacer()
                    Image(systemName: "clock").help(reset.formatted(date: .abbreviated, time: .shortened))
                }.font(.caption2).foregroundStyle(.secondary)
            }
            DisclosureGroup("Détails") {
            if let pace {
                HStack(spacing: 4) {
                    if let delta = pace.deltaPercent, delta.isFinite {
                        Text("\(abs(delta).formatted(.number.precision(.fractionLength(0)))) % \(delta > 0 ? "en déficit" : "en réserve")")
                    }
                    if let lasts = pace.willLastToReset { Text(lasts ? "· Jusqu’à la réinitialisation" : "· Épuisement anticipé") }
                    if let seconds = pace.etaSeconds, seconds.isFinite, seconds >= 0 {
                        Text("(\((seconds / 3600).formatted(.number.precision(.fractionLength(1)))) h)")
                    }
                }.font(.caption2).foregroundStyle(.secondary)
            }
            if let limit = window.quotaLimit, limit.isFinite, limit >= 0 {
                Text("Quota : \(limit.formatted()) \(window.quotaUnit ?? "")").font(.caption2)
            }
            }.font(.caption2)
        }.padding(8)
            .background((settings.selectedProvider == "claude" ? Color.orange : Color.cyan).opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.06)))
    }
    @ViewBuilder private var costs: some View {
        if let cost = manager.cost {
            if manager.costStatus != .ready { Text("Dernières données connues · \(manager.costStatus.text)").font(.caption2).foregroundStyle(.orange) }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                metric("Aujourd’hui · estimation", money(cost.sessionCostUSD))
                metric(cost.historyLabel ?? "\(cost.historyDays ?? 30) jours · estimation", money(cost.last30DaysCostUSD))
                metric("Jetons aujourd’hui", tokens(cost.sessionTokens))
                metric("Jetons sur la période", tokens(cost.last30DaysTokens))
            }
            Text("Coût estimé à partir des jetons · ce n’est pas une facture d’abonnement.").font(.caption2).foregroundStyle(.secondary)
            if cost.historyCoverageIsEstablished == false || (cost.incompleteRequestCount ?? 0) > 0 {
                Text("Historique partiel : les totaux peuvent être incomplets.").font(.caption2).foregroundStyle(.orange)
            }
            let days = (cost.daily ?? []).sorted { $0.date < $1.date }
            if days.contains(where: { ($0.totalCost ?? -1) >= 0 }) {
                Chart(Array(days.enumerated()), id: \.offset) { _, day in
                    if let value = day.totalCost, value.isFinite, value >= 0 {
                        BarMark(x: .value("Jour", day.date), y: .value("Coût estimé USD", value))
                            .foregroundStyle(.cyan)
                            .accessibilityLabel("\(day.date) : \(money(value)) estimés")
                    }
                }.frame(height: 45).chartXAxis(.hidden).chartYAxis(.hidden)
            }
            if !cost.models.isEmpty {
                DisclosureGroup("Modèles · \(cost.models.count)") {
                    ForEach(cost.models, id: \.name) { model in
                        row(model.name, tokens(model.tokens) + " jetons")
                    }
                }.font(.caption)
                if let model = cost.models.first { Text("Modèle principal : \(model.name)").font(.caption2).foregroundStyle(.secondary) }
            }
            if let totals = cost.totals {
                DisclosureGroup("Détail des jetons") {
                    row("Entrée", tokens(totals.inputTokens)); row("Sortie", tokens(totals.outputTokens))
                    row("Cache lu", tokens(totals.cacheReadTokens)); row("Cache créé", tokens(totals.cacheCreationTokens))
                    row("Raisonnement", tokens(totals.reasoningTokens)); row("Total", tokens(totals.totalTokens))
                }.font(.caption)
            }
            DisclosureGroup("Historique quotidien") {
                ForEach(Array(days.reversed().enumerated()), id: \.offset) { _, day in
                    row(day.date, "\(tokens(day.totalTokens)) jetons · \(money(day.totalCost))")
                }
            }.font(.caption)
            if let projects = cost.projects, !projects.isEmpty {
                DisclosureGroup("Projets · \(projects.count)") {
                    ForEach(Array(projects.enumerated()), id: \.offset) { _, project in
                        row(project.name, "\(tokens(project.totalTokens)) jetons · \(money(project.totalCost))")
                    }
                }.font(.caption)
            }
            if let date = cost.updatedAt {
                Text("Historique mesuré : \(date.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(.secondary)
                if Date().timeIntervalSince(date) >= settings.interval * 2 { Text("Historique en cache — mesure ancienne").font(.caption2).foregroundStyle(.orange) }
            }
            if let source = cost.provenance { Text("Provenance : \(source)").font(.caption2).foregroundStyle(.secondary) }
        } else {
            Text(manager.costStatus == .idle ? "Historique des coûts indisponible" : manager.costStatus.text).font(.caption).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private var details: some View {
        if let provider {
            row("Compte", provider.usage?.accountEmail ?? provider.usage?.identity?.accountEmail ?? "Indisponible")
            row("Forfait", provider.usage?.loginMethod ?? provider.usage?.identity?.loginMethod ?? "Indisponible")
            if let organization = provider.usage?.accountOrganization ?? provider.usage?.identity?.accountOrganization { row("Organisation", organization) }
            if let source = provider.source { row("Source", source) }
            if let confidence = provider.usage?.dataConfidence { row("Fiabilité déclarée", confidence) }
            if let status = provider.status {
                row("État du service", status.description ?? status.indicator ?? "Inconnu")
                if let date = status.updatedAt { row("État mesuré", date.formatted(date: .abbreviated, time: .shortened)) }
            }
            if let remaining = provider.credits?.validRemaining { row("Crédits disponibles", remaining.formatted()) }
            if let balance = provider.usage?.providerCost {
                if let amount = balance.balance, amount.isFinite { row("Solde fournisseur", "\(amount.formatted()) \(balance.currencyCode ?? "")") }
                if let limit = balance.limit, limit > 0, limit.isFinite {
                    row("Plafond fournisseur", "\(limit.formatted()) \(balance.currencyCode ?? "")")
                    if let used = balance.used, used.isFinite { row("Utilisé", used.formatted()) }
                }
            }
            ForEach(Array((provider.usage?.details ?? []).enumerated()), id: \.offset) { _, detail in
                if let title = detail.title { Text(title).font(.caption.weight(.semibold)) }
                ForEach(Array((detail.rows ?? []).enumerated()), id: \.offset) { _, item in
                    row(item.label, [item.value, item.secondaryValue].compactMap { $0 }.joined(separator: " · "))
                }
            }
        }
        if let sync = manager.aiSyncedAt { row("Synchronisé", sync.formatted(date: .omitted, time: .standard)) }
        HStack {
            Link("Tableau d’utilisation", destination: URL(string: settings.selectedProvider == "claude" ? "https://claude.ai/settings/usage" : "https://chatgpt.com/settings/usage?tab=overview")!)
            Spacer()
            Link("État du service", destination: URL(string: settings.selectedProvider == "claude" ? "https://status.claude.com" : "https://status.openai.com")!)
        }.font(.caption)
    }
    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption.weight(.semibold)).monospacedDigit()
        }
    }
    private func row(_ name: String, _ value: String) -> some View {
        HStack(alignment: .top) { Text(name).foregroundStyle(.secondary); Spacer(minLength: 8); Text(value).multilineTextAlignment(.trailing).textSelection(.enabled) }.font(.caption)
    }
    private func money(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "Indisponible" }
        return value.formatted(.currency(code: "USD"))
    }
    private func tokens(_ value: Int?) -> String {
        guard let value, value >= 0 else { return "Indisponible" }
        return value.formatted(.number.notation(.compactName))
    }
}
