import Foundation

@main struct TimeToolsChecks {
    @MainActor static func main() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 12, minute: 0))!
        let later = calendar.date(byAdding: .hour, value: 1, to: now)!
        let next = TimeTools.nextAlarm(time: later, now: now, calendar: calendar)!
        precondition(calendar.isDate(next, inSameDayAs: now))
        let tomorrow = TimeTools.nextAlarm(time: now, now: later, calendar: calendar)!
        precondition(calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: tomorrow)).day == 1)
        let tools = TimeTools()
        tools.resumeStopwatch()
        try await Task.sleep(for: .milliseconds(40))
        precondition(tools.elapsed > 0)
        tools.pauseStopwatch(); let paused = tools.elapsed
        try await Task.sleep(for: .milliseconds(30))
        precondition(tools.elapsed == paused)
        tools.resetStopwatch(); precondition(tools.elapsed == 0 && tools.stopwatchStart == nil)
        tools.scheduleAlarm(time: Date().addingTimeInterval(120))
        precondition(tools.alarmDate != nil && tools.alarmDate! > Date())
        tools.cancelAlarm(); precondition(tools.alarmDate == nil)
        tools.shutdown()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("apps.json")
        let id = AgentApplicationRegistry.providerID(bundleID: "test.agent")
        let app = AgentApplication(id: id, name: "Application test", bundleID: "test.agent", path: "/Applications/Test.app")
        try AgentApplicationRegistry.save([app], to: file)
        precondition(AgentApplicationRegistry.load(from: file) == [app])
        let invalid = AgentApplication(id: "codex", name: "Faux", bundleID: "test.agent", path: "/Applications/Test.app")
        try JSONEncoder().encode([invalid]).write(to: file)
        precondition(AgentApplicationRegistry.load(from: file).isEmpty)
        try OpenCodeHooks.connect(home: directory, helper: "/usr/bin/true")
        let plugin = directory.appendingPathComponent(".config/opencode/plugins/notch-unified.js")
        let first = try Data(contentsOf: plugin)
        try OpenCodeHooks.connect(home: directory, helper: "/usr/bin/true")
        let reread = try Data(contentsOf: plugin)
        precondition(reread == first)
        try OpenCodeHooks.disconnect(home: directory)
        precondition(!FileManager.default.fileExists(atPath: plugin.path))
        try OpenCodeHooks.connect(home: directory, helper: "/usr/bin/true")
        try Data("// unrelated plugin".utf8).write(to: plugin)
        do { try OpenCodeHooks.connect(home: directory, helper: "/usr/bin/true"); preconditionFailure("Must preserve a foreign plugin") }
        catch { let preserved = try String(contentsOf: plugin, encoding: .utf8); precondition(preserved == "// unrelated plugin") }
        print("PASS: stopwatch pause/reset, next-day alarm, cancellation, application registry and additive OpenCode plugin")
    }
}
