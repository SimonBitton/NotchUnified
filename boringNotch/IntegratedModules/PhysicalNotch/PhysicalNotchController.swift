import AppKit
import Combine
import Defaults
import SwiftUI

enum PhysicalNotchSensitivity: String, Defaults.Serializable {
    case gentle, standard, firm

    var threshold: Double {
        switch self {
        case .gentle: 0.7
        case .standard: 1.1
        case .firm: 2.0
        }
    }
}

/// Routes a validated physical touch into the existing notch state. Only the
/// detector's accepted gesture and availability status cross to the main actor.
@MainActor
final class PhysicalNotchController: ObservableObject {
    static let shared = PhysicalNotchController()

    @Published private(set) var status: LocalizedStringKey = "Physical touch is off."

    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var preference: AnyCancellable?
    private var target: (() -> BoringViewModel?)?
    private var generation: UInt64 = 0
    private var enabled = false
    private var configuredSensitivity: PhysicalNotchSensitivity?
    private var asleep = false
    private var displayAsleep = false
    private var sessionInactive = false
    private var locked = false
    private let sentientBundleID = "jesai.Sentient-OS-macOS"

    private lazy var sensor = PhysicalTapSensor(onTap: { [weak self] time, generation in
        Task { @MainActor in self?.deliver(time: time, generation: generation) }
    }, onStatus: { [weak self] status, generation in
        Task { @MainActor in
            guard let self, self.enabled, self.generation == generation else { return }
            switch status {
            case .starting: self.status = "Checking the MacBook sensors…"
            case .ready: self.status = "Touch just to the left of the camera, then lift your finger."
            case .settling: self.status = "Waiting for the display to settle…"
            case .unavailable: self.status = "The required sensors aren’t available."
            case .stalled: self.status = "Sensor readings paused. Retrying…"
            case .stopped: break
            }
        }
    })

    func start(target: @escaping () -> BoringViewModel?) {
        guard self.target == nil else { return }
        self.target = target
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification) { $0.asleep = true }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.asleep = false }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.displayAsleep = true }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.displayAsleep = false }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.sessionInactive = true }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.sessionInactive = false }
        observe(workspace, NSWorkspace.didLaunchApplicationNotification)
        observe(workspace, NSWorkspace.didTerminateApplicationNotification)
        observe(.default, NSApplication.didChangeScreenParametersNotification)
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.locked = true }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.locked = false }
        preference = Defaults.publisher(.physicalNotchTouch, options: [])
            .map { _ in () }
            .merge(with: Defaults.publisher(.physicalNotchSensitivity, options: []).map { _ in () })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        refresh()
    }

    func stop() {
        target = nil
        preference = nil
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        setEnabled(false)
        if configuredSensitivity != nil { sensor.drainForTermination() }
    }

    func refresh() {
        if let reason = pauseReason {
            setEnabled(false)
            status = reason
        } else if !enabled || configuredSensitivity != Defaults[.physicalNotchSensitivity] {
            status = "Checking the MacBook sensors…"
            setEnabled(true)
        }
    }

    private var pauseReason: LocalizedStringKey? {
        guard Defaults[.physicalNotchTouch] else { return "Physical touch is off." }
        let screenLocked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
        if asleep || displayAsleep || sessionInactive || locked || screenLocked {
            return "Physical touch pauses while the display sleeps or the session is locked."
        }
        if !NSRunningApplication.runningApplications(withBundleIdentifier: sentientBundleID).isEmpty {
            return "Quit Sentient OS to let Notch use the sensors."
        }
        if target?() == nil { return "Show Notch on the built-in MacBook display to use physical touch." }
        return nil
    }

    private func setEnabled(_ value: Bool) {
        let sensitivity = Defaults[.physicalNotchSensitivity]
        guard value != enabled || (value && configuredSensitivity != sensitivity) else { return }
        enabled = value
        configuredSensitivity = sensitivity
        generation &+= 1
        sensor.configure(enabled: value, sensitivity: sensitivity.threshold, generation: generation)
    }

    private func deliver(time: Double, generation: UInt64) {
        let age = PhysicalTapClock.now - time
        guard enabled, self.generation == generation, (0..<0.4).contains(age),
              pauseReason == nil, sensor.acceptsDelivery(at: time, generation: generation),
              let model = target?(), !BoringViewCoordinator.shared.firstLaunch,
              !SharingStateManager.shared.preventNotchClose, !model.anyDropZoneTargeting,
              !model.isBatteryPopoverActive else { return }
        withAnimation {
            if model.notchState == .open { model.close() }
            else { model.open() }
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         update: @escaping @MainActor @Sendable (PhysicalNotchController) -> Void = { _ in }) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                update(self)
                self.refresh()
            }
        }
        observers.append((center, token))
    }
}
