import AppKit
import Foundation
import IOKit.ps

/// Publishes complete snapshots so source changes cannot mix old and new estimates.
class BatteryActivityManager {
    static let shared = BatteryActivityManager()

    private var batterySource: CFRunLoopSource?
    private var refreshTimer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var observers: [Int: (BatteryEvent) -> Void] = [:]
    private var nextObserverID = 0
    private var previousBatteryInfo: BatteryInfo?

    enum BatteryEvent {
        case updated(BatteryInfo)
    }

    private init() {
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let manager = Unmanaged<BatteryActivityManager>.fromOpaque(context).takeUnretainedValue()
            manager.refresh()
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue() {
            batterySource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        // IOKit also notifies changes; polling keeps estimates fresh between level changes.
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(refresh),
            name: NSNotification.Name.NSProcessInfoPowerStateDidChange, object: nil
        )
    }

    @objc private func refresh() {
        let info = readBatteryInfo()
        guard info != previousBatteryInfo else { return }
        previousBatteryInfo = info
        for observer in Array(observers.values) { observer(.updated(info)) }
    }

    func initializeBatteryInfo() -> BatteryInfo {
        let info = readBatteryInfo()
        previousBatteryInfo = info
        return info
    }

    private func readBatteryInfo() -> BatteryInfo {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return BatteryInfo() }

        // External UPS devices must not replace the Mac's internal battery.
        let descriptions = sources.compactMap {
            IOPSGetPowerSourceDescription(snapshot, $0)?.takeUnretainedValue() as? [String: Any]
        }
        guard let description = descriptions.first(where: {
            $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
        }),
        let current = description[kIOPSCurrentCapacityKey] as? NSNumber,
        let maximum = description[kIOPSMaxCapacityKey] as? NSNumber,
        maximum.floatValue > 0,
        let source = description[kIOPSPowerSourceStateKey] as? String,
        let charging = description[kIOPSIsChargingKey] as? Bool
        else { return BatteryInfo() }

        let pluggedIn = source == kIOPSACPowerValue
        let percentage = min(100, max(0, current.floatValue / maximum.floatValue * 100))
        let toFull = pluggedIn && charging
            ? BatteryTimeEstimate.validMinutes((description[kIOPSTimeToFullChargeKey] as? NSNumber)?.intValue)
            : nil
        var remaining: Int?
        if !pluggedIn && !charging {
            remaining = BatteryTimeEstimate.validMinutes((description[kIOPSTimeToEmptyKey] as? NSNumber)?.intValue)
                ?? BatteryTimeEstimate.minutes(fromSeconds: IOPSGetTimeRemainingEstimate())
        }
        return BatteryInfo(isAvailable: true, isPluggedIn: pluggedIn, isCharging: charging,
                           currentCapacity: percentage, maxCapacity: 100,
                           isInLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                           timeToFullCharge: toFull, timeRemaining: remaining)
    }

    @discardableResult
    func addObserver(_ observer: @escaping (BatteryEvent) -> Void) -> Int {
        let id = nextObserverID
        nextObserverID += 1
        observers[id] = observer
        return id
    }

    func removeObserver(byId id: Int) { observers.removeValue(forKey: id) }

    deinit {
        refreshTimer?.invalidate()
        if let source = batterySource { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        NotificationCenter.default.removeObserver(self)
    }
}

struct BatteryInfo: Equatable {
    var isAvailable = false
    var isPluggedIn = false
    var isCharging = false
    var currentCapacity: Float = 0
    var maxCapacity: Float = 0
    var isInLowPowerMode = false
    var timeToFullCharge: Int?
    var timeRemaining: Int?
}
