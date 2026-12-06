import AppKit
import IOKit.pwr_mgt

final class FakeAssertions: PowerAssertionBackend {
    var created: [IOPMAssertionID] = []
    var released: [IOPMAssertionID] = []
    var valid = true
    func isValid(_ id: IOPMAssertionID) -> Bool { valid }
    var failAt: Int?
    func create(display: Bool) throws -> IOPMAssertionID {
        if failAt == created.count { throw NativePowerAssertions.Failure(status: kIOReturnError) }
        let id = IOPMAssertionID(created.count + 1)
        created.append(id)
        return id
    }
    func release(_ id: IOPMAssertionID) { released.append(id) }
}
@main struct AwakeSessionChecks {
    @MainActor static func main() async throws {
        let now = Date(timeIntervalSince1970: 100)
        let backend = FakeAssertions()
        let session = AwakeSession(backend: backend, monitor: false, powerAllowed: { true })
        session.keepDisplayAwake = true
        session.start(minutes: 1, now: now)
        precondition(session.active && backend.created.count == 2)
        session.tick(now: now.addingTimeInterval(59))
        precondition(session.active)
        session.tick(now: now.addingTimeInterval(60))
        precondition(!session.active && backend.released.count == 2)
        session.stop(); precondition(backend.released.count == 2)
        session.keepDisplayAwake = false
        session.start(now: now)
        precondition(session.endDate == nil && backend.created.count == 3)
        session.start(now: now)
        precondition(backend.released.count == 3 && backend.created.count == 4)
        session.stop()
        let failedBackend = FakeAssertions(); failedBackend.failAt = 1
        let failed = AwakeSession(backend: failedBackend, monitor: false, powerAllowed: { true })
        failed.keepDisplayAwake = true
        failed.start(); precondition(!failed.active && failed.error != nil && failedBackend.released == [1])
        var allowed = true
        let policyBackend = FakeAssertions()
        let policy = AwakeSession(backend: policyBackend, monitor: false, powerAllowed: { allowed })
        policy.keepDisplayAwake = true
        policy.start(); allowed = false; policy.tick()
        precondition(!policy.active && policyBackend.released.count == 2)
        policy.start(); precondition(!policy.active && policy.error != nil && policyBackend.created.count == 2)
        let triggerBackend = FakeAssertions()
        let trigger = AwakeSession(backend: triggerBackend, monitor: false, powerAllowed: { true })
        trigger.reconcileTrigger(true); precondition(trigger.active && trigger.automatic)
        trigger.stop(); trigger.reconcileTrigger(true); precondition(!trigger.active)
        trigger.reconcileTrigger(false); trigger.reconcileTrigger(true); precondition(trigger.active)
        trigger.reconcileTrigger(false); precondition(!trigger.active)
        let openLidBackend = FakeAssertions()
        let openLid = AwakeSession(backend: openLidBackend, monitor: false, powerAllowed: { true })
        precondition(!openLid.keepDisplayAwake)
        openLid.start(minutes: 15, now: now)
        precondition(openLid.active && openLidBackend.created.count == 1)
        openLid.extend(minutes: 15, now: now)
        precondition(openLid.endDate == now.addingTimeInterval(1800))
        openLid.tick(now: now.addingTimeInterval(1800))
        precondition(!openLid.active && openLidBackend.released.count == 1)
        let recoverBackend = FakeAssertions()
        let recover = AwakeSession(backend: recoverBackend, monitor: false, powerAllowed: { true })
        recover.start(minutes: 10, now: now)
        recover.start(minutes: .nan, now: now)
        precondition(recover.active && recover.error != nil)
        recoverBackend.failAt = recoverBackend.created.count
        recover.start(minutes: 2, now: now)
        precondition(recover.active && recover.endDate == now.addingTimeInterval(600), "Failed replacement must preserve session")
        recoverBackend.valid = false
        recover.tick(now: now)
        precondition(!recover.active && recover.error != nil && recover.lastStopReason != nil)
        recover.stop()
        precondition(recover.error == nil)
        let agentBackend = FakeAssertions()
        let agent = AwakeSession(backend: agentBackend, monitor: false, powerAllowed: { true })
        agent.agentActivity = true; precondition(agent.active && agent.automatic)
        agent.agentActivity = false; precondition(!agent.active)
        agent.start(); agent.agentActivity = true; agent.agentActivity = false
        precondition(agent.active && !agent.automatic, "Agent idle must not end a manual session")
        agent.stop()
        let displayBackend = FakeAssertions()
        let display = AwakeSession(backend: displayBackend, monitor: false, powerAllowed: { true })
        display.start(minutes: 10, now: now)
        display.keepDisplayAwake = true
        precondition(display.active && displayBackend.created.count == 2)
        precondition(display.endDate == now.addingTimeInterval(600) && display.startedAt == now)
        display.keepDisplayAwake = false
        precondition(display.active && displayBackend.released == [2])
        displayBackend.failAt = 2
        display.keepDisplayAwake = true
        precondition(!display.keepDisplayAwake && display.active && display.error != nil)
        precondition(display.endDate == now.addingTimeInterval(600))
        display.stop()
        precondition(displayBackend.released == [2, 1])
        // Verify that native macOS actually owns an assertion while active and removes it on stop.
        let native = NativePowerAssertions()
        let id = try native.create(display: false)
        precondition(IOPMAssertionCopyProperties(id) != nil)
        native.release(id)
        precondition(IOPMAssertionCopyProperties(id) == nil)
        let liveDeadline = AwakeSession(monitor: false, powerAllowed: { true })
        liveDeadline.keepDisplayAwake = true
        liveDeadline.start(minutes: 0.002)
        precondition(liveDeadline.active)
        try await Task.sleep(for: .milliseconds(350))
        precondition(!liveDeadline.active && liveDeadline.lastStopReason == "Durée écoulée.")
        print("PASS: duration, indefinite, replacement, idempotent stop, rollback, battery policy, trigger suppression, native assertion lifecycle")
    }
}
