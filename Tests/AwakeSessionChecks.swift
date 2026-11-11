import AppKit
import IOKit.pwr_mgt

final class FakeAssertions: PowerAssertionBackend {
    var created: [IOPMAssertionID] = []
    var released: [IOPMAssertionID] = []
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
    @MainActor static func main() throws {
        let now = Date(timeIntervalSince1970: 100)
        let backend = FakeAssertions()
        let session = AwakeSession(backend: backend, monitor: false, powerAllowed: { true })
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
        failed.start(); precondition(!failed.active && failed.error != nil && failedBackend.released == [1])
        var allowed = true
        let policyBackend = FakeAssertions()
        let policy = AwakeSession(backend: policyBackend, monitor: false, powerAllowed: { allowed })
        policy.start(); allowed = false; policy.tick()
        precondition(!policy.active && policyBackend.released.count == 2)
        policy.start(); precondition(!policy.active && policy.error != nil && policyBackend.created.count == 2)
        let triggerBackend = FakeAssertions()
        let trigger = AwakeSession(backend: triggerBackend, monitor: false, powerAllowed: { true })
        trigger.reconcileTrigger(true); precondition(trigger.active && trigger.automatic)
        trigger.stop(); trigger.reconcileTrigger(true); precondition(!trigger.active)
        trigger.reconcileTrigger(false); trigger.reconcileTrigger(true); precondition(trigger.active)
        trigger.reconcileTrigger(false); precondition(!trigger.active)
        // Verify that native macOS actually owns an assertion while active and removes it on stop.
        let native = NativePowerAssertions()
        let id = try native.create(display: false)
        precondition(IOPMAssertionCopyProperties(id) != nil)
        native.release(id)
        precondition(IOPMAssertionCopyProperties(id) == nil)
        print("PASS: duration, indefinite, replacement, idempotent stop, rollback, battery policy, trigger suppression, native assertion lifecycle")
    }
}
