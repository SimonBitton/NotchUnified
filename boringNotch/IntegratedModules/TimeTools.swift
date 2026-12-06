import Foundation
import Combine
import AppKit

@MainActor final class TimeTools: ObservableObject {
    static let shared = TimeTools()
    @Published private(set) var stopwatchStart: TimeInterval?
    @Published private(set) var accumulated: TimeInterval = 0
    @Published private(set) var alarmDate: Date?
    @Published private(set) var ringing: String?
    @Published var sound: Bool { didSet { UserDefaults.standard.set(sound, forKey: "notch.time.sound") } }
    private var alarm: Timer?
    var onAlert: (() -> Void)?
    init() {
        sound = UserDefaults.standard.object(forKey: "notch.time.sound") as? Bool ?? true
    }
    func start() {
        FocusTimer.shared.onFinish = { [weak self] in self?.ring("Minuterie terminée") }
    }
    var elapsed: TimeInterval { accumulated + (stopwatchStart.map { max(0, ProcessInfo.processInfo.systemUptime - $0) } ?? 0) }
    func resumeStopwatch() { guard stopwatchStart == nil else { return }; stopwatchStart = ProcessInfo.processInfo.systemUptime }
    func pauseStopwatch() { accumulated = elapsed; stopwatchStart = nil }
    func resetStopwatch() { stopwatchStart = nil; accumulated = 0 }
    static func nextAlarm(time: Date, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime)
    }
    func scheduleAlarm(time: Date) {
        guard let date = Self.nextAlarm(time: time) else { return }
        cancelAlarm(); alarmDate = date
        let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.alarmDate = nil; self?.alarm = nil; self?.ring("C’est l’heure du réveil") }
        }
        alarm = timer; RunLoop.main.add(timer, forMode: .common)
    }
    func cancelAlarm() { alarm?.invalidate(); alarm = nil; alarmDate = nil }
    func acknowledge() { ringing = nil; if FocusTimer.shared.finished { FocusTimer.shared.cancel() } }
    private func ring(_ title: String) {
        ringing = title
        if sound { NSSound(named: "Glass")?.play() }
        onAlert?()
    }
    func shutdown() { cancelAlarm(); FocusTimer.shared.onFinish = nil }
}

