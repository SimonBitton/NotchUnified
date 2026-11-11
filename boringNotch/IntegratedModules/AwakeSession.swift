import AppKit
import Combine
import IOKit.pwr_mgt
import IOKit.ps

protocol PowerAssertionBackend {
    func create(display: Bool) throws -> IOPMAssertionID
    func release(_ id: IOPMAssertionID)
}
struct NativePowerAssertions: PowerAssertionBackend {
    struct Failure: LocalizedError {
        let status: IOReturn
        var errorDescription: String? { "macOS a refusé l’anti-veille (\(status))." }
    }
    func create(display: Bool) throws -> IOPMAssertionID {
        var id = IOPMAssertionID(0)
        let type = display ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        let status = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Notch Unified — session anti-veille" as CFString, &id)
        guard status == kIOReturnSuccess else { throw Failure(status: status) }
        return id
    }
    func release(_ id: IOPMAssertionID) { IOPMAssertionRelease(id) }
}

@MainActor
final class AwakeSession: ObservableObject {
    static let shared = AwakeSession()
    @Published private(set) var active = false
    @Published private(set) var endDate: Date?
    @Published private(set) var error: String?
    @Published private(set) var automatic = false
    @Published var keepDisplayAwake = true { didSet { settings?.set(keepDisplayAwake, forKey: "unified.awake.display") } }
    @Published var requireAC = false { didSet { settings?.set(requireAC, forKey: "unified.awake.requireAC") } }
    @Published var minimumBattery = 10.0 { didSet { settings?.set(minimumBattery, forKey: "unified.awake.minimumBattery") } }
    @Published var triggerAC = false { didSet { settings?.set(triggerAC, forKey: "unified.awake.triggerAC") } }
    @Published var triggerApplicationID = "" { didSet { settings?.set(triggerApplicationID, forKey: "unified.awake.application") } }
    @Published private(set) var suppressed = false
    private let powerAllowed: (() -> Bool)?
    private var settings: UserDefaults?
    private let backend: PowerAssertionBackend
    private var assertions: [IOPMAssertionID] = []
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var previousTrigger = false

    init(backend: PowerAssertionBackend = NativePowerAssertions(), monitor: Bool = true, powerAllowed: (() -> Bool)? = nil) {
        self.backend = backend
        self.powerAllowed = powerAllowed
        if monitor {
            settings = .standard
            keepDisplayAwake = settings?.object(forKey: "unified.awake.display") as? Bool ?? true
            requireAC = settings?.bool(forKey: "unified.awake.requireAC") ?? false
            minimumBattery = settings?.object(forKey: "unified.awake.minimumBattery") as? Double ?? 10
            triggerAC = settings?.bool(forKey: "unified.awake.triggerAC") ?? false
            triggerApplicationID = settings?.string(forKey: "unified.awake.application") ?? ""
        }
        if monitor {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.stop() }
            })
        }
    }
    /// Create all assertions first. Roll back a partial failure before publishing active state.
    func start(minutes: Double? = nil, automatic: Bool = false, now: Date = Date()) {
        releaseAssertions()
        error = nil
        guard canRun() else { error = "Session bloquée par les règles d’alimentation."; return }
        var created: [IOPMAssertionID] = []
        do {
            created.append(try backend.create(display: false))
            if keepDisplayAwake { created.append(try backend.create(display: true)) }
            assertions = created
            active = true
            self.automatic = automatic
            endDate = minutes.map { now.addingTimeInterval(max(0, $0) * 60) }
            suppressed = false
        } catch {
            created.forEach(backend.release)
            self.error = error.localizedDescription
        }
    }
    func stop() {
        releaseAssertions()
        suppressed = true
    }
    private func releaseAssertions() {
        assertions.forEach(backend.release)
        assertions = []
        active = false
        automatic = false
        endDate = nil
    }
    func tick(now: Date = Date()) {
        if active, let endDate, now >= endDate { stop() }
        if active, !canRun() { stop() }
        let trigger = (triggerAC && onAC) || (!triggerApplicationID.isEmpty && NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == triggerApplicationID })
        reconcileTrigger(trigger, now: now)
    }
    func reconcileTrigger(_ trigger: Bool, now: Date = Date()) {
        if !trigger { suppressed = false }
        if trigger && !previousTrigger && !active && !suppressed { start(automatic: true, now: now) }
        if !trigger && automatic { releaseAssertions() }
        previousTrigger = trigger
    }
    var onAC: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return type as String == kIOPSACPowerValue
    }
    private func canRun() -> Bool {
        if let powerAllowed { return powerAllowed() }
        if requireAC && !onAC { return false }
        if !onAC, let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for item in list {
                guard let data = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                      let current = data[kIOPSCurrentCapacityKey] as? Double,
                      let max = data[kIOPSMaxCapacityKey] as? Double, max > 0 else { continue }
                if current / max * 100 <= minimumBattery { return false }
            }
        }
        return true
    }
}
