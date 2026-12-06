import AppKit
import Combine
import IOKit.pwr_mgt
import IOKit.ps
import os.log

private let awakeLog = OSLog(subsystem: "com.simonbitton.notchunified", category: "AwakeSession")

protocol PowerAssertionBackend {
    func create(display: Bool) throws -> IOPMAssertionID
    func release(_ id: IOPMAssertionID)
    func isValid(_ id: IOPMAssertionID) -> Bool
}
extension PowerAssertionBackend {
    func isValid(_ id: IOPMAssertionID) -> Bool { true }
}
struct NativePowerAssertions: PowerAssertionBackend {
    func isValid(_ id: IOPMAssertionID) -> Bool { IOPMAssertionCopyProperties(id) != nil }
    struct Failure: LocalizedError {
        let status: IOReturn
        var errorDescription: String? { "macOS a refusé l'anti-veille (\(status))." }
    }
    func create(display: Bool) throws -> IOPMAssertionID {
        var id = IOPMAssertionID(0)
        let type = display ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        let status = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Notch Unified — session anti-veille" as CFString, &id)
        guard status == kIOReturnSuccess else {
            os_log(.error, log: awakeLog, "IOPMAssertionCreateWithName failed: %{public}d", status)
            throw Failure(status: status)
        }
        os_log(.info, log: awakeLog, "Created assertion: display=%{public}d id=%{public}d", display ? 1 : 0, id)
        return id
    }
    func release(_ id: IOPMAssertionID) {
        IOPMAssertionRelease(id)
        os_log(.info, log: awakeLog, "Released assertion id=%{public}d", id)
    }
}

@MainActor
final class AwakeSession: ObservableObject {
    static let shared = AwakeSession()
    @Published private(set) var active = false
    @Published private(set) var endDate: Date?
    @Published private(set) var error: String?
    @Published private(set) var automatic = false
    @Published private(set) var lastStopReason: String?
    @Published private(set) var startedAt: Date?
    @Published var keepDisplayAwake = false { didSet { settings?.set(keepDisplayAwake, forKey: "unified.awake.display"); updateDisplayAssertion() } }
    @Published var requireAC = false { didSet { settings?.set(requireAC, forKey: "unified.awake.requireAC"); tick() } }
    @Published var minimumBattery = 5.0 { didSet { settings?.set(minimumBattery, forKey: "unified.awake.minimumBattery"); tick() } }
    @Published var triggerAC = false { didSet { settings?.set(triggerAC, forKey: "unified.awake.triggerAC"); tick() } }
    @Published var triggerApplicationID = "" { didSet { settings?.set(triggerApplicationID, forKey: "unified.awake.application"); tick() } }
    @Published private(set) var suppressed = false
    private let powerAllowed: (() -> Bool)?
    private var settings: UserDefaults?
    private let backend: PowerAssertionBackend
    private var assertions: [IOPMAssertionID] = []
    private let monitoring: Bool
    private var timer: Timer?
    private var deadlineTimer: Timer?
    private var powerSource: CFRunLoopSource?
    private var observers: [NSObjectProtocol] = []
    var agentActivity = false { didSet { if agentActivity != oldValue { tick() } } }

