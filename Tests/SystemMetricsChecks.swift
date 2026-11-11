import Foundation
import Darwin

actor SyntheticMetricsWorker: MetricsSampling {
    private(set) var calls = 0
    private(set) var resets = 0
    func sample() async -> MetricsSnapshot {
        calls += 1
        var result = MetricsSnapshot(); result.cpu = Double(calls)
        return result
    }
    func reset() async { resets += 1 }
}
actor DelayedMetricsWorker: MetricsSampling {
    func sample() async -> MetricsSnapshot {
        // Simulate an uncancellable IOKit read returning after the last view closes.
        await withCheckedContinuation { continuation in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.08) { continuation.resume() }
        }
        return MetricsSnapshot()
    }
    func reset() async {}
}
@main struct SystemMetricsChecks {
    static func check(_ condition: @autoclosure () -> Bool, _ label: String) {
        precondition(condition(), label); print("PASS:", label)
    }
    @MainActor static func main() async throws {
        let counter = MetricsCounter(received: 2000, sent: 1000)
        let before = MetricsCounter(received: 1000, sent: 500)
        check(MetricsCounter.rates(counter, previous: nil, elapsed: 2).0 == nil, "first counters establish a baseline")
        let rates = MetricsCounter.rates(counter, previous: before, elapsed: 2)
        check(rates.0 == 500 && rates.1 == 250, "rates use real elapsed time")
        check(MetricsCounter.rates(before, previous: counter, elapsed: 1).0 == nil, "counter reset does not spike")
        check(MetricsCounter.rates(counter, previous: before, elapsed: 0).0 == nil, "invalid interval is unavailable")
        check(MetricsReader.cpuLoads([1,0,0,1], previous: nil).first! == nil, "CPU first interval is not a lifetime average")
        check(MetricsReader.cpuLoads([10,0,10,0], previous: [0,0,0,0]) == [50], "CPU load accounts for idle ticks")
        check(MetricsReader.cpuLoads([1,0,0,0], previous: [UInt32.max,0,0,0]) == [100], "CPU tick rollover is handled")
        check(MetricsSMC.decode([255,128], type: "sp78") == -0.5, "SMC signed fixed-point decoding")
        check(MetricsSMC.decode([0,0], type: "fpe2") == 0, "a stopped fan reports zero RPM")
        check(MetricsSMC.decode([0x38,0x40], type: "fpe2") == 3600, "fan speed conversion")
        check(MetricsSMC.decode([0,0,192,127], type: "flt ") == nil, "NaN sensor values are unavailable")
        check(MetricsSMC.decode([1], type: "sp78") == nil, "short sensor payload is rejected")
        check(MetricsSMC.decode([1,0,0,0], type: "flt ") == nil, "uninitialized subnormal temperatures are rejected")
        func table(_ values: [UInt32]) -> Data {
            var data = Data()
            for value in values { var pair = (value.littleEndian, UInt32(0)); withUnsafeBytes(of: &pair) { data.append(contentsOf: $0) } }
            return data
        }
        check(MetricsFrequency.frequencies(table([1020000,2592000])) == [1020,2592], "CPU kHz table is converted to MHz")
        check(MetricsFrequency.frequencies(table([0,338000000])) == [0,338], "GPU OFF state and Hz table remain aligned")
        check(MetricsFrequency.frequencies(Data(repeating: 0, count: 7)).isEmpty, "truncated DVFS table is rejected")
        var stream: [UInt8] = [8,0,5,12,0,0,0,0] // short route/address message before the interface
        func addInterface(_ index: UInt16, _ received: UInt64) {
            var header = if_msghdr2()
            header.ifm_msglen = UInt16(MemoryLayout<if_msghdr2>.size)
            header.ifm_version = UInt8(RTM_VERSION); header.ifm_type = UInt8(RTM_IFINFO2)
            header.ifm_index = index; header.ifm_flags = IFF_UP | IFF_RUNNING
            header.ifm_data.ifi_ibytes = received; header.ifm_data.ifi_obytes = 100
            withUnsafeBytes(of: &header) { stream.append(contentsOf: $0) }
        }
        addInterface(1,100); addInterface(2,UInt64(UInt32.max)+200); addInterface(3,1000)
        let interfaces = MetricsReader.interfaceCounters(stream, size: stream.count) { [1:"lo0",2:"en0",3:"utun0"][$0] }
        check(interfaces.count == 1 && interfaces["en0:2"]?.received == UInt64(UInt32.max)+200, "network parser skips short messages, keeps 64-bit counters and excludes VPN/loopback")
        check(MetricsReader.interfaceCounters([255,255,0,UInt8(RTM_IFINFO2)], size: 4) { _ in "en0" }.isEmpty, "malformed route message cannot overrun buffer")
        check(MetricsReader.batteryHealth(full: nil, design: 1000) == nil, "missing battery health is not invented")
        check(MetricsReader.batteryHealth(full: 900, design: 1000) == 90, "battery health uses capacity ratio")
        check(MetricsReader.batteryHealth(full: 1100, design: 1000) == 100, "health is capped at 100 percent")
        let catalog = MetricsSensorCatalog.entries(chip: "Apple M4 Pro")
        check(catalog["Tg1U"]?.group == "GPU" && catalog["Tg0G"] == nil, "sensor labels respect exact model and family")
        var external = MetricsVolume(id: "usb-volume", name: "USB test", total: 1000, free: 50)
        external.path = "/Volumes/USB test"; external.internalDevice = false; external.connection = "USB"; external.driverID = "physical-usb"
        check(external.isExternal && external.lowSpace && external.usedFraction == 0.95, "external capacity and low-space warning")
        var image = external; image.virtual = true
        check(!image.isExternal && image.location == "Image disque", "disk images are not mislabelled as external hardware")
        var removable = external; removable.internalDevice = true; removable.removable = true
        check(removable.isExternal && removable.location == "Amovible", "internal card readers can expose removable volumes")
        let internalVolume = MetricsVolume(id: "boot", name: "Boot", total: 1000, free: 500)
        check(MetricsVolume.selection(external.id, in: [internalVolume, external])?.id == external.id && MetricsVolume.selection(external.id, in: [internalVolume])?.id == internalVolume.id, "selection survives refresh and falls back safely after disconnect")
        let io = MetricsIO(id: "physical-usb", name: "Support", read: 12, write: 4)
        check(external.activity(in: [io])?.read == 12 && external.activity(in: [.init(id: "other", name: "Support", read: 99, write: 99)]) == nil && image.activity(in: [io]) == nil, "volume activity follows registry identity, never another disk or a virtual image")
        let candidates = MetricsStorageReader.candidates([URL(fileURLWithPath: "/"), URL(fileURLWithPath: "/System/Volumes/Data"), URL(fileURLWithPath: "/tmp/notch-unit-external")])
        check(candidates.filter { $0.path == "/" }.count == 1 && !candidates.contains { $0.path == "/System/Volumes/Data" } && candidates.contains { $0.path.hasSuffix("notch-unit-external") }, "mounted volumes support custom mount points without duplicate boot/APFS helper volumes")
        let worker = SyntheticMetricsWorker()
        let monitor = MetricsMonitor(worker: worker, interval: .milliseconds(1))
        let first = UUID(), second = UUID()
        monitor.attach(first); monitor.attach(second); monitor.attach(first)
        for _ in 0..<200 where monitor.history.count < 60 { try await Task.sleep(for: .milliseconds(5)) }
        check(monitor.history.count == 60, "rolling history is bounded at 60 samples")
        let resets = await worker.resets
        check(resets == 1, "multiple views share one sampler")
        monitor.detach(first); check(monitor.isSampling, "one visible consumer keeps sampling")
        monitor.detach(second); let calls = await worker.calls
        try await Task.sleep(for: .milliseconds(20))
        let laterCalls = await worker.calls
        check(!monitor.isSampling && laterCalls <= calls + 1, "sampling stops when the last view disappears")
        let slow = MetricsMonitor(worker: DelayedMetricsWorker())
        let id = UUID(); slow.attach(id); try await Task.sleep(for: .milliseconds(10)); slow.detach(id)
        try await Task.sleep(for: .milliseconds(120))
        check(slow.snapshot == nil && slow.history.isEmpty, "late native reads cannot publish into a closed view")
        let native = MetricsReader(); let initial = native.read()
        check(!initial.sensorsReady && initial.sensors.isEmpty, "transient startup sensors are not published")
        try await Task.sleep(for: .seconds(1)); let live = native.read()
        check(live.cpu != nil && (0...100).contains(live.cpu!) && !live.cores.isEmpty, "real Mach CPU snapshot")
        check(live.memory.map { abs($0.total - $0.used - $0.available) < 1 && $0.total > 0 } == true, "real RAM accounting")
        check(live.volumes.first.map { $0.total > 0 && $0.free >= 0 && $0.free <= $0.total } == true, "real boot volume capacity")
        check(live.volumes.first.map { $0.path == "/" && $0.format != nil && $0.bsdName != nil } == true, "real Disk Arbitration metadata for the boot volume")
        if let boot = live.volumes.first, boot.driverID != nil { check(boot.activity(in: live.disk) != nil, "real APFS boot volume maps to its physical counters") }
        if let root = ProcessInfo.processInfo.environment["NOTCH_STORAGE_FIXTURE_ROOT"] {
            let fixtures = live.volumes.filter { $0.path.hasPrefix(root + "/Mount-") }
            check(fixtures.count == 2 && fixtures.allSatisfy { $0.virtual && !$0.isExternal }, "mounted disk images are detected without claiming external hardware")
            check(fixtures.allSatisfy { $0.readOnly == true && $0.driverID == nil && $0.total > 0 }, "read-only fixture metadata and virtual activity exclusion")
        }
        check(live.network.allSatisfy { $0.read.map { $0 >= 0 } ?? true }, "native network rates are nonnegative")
        print("LIVE: cores=\(live.cores.count), GPUs=\(live.gpus.count), disks=\(live.disk.count), interfaces=\(live.network.count), sensors=\(live.sensors.count), fans=\(live.fanCount.map(String.init) ?? "n/a"), frequencyClusters=\(live.frequencies.keys.sorted())")
        print("All system metrics checks passed.")
    }
}
