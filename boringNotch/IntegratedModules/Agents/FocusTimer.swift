import Foundation
import Combine

@MainActor final class FocusTimer: ObservableObject {
    static let shared = FocusTimer()
    @Published private(set) var endDate: Date?
    @Published private(set) var finished = false
    @Published var enabled: Bool { didSet { UserDefaults.standard.set(enabled, forKey: "notch.timer.enabled"); if !enabled { cancel() } } }
    private var timer: Timer?
    var onFinish: (() -> Void)?
    init() { enabled = UserDefaults.standard.object(forKey: "notch.timer.enabled") as? Bool ?? true }
    func start(minutes: Double) {
        guard enabled, minutes.isFinite, minutes > 0, minutes <= 1440 else { return }
        cancel(); finished = false
        let end = Date().addingTimeInterval(minutes * 60)
        endDate = end
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.endDate = nil; self?.finished = true; self?.timer = nil; self?.onFinish?() }
        }
        self.timer = timer; RunLoop.main.add(timer, forMode: .common)
    }
    func cancel() { timer?.invalidate(); timer = nil; endDate = nil; finished = false }
}

