import Foundation

@main
struct AIEventChecks {
    static func main() throws {
        func event(_ session: String, state: AIEvent.State = .attention, request: String? = nil) -> AIEvent {
            AIEvent(id: UUID().uuidString, provider: .codex, session: session, state: state, title: "Autorisation",
                    message: "", createdAt: Date(), source: "terminal", request: request)
        }
        var state = AIRequestReducer()
        let first = event("a", request: "Bash")
        precondition(state.apply(first))
        precondition(!state.apply(first), "Duplicate must not pop again")
        precondition(state.apply(event("b")))
        _ = state.apply(event("a", state: .resolved, request: "Read"))
        precondition(state.pending.count == 2, "Parallel tool completion must not clear approval")
        _ = state.apply(event("a", state: .resolved, request: "Bash"))
        precondition(state.pending.count == 1 && state.pending[0].session == "b")
        _ = state.apply(event("b", state: .heartbeat))
        precondition(state.pending.count == 1)
        _ = state.apply(event("b", state: .resolved))
        precondition(state.pending.isEmpty)
        var link = first
        for unsafeURL in ["file:///etc/passwd", "javascript:alert(1)", "https://evil.test/", "https://chatgpt.com.evil.test/", "https://user:pw@chatgpt.com/"] {
            link.url = unsafeURL; precondition(link.safeURL == nil)
        }
        link.url = "https://chatgpt.com/c/123?secret=hidden#fragment"
        precondition(link.safeURL?.absoluteString == "https://chatgpt.com/c/123")
        var expired = first; expired.createdAt = Date().addingTimeInterval(-90000)
        do { _ = try AIEvent.decode(JSONEncoder().encode(expired)); fatalError("Expired event accepted") } catch { }
        var future = first; future.createdAt = Date().addingTimeInterval(3600)
        do { _ = try AIEvent.decode(JSONEncoder().encode(future)); fatalError("Future event accepted") } catch { }
        _ = state.apply(first); state.expire(now: Date().addingTimeInterval(90000))
        precondition(state.pending.isEmpty)
        print("AI reducer: session isolation, duplicate suppression, lifecycle, URL validation and expiration passed")
    }
}
