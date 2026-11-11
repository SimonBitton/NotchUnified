import Foundation
import Combine

protocol MetricsSampling: Sendable {
    func sample() async -> MetricsSnapshot
    func reset() async
}
// Mutable IOKit/Mach handles and counter baselines never leave this serial queue.
final class MetricsWorker: MetricsSampling, @unchecked Sendable {
    private let queue = DispatchQueue(label: "local.simon.notchunified.metrics", qos: .utility)
    private var reader: MetricsReader?
    func sample() async -> MetricsSnapshot {
        await withCheckedContinuation { continuation in
            queue.async {
                if self.reader == nil { self.reader = MetricsReader() }
                continuation.resume(returning: self.reader!.read())
            }
        }
    }
    func reset() async {
        await withCheckedContinuation { continuation in
            queue.async { self.reader?.reset(); continuation.resume() }
        }
    }
}

@MainActor
final class MetricsMonitor: ObservableObject {
    static let shared = MetricsMonitor()
    @Published private(set) var snapshot: MetricsSnapshot?
    @Published private(set) var history: [MetricsSnapshot] = []
    @Published private(set) var isSampling = false
    private let worker: any MetricsSampling
    private let interval: Duration
    private var consumers = Set<UUID>()
    private var task: Task<Void, Never>?
    private var generation = 0
    init(worker: any MetricsSampling = MetricsWorker(), interval: Duration = .seconds(1)) {
        self.worker = worker; self.interval = interval
    }
    func attach(_ id: UUID) {
        guard consumers.insert(id).inserted, consumers.count == 1 else { return }
        generation += 1; let revision = generation
        history.removeAll(); snapshot = nil; isSampling = true
        task = Task { [weak self, worker, interval] in
            await worker.reset()
            while !Task.isCancelled {
                let result = await worker.sample()
                guard !Task.isCancelled, let self, self.generation == revision, !self.consumers.isEmpty else { return }
                self.snapshot = result
                self.history.append(result)
                if self.history.count > 60 { self.history.removeFirst(self.history.count - 60) }
                do { try await Task.sleep(for: interval) } catch { return }
            }
        }
    }
    func detach(_ id: UUID) {
        consumers.remove(id)
        if consumers.isEmpty { stopTask() }
    }
    func stop() { consumers.removeAll(); stopTask() }
    private func stopTask() {
        generation += 1; task?.cancel(); task = nil; isSampling = false
    }
}
