//
//  BoringHeader.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//

import Defaults
import SwiftUI

struct BoringHeader: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var agents = AgentMonitor.shared
    @ObservedObject private var focusTimer = FocusTimer.shared
    @ObservedObject private var awake = AwakeSession.shared
    @ObservedObject private var lidAwake = LidAwakeSession.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Default(.settingsIconInNotch) private var showsSettings
    @Default(.showBatteryIndicator) private var showsBattery

    var body: some View {
        HStack(spacing: 0) {
            Text("Notch Unified")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.88))
                .frame(maxWidth: .infinity, alignment: .leading)

            // Reserve the physical camera area without shifting either side.
            Color.clear.frame(width: vm.closedNotchSize.width)

            HStack(spacing: 4) {
                if isHUDType(coordinator.sneakPeek.type) && coordinator.sneakPeek.show && Defaults[.showOpenNotchHUD] {
                    OpenNotchHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon)
                } else {
                    if (agents.enabled && agents.showAlerts && agents.unread > 0) || focusTimer.finished {
                        headerButton(
                            focusTimer.finished ? "timer" : "sparkles",
                            title: focusTimer.finished ? "Minuteur terminé" : "Activité des agents (\(agents.unread))",
                            tint: .cyan,
                            badge: focusTimer.finished ? nil : "\(agents.unread)"
                        ) {
                            coordinator.currentView = focusTimer.finished ? .timeTools : .agents
                            agents.acknowledge()
                        }
                    }
                    if awake.active || lidAwake.active || lidAwake.needsRecovery {
                        headerButton(
                            lidAwake.needsRecovery ? "exclamationmark.triangle.fill" : "eye.fill",
                            title: "Protection antiveille",
                            tint: lidAwake.needsRecovery ? .orange : .green
                        ) { coordinator.currentView = .awake }
                    }
                    headerButton("web.camera", title: "Aperçu de la caméra", tint: coordinator.currentView == .camera ? .teal : .white) {
                        coordinator.currentView = coordinator.currentView == .camera ? .home : .camera
                    }
                    if showsSettings {
                        headerButton("gearshape", title: "Réglages de Notch") {
                            DispatchQueue.main.async { SettingsWindowController.shared.showWindow() }
                        }
                    }
                    if showsBattery {
                        BoringBatteryView(
                            batteryWidth: 30,
                            isCharging: batteryModel.isCharging,
                            isInLowPowerMode: batteryModel.isInLowPowerMode,
                            isPluggedIn: batteryModel.isPluggedIn,
                            levelBattery: batteryModel.levelBattery,
                            maxCapacity: batteryModel.maxCapacity,
                            timeToFullCharge: batteryModel.timeToFullCharge,
                            timeRemaining: batteryModel.timeRemaining,
                            isBatteryAvailable: batteryModel.isBatteryAvailable,
                            isForNotification: false
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func headerButton(_ icon: String, title: String, tint: Color = .white, badge: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                if let badge { Text(badge).monospacedDigit() }
            }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 4)
                .frame(minWidth: 26, minHeight: 24)
                .background(tint.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(tint.opacity(0.22)).allowsHitTesting(false))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    func isHUDType(_ type: SneakContentType) -> Bool {
        switch type {
        case .volume, .brightness, .backlight, .mic:
            return true
        default:
            return false
        }
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
