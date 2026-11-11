import Cocoa
import Foundation
import SwiftUI

class BatteryStatusViewModel: ObservableObject {
    @Published private(set) var levelBattery: Float = 0
    @Published private(set) var maxCapacity: Float = 0
    @Published private(set) var isPluggedIn = false
    @Published private(set) var isCharging = false
    @Published private(set) var isInLowPowerMode = false
    @Published private(set) var isBatteryAvailable = false
    @Published private(set) var timeToFullCharge: Int?
    @Published private(set) var timeRemaining: Int?
    @Published private(set) var statusText = ""

    var timeEstimate: BatteryTimeEstimate {
        .resolve(available: isBatteryAvailable, pluggedIn: isPluggedIn, charging: isCharging,
                 percentage: levelBattery, minutesToEmpty: timeRemaining, minutesToFull: timeToFullCharge)
    }

    private let managerBattery = BatteryActivityManager.shared
    private var managerBatteryId: Int?
    private var previousInfo: BatteryInfo?
    static let shared = BatteryStatusViewModel()

    private init() {
        update(managerBattery.initializeBatteryInfo())
        managerBatteryId = managerBattery.addObserver { [weak self] event in
            if case .updated(let info) = event { self?.update(info) }
        }
    }

    private func update(_ info: BatteryInfo) {
        let changed: Bool
        if let previousInfo, previousInfo.isAvailable, info.isAvailable {
            changed = previousInfo.isPluggedIn != info.isPluggedIn
                || previousInfo.isCharging != info.isCharging
                || previousInfo.isInLowPowerMode != info.isInLowPowerMode
        } else { changed = false }
        previousInfo = info
        withAnimation {
            levelBattery = info.currentCapacity
            maxCapacity = info.maxCapacity
            isPluggedIn = info.isPluggedIn
            isCharging = info.isCharging
            isInLowPowerMode = info.isInLowPowerMode
            isBatteryAvailable = info.isAvailable
            timeToFullCharge = info.timeToFullCharge
            timeRemaining = info.timeRemaining
            if !info.isAvailable { statusText = "Batterie indisponible" }
            else if !info.isPluggedIn { statusText = "Sur batterie" }
            else if info.currentCapacity >= 100 { statusText = "Batterie chargée" }
            else { statusText = info.isCharging ? "En recharge" : "Recharge en pause" }
        }
        if changed {
            Task { @MainActor in
                BoringViewCoordinator.shared.toggleExpandingView(status: true, type: .battery)
            }
        }
    }

    deinit {
        if let managerBatteryId { managerBattery.removeObserver(byId: managerBatteryId) }
    }
}
