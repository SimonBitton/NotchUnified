//
//  OnboardingView.swift
//  boringNotch
//
//  Created by Alexander on 2025-06-23.
//

import SwiftUI
import AVFoundation

enum OnboardingStep {
    case welcome
    case cameraPermission
    case calendarPermission
    case remindersPermission
    case accessibilityPermission
    case musicPermission
    case finished
}

private let calendarService = CalendarService()

struct OnboardingView: View {
    @State var step: OnboardingStep = .welcome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var permissionNumber: Int? {
        switch step {
        case .cameraPermission: 1
        case .calendarPermission: 2
        case .remindersPermission: 3
        case .accessibilityPermission: 4
        default: nil
        }
    }
    let onFinish: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        ZStack {
            switch step {
            case .welcome:
                WelcomeView {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                        step = .cameraPermission
                    }
                }
                .transition(.opacity)

            case .cameraPermission:
                PermissionRequestView(
                    icon: Image(systemName: "camera.fill"),
                    title: "Caméra",
                    description: "Affichez un aperçu de la caméra dans la notch.",
                    privacyNote: "L’aperçu n’enregistre aucune image.",
                    onAllow: {
                        Task {
                            await requestCameraPermission()
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                step = .calendarPermission
                            }
                        }
                    },
                    onSkip: {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                            step = .calendarPermission
                        }
                    }
                )
                .transition(.opacity)

            case .calendarPermission:
                PermissionRequestView(
                    icon: Image(systemName: "calendar"),
                    title: "Calendrier",
                    description: "Consultez les événements de vos calendriers dans la notch.",
                    privacyNote: "Les événements restent sur ce Mac.",
                    onAllow: {
                        Task {
                                await requestCalendarPermission()
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                    step = .remindersPermission
                                }
                        }
                    },
                    onSkip: {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                step = .remindersPermission
                            }
                    }
                )
                .transition(.opacity)

                case .remindersPermission:
                    PermissionRequestView(
                        icon: Image(systemName: "checklist"),
                        title: "Rappels",
                        description: "Consultez et gérez vos rappels depuis la notch.",
                        privacyNote: "Les rappels sont gérés par l’app Rappels de macOS.",
                        onAllow: {
                            Task {
                                await requestRemindersPermission()
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                    step = .accessibilityPermission
                                }
                            }
                        },
                        onSkip: {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                step = .accessibilityPermission
                            }
                        }
                    )
                    .transition(.opacity)
                
            case .accessibilityPermission:
                PermissionRequestView(
                    icon: Image(systemName: "hand.raised.fill"),
                    title: "Accessibilité",
                    description: "Autorisez Notch à réagir aux commandes du clavier et à ouvrir les menus de vos icônes rangées.",
                    privacyNote: "Vous pouvez gérer cet accès à tout moment dans Confidentialité et sécurité.",
                    onAllow: {
                        Task {
                            await requestAccessibilityPermission()
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                step = .musicPermission
                            }
                        }
                    },
                    onSkip: {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                            step = .musicPermission
                        }
                    }
                )
                .transition(.opacity)
                
            case .musicPermission:
                MusicControllerSelectionView(
                    onContinue: {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                            BoringViewCoordinator.shared.firstLaunch = false
                            step = .finished
                        }
                    }
                )
                .transition(.opacity)

            case .finished:
                OnboardingFinishView(onFinish: onFinish, onOpenSettings: onOpenSettings)
            }
        }
        .overlay(alignment: .top) {
            if let permissionNumber {
                Text("Autorisations · \(permissionNumber) sur 4")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 22)
            }
        }
        .frame(width: 400, height: 600)
    }

    // MARK: - Permission Request Logic

    func requestCameraPermission() async {
        await AVCaptureDevice.requestAccess(for: .video)
    }

    func requestCalendarPermission() async {
        _ = try? await calendarService.requestAccess(to: .event)
    }

    func requestRemindersPermission() async {
        _ = try? await calendarService.requestAccess(to: .reminder)
    }
    
    func requestAccessibilityPermission() async {
        await XPCHelperClient.shared.ensureAccessibilityAuthorization(promptIfNeeded: true)
    }
}
