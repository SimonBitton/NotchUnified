import Foundation

/// Tests du modèle d'état AgentState (extrait de AIAgentsCore.swift).
@main struct AIAgentStateChecks {
    static func main() async throws {
        // Tous les états sont représentés par l'enum (pas de chaînes arbitraires)
        let allStates: [AgentState] = AgentState.allCases
        precondition(allStates.count == 11, "Attendu 11 états, trouvé \(allStates.count)")

        // Vérifier que chaque état a un titre et un symbole
        for state in allStates {
            precondition(!state.localizedTitle.isEmpty, "État \(state) sans titre")
            precondition(!state.systemSymbol.isEmpty, "État \(state) sans symbole")
        }

        // États actifs
        precondition(AgentState.thinking.isActive)
        precondition(AgentState.working.isActive)
        precondition(AgentState.reading.isActive)
        precondition(AgentState.editing.isActive)
        precondition(AgentState.executing.isActive)
        precondition(AgentState.waitingPermission.isActive)
        precondition(AgentState.waitingInput.isActive)
        precondition(!AgentState.idle.isActive)
        precondition(!AgentState.completed.isActive)
        precondition(!AgentState.failed.isActive)
        precondition(!AgentState.disconnected.isActive)

        // États requérant attention
        precondition(AgentState.waitingPermission.requiresAttention)
        precondition(AgentState.waitingInput.requiresAttention)
        precondition(AgentState.failed.requiresAttention)
        precondition(!AgentState.working.requiresAttention)
        precondition(!AgentState.completed.requiresAttention)

        // Mapping vers l'ancien AgentEvent.Status (rétro-compatibilité)
        let working = AgentState(from: .working)
        precondition(working == .working)
        let waiting = AgentState(from: .waiting)
        precondition(waiting == .waitingInput)
        let completed = AgentState(from: .completed)
        precondition(completed == .completed)
        let failed = AgentState(from: .failed)
        precondition(failed == .failed)
        let ended = AgentState(from: .ended)
        precondition(ended == .disconnected)

        // Décodage JSON
        let encoder = JSONEncoder()
        let data = try encoder.encode(AgentState.working)
        let decoded = try JSONDecoder().decode(AgentState.self, from: data)
        precondition(decoded == .working)

        print("PASS: AgentState model (11 states, typed, no arbitrary strings)")
    }
}
