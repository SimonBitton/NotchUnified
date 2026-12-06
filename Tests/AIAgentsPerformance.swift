import Foundation
import Darwin

/// Isolated engine benchmark, not an Instruments or whole-app rendering benchmark.
@main struct AIAgentsPerformance {
    static func cpuSeconds() -> Double {
        var usage = rusage(); getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }
    static func resident() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let rc = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
        }
        return rc == KERN_SUCCESS ? info.resident_size : 0
    }
    static func main() async throws {
        let beforeCPU = cpuSeconds(), beforeTime = Date()
        try await Task.sleep(for:.seconds(5))
        let baseline = (cpuSeconds() - beforeCPU) / Date().timeIntervalSince(beforeTime) * 100
        let beforeRAM = resident()
        let root = "/private/tmp/notch-perf-" + UUID().uuidString.prefix(8)
        defer { try? FileManager.default.removeItem(atPath:root) }
        let server = AgentLocalServer(path:root + "/s")
        try server.start { _, reply in reply(.init(decision:.ask)) }
        let registry = await MainActor.run { () -> AgentRegistry in
            let registry = AgentRegistry()
            for i in 0..<128 {
                registry.ingest(.init(id:String(i), provider:"claude", project:"Benchmark", status:.working, updatedAt:Date(), eventID:UUID()))
            }
            return registry
        }
        let afterRAM = resident(), afterCPU = cpuSeconds(), afterTime = Date()
        try await Task.sleep(for:.seconds(5))
        let active = (cpuSeconds() - afterCPU) / Date().timeIntervalSince(afterTime) * 100
        print("Isolated engine, 5 s samples, 128 fixture sessions:")
        print("baseline CPU: \(baseline)% · engine idle CPU: \(active)%")
        print("RSS before: \(beforeRAM) bytes · after: \(afterRAM) bytes · delta: \(Int64(afterRAM)-Int64(beforeRAM)) bytes")
        server.stop()
        await MainActor.run { registry.clear() }
    }
}