    init(backend: PowerAssertionBackend = NativePowerAssertions(), monitor: Bool = true, powerAllowed: (() -> Bool)? = nil) {
        self.monitoring = monitor
        self.backend = backend
        self.powerAllowed = powerAllowed
        if monitor {
            settings = .standard
            keepDisplayAwake = settings?.object(forKey: "unified.awake.display") as? Bool ?? false
            requireAC = settings?.bool(forKey: "unified.awake.requireAC") ?? false
            let savedBattery = settings?.object(forKey: "unified.awake.minimumBattery") as? Double ?? 5.0
            minimumBattery = savedBattery.isFinite ? min(100, max(0, savedBattery)) : 5.0
            triggerAC = settings?.bool(forKey: "unified.awake.triggerAC") ?? false
            triggerApplicationID = settings?.string(forKey: "unified.awake.application") ?? ""
        }
        if monitor {
            powerSource = IOPSNotificationCreateRunLoopSource({ context in
                guard let context else { return }
                let owner = Unmanaged<AwakeSession>.fromOpaque(context).takeUnretainedValue()
                Task { @MainActor in owner.tick() }
            }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
            if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes) }
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.stop(reason: "Session arrêtée par la mise en veille de macOS.") }
            })
            for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
                observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in self?.tick() }
                })
            }
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            })
            tick()
            os_log(.info, log: awakeLog, "AwakeSession initialized")
        }
    }
    /// Create all assertions first. Roll back a partial failure before publishing active state.
    func start(minutes: Double? = nil, automatic: Bool = false, now: Date = Date()) {
        error = nil
        guard minutes == nil || (minutes!.isFinite && minutes! > 0 && minutes! <= 525600) else {
            error = "Choisissez une durée positive, inférieure à un an."
            return
        }
        guard canRun() else {
            let msg = "Session bloquée : secteur=\(onAC ? "oui" : "non"), batterie=\(batteryPercent())%, thermique=\(ProcessInfo.processInfo.thermalState.rawValue), requireAC=\(requireAC)"
            os_log(.error, log: awakeLog, "%{public}s", msg)
            error = "Session bloquée par les règles d'alimentation : vérifiez le secteur, le seuil batterie ou l'état thermique."
            return
        }
        var created: [IOPMAssertionID] = []
        do {
            let systemID = try backend.create(display: false)
            created.append(systemID)
            if keepDisplayAwake {
                let displayID = try backend.create(display: true)
                created.append(displayID)
            }
            releaseAssertions()
            assertions = created
            active = true
            startedAt = now
            lastStopReason = nil
            self.automatic = automatic
            endDate = minutes.map { now.addingTimeInterval(max(0, $0) * 60) }
            suppressed = false
            scheduleDeadline()
            if monitoring {
                let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
                self.timer = timer; RunLoop.main.add(timer, forMode: .common)
            }
            os_log(.info, log: awakeLog, "Session started: minutes=%{public}f automatic=%{public}d assertions=%{public}d", minutes ?? -1, automatic ? 1 : 0, assertions.count)
        } catch {
            created.forEach(backend.release)
            self.error = error.localizedDescription
            os_log(.error, log: awakeLog, "Session start failed: %{public}s", error.localizedDescription)
        }
    }
    func extend(minutes: Double, now: Date = Date()) {
        guard active, minutes.isFinite, minutes > 0 else { return }
        if let end = endDate {
            guard end > now else { stop(); return }
            guard end.addingTimeInterval(minutes * 60).timeIntervalSince(now) <= 525600 * 60 else { return }
            endDate = end.addingTimeInterval(minutes * 60)
            scheduleDeadline()
        }
    }
    /// Update display protection without restarting the session or moving its deadline.
    private func updateDisplayAssertion() {
        guard active else { return }
        if keepDisplayAwake && assertions.count == 1 {
            do {
                assertions.append(try backend.create(display: true))
                error = nil
            } catch {
                keepDisplayAwake = false
                self.error = error.localizedDescription
            }
        } else if !keepDisplayAwake && assertions.count > 1 {
            backend.release(assertions.removeLast())
        }
    }
    private func scheduleDeadline() {
        deadlineTimer?.invalidate()
        guard let endDate else { deadlineTimer = nil; return }
        let timer = Timer(fire: endDate, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        deadlineTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    func stop(reason: String? = nil) {
        os_log(.info, log: awakeLog, "Session stopped by user")
        releaseAssertions()
        suppressed = true
        lastStopReason = reason
        if reason == nil { error = nil }
    }
    private func releaseAssertions() {
        timer?.invalidate(); timer = nil
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        startedAt = nil
        assertions.forEach(backend.release)
        assertions = []
        active = false
        automatic = false
        endDate = nil
    }
    func tick(now: Date = Date()) {
        if active, let endDate, now >= endDate {
            os_log(.info, log: awakeLog, "Session expired")
            stop(reason: "Durée écoulée.")
        }
        if active, !assertions.allSatisfy(backend.isValid) {
            stop(reason: "macOS a supprimé une assertion anti-veille. Relancez la session.")
            error = lastStopReason
        }
        if active, !canRun() {
            os_log(.info, log: awakeLog, "Session stopped: canRun() returned false")
            stop(reason: "Session arrêtée : secteur requis, seuil batterie ou température critique.")
        }
        let trigger = agentActivity || (triggerAC && onAC) || (!triggerApplicationID.isEmpty && NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == triggerApplicationID })
        reconcileTrigger(trigger, now: now)
    }
    func reconcileTrigger(_ trigger: Bool, now: Date = Date()) {
        if !trigger { suppressed = false }
        if trigger && !active && !suppressed { start(automatic: true, now: now) }
        if !trigger && automatic { releaseAssertions() }
    }
    var onAC: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return type as String == kIOPSACPowerValue
    }
    private func batteryPercent() -> Double {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return 100 }
        for item in list {
            guard let data = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  let current = data[kIOPSCurrentCapacityKey] as? Double,
                  let max = data[kIOPSMaxCapacityKey] as? Double, max > 0 else { continue }
            return current / max * 100
        }
        return 100
    }
    private func canRun() -> Bool {
        if let powerAllowed { return powerAllowed() }
        if ProcessInfo.processInfo.thermalState == .critical { return false }
        if requireAC && !onAC { return false }
        if !onAC {
            let pct = batteryPercent()
            if pct <= minimumBattery { return false }
        }
        return true
    }
}