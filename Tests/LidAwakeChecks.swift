import Foundation

final class FakeGuardSystem: PowerGuardSystem {
    var disabled = false
    var safe = true
    var failOn: Bool?
    var mutations: [Bool] = []
    func sleepDisabled() throws -> Bool { disabled }
    func setSleepDisabled(_ value: Bool) throws {
        mutations.append(value)
        if failOn == value { throw PowerGuardFailure("simulated failure") }
        disabled = value
    }
    func safeToRun() -> Bool { safe }
}
@main struct LidAwakeChecks {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let system = FakeGuardSystem(), now = Date()
        let core = PowerGuardCore(directory: root, system: system)
        try core.start(seconds: 60, now: now)
        precondition(system.disabled)
        let active = try core.status(now: now)
        precondition(active.active && active.verified)
        do { try core.start(seconds: 60); preconditionFailure() } catch {}
        system.disabled = false
        do { try core.extend(seconds: 30, now: now); preconditionFailure("Lost protection cannot be prolonged") } catch {}
        let interrupted = try core.status(now: now)
        precondition(!interrupted.active && !interrupted.verified && interrupted.needsRecovery,
                     "A journal alone must never claim protection if the system setting was removed")
        system.disabled = true
        try core.extend(seconds: 30, now: now)
        let extended = try core.load()!
        precondition(extended.endsAt! > now.addingTimeInterval(89))
        try core.recover(now: now.addingTimeInterval(91))
        precondition(!system.disabled)
        let empty = try core.load(); precondition(empty == nil)
        try core.start(seconds: nil, now: now)
        let unlimited = try core.status(now: now.addingTimeInterval(864000))
        precondition(unlimited.active && unlimited.endsAt == nil)
        try core.recover(now: now.addingTimeInterval(864000)); precondition(system.disabled)
        system.safe = false; try core.recover(); precondition(!system.disabled)
        system.safe = true
        system.disabled = true
        do { try core.start(seconds: 60); preconditionFailure() } catch {}
        precondition(system.disabled, "Another owner's global setting must survive")
        system.disabled = false
        for seconds in [Double.nan, Double.infinity, -1, 0, 86401] {
            do { try core.start(seconds: seconds); preconditionFailure() } catch {}
        }
        system.failOn = true
        do { try core.start(seconds: 60); preconditionFailure() } catch {}
        precondition(!system.disabled)
        let rolledBack = try core.load(); precondition(rolledBack == nil)
        system.failOn = nil
        try core.start(seconds: 60)
        system.failOn = false
        do { try core.end(); preconditionFailure() } catch {}
        let failedRestore = try core.load()
        precondition(failedRestore?.phase == .restoring && system.disabled, "Failure must retain the durable recovery journal")
        system.failOn = nil; try core.recover(); precondition(!system.disabled)
        // If macOS already restored sleep, no privileged write should be necessary.
        try core.start(seconds: 60)
        system.disabled = false
        system.failOn = false
        try core.recover()
        let cleared = try core.load()
        precondition(cleared == nil && !system.disabled)
        system.failOn = nil
        try core.start(seconds: 60)
        system.safe = false
        do { try core.extend(seconds: 30); preconditionFailure("Unsafe power cannot be prolonged") } catch {}
        try core.recover()
        precondition(!system.disabled)
        system.safe = true
        try core.save(PowerGuardState(version: 1, endsAt: now.addingTimeInterval(60), phase: .arming, originalSleepDisabled: false))
        system.disabled = true; try core.recover(); precondition(!system.disabled)
        print("PASS: native power journal, expiry, unlimited sessions, battery/heat stop, rollback, restoration retry and external state preservation")
    }
}
