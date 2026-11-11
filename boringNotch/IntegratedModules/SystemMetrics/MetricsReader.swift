// Native local system metrics. IOKit/SMC/IOReport techniques based on Stats (MIT).
// All sampling is serialized on MetricsWorker's utility queue; no shell polling.
import Foundation
import Darwin
import IOKit
import IOKit.ps

struct MetricsCounter: Sendable {
    let received: UInt64
    let sent: UInt64
    static func rates(_ current: Self, previous: Self?, elapsed: Double) -> (Double?, Double?) {
        guard let previous, elapsed > 0, elapsed.isFinite else { return (nil, nil) }
        // A reset, unplug/reconnect or changed device must establish a new baseline.
        let read = current.received >= previous.received ? Double(current.received - previous.received) / elapsed : nil
        let write = current.sent >= previous.sent ? Double(current.sent - previous.sent) / elapsed : nil
        return (read, write)
    }
}
struct MetricsIO: Identifiable, Sendable {
    var id: String
    var name: String
    var read: Double?
    var write: Double?
}
struct MetricsSensor: Identifiable, Sendable {
    var id: String
    var name: String
    var value: Double
    var unit: String
    var group: String
    var includeInAverage = false
}
struct MetricsGPU: Identifiable, Sendable {
    var id: String
    var name: String
    var load: Double?
    var mhz: Double?
    var temperature: Double?
}
struct MetricsBattery: Sendable {
    var level: Double?
    var health: Double?
    var cycles: Int?
    var charging: Bool
    var external: Bool
    var voltage: Double?
    var watts: Double?
    var temperature: Double?
    var condition: String?
}
struct MetricsMemory: Sendable {
    var total: Double; var used: Double; var available: Double
    var compressed: Double; var wired: Double; var cached: Double
    var swap: Double?; var pressure: Int?
}
struct MetricsVolume: Identifiable, Sendable {
    var id: String; var name: String; var total: Double; var free: Double
    var path = "/"
    var internalDevice: Bool?
    var connection: String?
    var format: String?
    var model: String?
    var bsdName: String?
    var readOnly: Bool?
    var encrypted: Bool?
    var ejectable: Bool?
    var removable: Bool?
    var solidState: Bool?
    var driverID: String?
    var virtual = false
    var isExternal: Bool { !virtual && (internalDevice == false || removable == true) }
    var used: Double { max(0, total - free) }
    var usedFraction: Double { total > 0 ? min(1, max(0, used / total)) : 0 }
    var lowSpace: Bool { total > 0 && free / total < 0.10 }
    var location: String {
        if virtual { return "Image disque" }
        if internalDevice == false { return "Externe" }
        if removable == true { return "Amovible" }
        return internalDevice == true ? "Interne" : "Emplacement non fourni"
    }
    static func selection(_ selectedID: String?, in volumes: [Self]) -> Self? {
        volumes.first { $0.id == selectedID } ?? volumes.first
    }
    func activity(in disks: [MetricsIO]) -> MetricsIO? {
        guard !virtual, let driverID else { return nil }
        return disks.first { $0.id == driverID }
    }
}
struct MetricsSnapshot: Sendable {
    var timestamp = Date()
    var cpu: Double?
    var cores: [Double?] = []
    var frequencies: [String: Double] = [:]
    var gpus: [MetricsGPU] = []
    var memory: MetricsMemory?
    var disk: [MetricsIO] = []
    var network: [MetricsIO] = []
    var volumes: [MetricsVolume] = []
    var battery: MetricsBattery?
    var sensors: [MetricsSensor] = []
    var sensorsReady = false
    var smcAvailable = false
    var fanCount: Int?
    var cpuName = "Processeur"
    var uptime: TimeInterval = 0
    var thermalState = 0
    var cpuTemperature: Double? {
        let readings = sensors.filter { $0.unit == "°C" && $0.group == "CPU" && $0.includeInAverage }.map(\.value)
        if !readings.isEmpty { return readings.reduce(0,+) / Double(readings.count) }
        return ["TC0D", "TC0E", "TC0F", "TC0P", "TC0H"].compactMap { key in sensors.first { $0.id == key }?.value }.first
    }
    var gpuTemperature: Double? {
        let readings = sensors.filter { $0.unit == "°C" && $0.group == "GPU" && $0.includeInAverage }.map(\.value)
        return readings.isEmpty ? nil : readings.reduce(0,+) / Double(readings.count)
    }
}

final class MetricsReader {
    private let host = mach_host_self()
    private lazy var smc = MetricsSMC()
    private lazy var frequency = MetricsFrequency()
    private lazy var storage = MetricsStorageReader()
    private var previousCPU: [UInt32]?
    private var previousTime: UInt64?
    private var previousNetwork: [String: MetricsCounter] = [:]
    private var previousDisk: [String: MetricsCounter] = [:]
    private var sensorKeys: [String]?
    private var cachedSensors: [MetricsSensor] = []
    private var fanCount: Int?
    private var cpuName: String
    private var generation = 0
    init() { cpuName = Self.sysctlString("machdep.cpu.brand_string") ?? "Processeur" }
    deinit { mach_port_deallocate(mach_task_self_, host) }
    func reset() {
        previousCPU = nil; previousTime = nil
        previousNetwork.removeAll(); previousDisk.removeAll(); frequency.reset()
    }
    static func sysctlString(_ key: String) -> String? {
        var size = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname(key, &value, &size, nil, 0) == 0 else { return nil }
        return String(cString: value)
    }
    private static func properties(_ service: io_registry_entry_t) -> [String: Any]? {
        var result: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &result, nil, 0) == KERN_SUCCESS else { return nil }
        return result?.takeRetainedValue() as? [String: Any]
    }
    private static func services(_ name: String, _ action: (io_object_t) -> Void) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &iterator) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            action(entry); IOObjectRelease(entry)
        }
    }
    func read() -> MetricsSnapshot {
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = previousTime.map { now > $0 ? Double(now - $0) / 1e9 : 0 } ?? 0
        defer { previousTime = now; generation += 1 }
        var result = MetricsSnapshot()
        let cpu = readCPU(); result.cpu = cpu.0; result.cores = cpu.1
        result.frequencies = frequency.read()
        result.memory = readMemory()
        result.gpus = readGPU()
        result.disk = readDisk(elapsed)
        result.network = readNetwork(elapsed)
        result.volumes = readVolumes()
        result.battery = readBattery()
        // The initial SMC discovery may return transient startup values. Prime the
        // transport, then publish a fresh reading on the next timed interval.
        if generation == 0 { _ = readSensors() }
        else if generation % 2 == 1 { cachedSensors = readSensors() }
        result.sensorsReady = generation > 0
        result.sensors = cachedSensors; result.smcAvailable = smc.available; result.fanCount = fanCount
        result.cpuName = cpuName
        result.uptime = ProcessInfo.processInfo.systemUptime
        result.thermalState = ProcessInfo.processInfo.thermalState.rawValue
        return result
    }
    static func cpuLoads(_ current: [UInt32], previous: [UInt32]?) -> [Double?] {
        let count = current.count / Int(CPU_STATE_MAX)
        guard let previous, previous.count == current.count else { return Array(repeating: nil, count: count) }
        return (0..<count).map { core in
            let offset = core * Int(CPU_STATE_MAX)
            let changes = (0..<Int(CPU_STATE_MAX)).map { UInt64(current[offset + $0] &- previous[offset + $0]) }
            let total = changes.reduce(0,+)
            guard total > 0 else { return nil }
            return 100 * Double(total - changes[Int(CPU_STATE_IDLE)]) / Double(total)
        }
    }
    private func readCPU() -> (Double?, [Double?]) {
        var cores: natural_t = 0; var pointer: processor_info_array_t?
        var count: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &pointer, &count) == KERN_SUCCESS, let pointer else { return (nil, []) }
        defer { vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: pointer)), vm_size_t(count) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        let ticks = (0..<Int(count)).map { UInt32(bitPattern: pointer[$0]) }
        let loads = Self.cpuLoads(ticks, previous: previousCPU)
        previousCPU = ticks
        let valid = loads.compactMap { $0 }
        return (valid.isEmpty ? nil : valid.reduce(0,+) / Double(valid.count), loads)
    }
    private func readMemory() -> MetricsMemory? {
        var statistics = vm_statistics64(); var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &statistics) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard status == KERN_SUCCESS else { return nil }
        let page = Double(vm_page_size), total = Double(ProcessInfo.processInfo.physicalMemory)
        let active = Double(statistics.active_count), inactive = Double(statistics.inactive_count)
        let wired = Double(statistics.wire_count), compressed = Double(statistics.compressor_page_count)
        let cache = Double(statistics.purgeable_count) + Double(statistics.external_page_count)
        let used = max(0, min(total, (active + inactive + Double(statistics.speculative_count) + wired + compressed - cache) * page))
        var pressure: Int32 = 0; var pressureSize = MemoryLayout<Int32>.size
        let pressureStatus = sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &pressureSize, nil, 0)
        var swap = xsw_usage(); var swapSize = MemoryLayout<xsw_usage>.size
        let swapStatus = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0)
        return .init(total: total, used: used, available: total - used, compressed: compressed * page, wired: wired * page, cached: cache * page,
                     swap: swapStatus == 0 ? Double(swap.xsu_used) : nil, pressure: pressureStatus == 0 ? Int(pressure) : nil)
    }
    private func readGPU() -> [MetricsGPU] {
        var list: [MetricsGPU] = []
        Self.services("IOAccelerator") { service in
            guard let props = Self.properties(service), let stats = props["PerformanceStatistics"] as? [String: Any] else { return }
            var id: UInt64 = 0; IORegistryEntryGetRegistryEntryID(service, &id)
            let model = (props["model"] as? String) ?? (stats["model"] as? String) ?? "GPU"
            func metric(_ keys: [String]) -> Double? { keys.compactMap { (stats[$0] as? NSNumber)?.doubleValue }.first }
            let load = metric(["Device Utilization %", "GPU Activity(%)"])
            list.append(.init(id: String(id), name: model, load: load.flatMap { (0...100).contains($0) ? $0 : nil },
                              mhz: metric(["Core Clock(MHz)"]), temperature: metric(["Temperature(C)"])))
        }
        return list
    }
    private func readDisk(_ elapsed: Double) -> [MetricsIO] {
        var current: [String: MetricsCounter] = [:]; var result: [MetricsIO] = []
        Self.services("IOBlockStorageDriver") { service in
            var parent: io_registry_entry_t = 0
            guard IORegistryEntryGetParentEntry(service, kIOServicePlane, &parent) == KERN_SUCCESS else { return }
            defer { IOObjectRelease(parent) }
            let protocolInfo = Self.properties(parent)?["Protocol Characteristics"] as? [String: Any]
            guard protocolInfo?["Physical Interconnect"] as? String != "Virtual Interface" else { return }
            guard let stats = Self.properties(service)?["Statistics"] as? [String: Any],
                  let read = (stats["Bytes (Read)"] as? NSNumber)?.uint64Value,
                  let write = (stats["Bytes (Write)"] as? NSNumber)?.uint64Value else { return }
            var registryID: UInt64 = 0; IORegistryEntryGetRegistryEntryID(service, &registryID)
            let id = String(registryID), counter = MetricsCounter(received: read, sent: write)
            let rates = MetricsCounter.rates(counter, previous: previousDisk[id], elapsed: elapsed)
            current[id] = counter
            result.append(.init(id: id, name: "Disque physique \(result.count + 1)", read: rates.0, write: rates.1))
        }
        previousDisk = current
        return result.sorted { $0.id < $1.id }
    }
    private func readVolumes() -> [MetricsVolume] { storage.read() }
    private func readNetwork(_ elapsed: Double) -> [MetricsIO] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size > 0 else { previousNetwork.removeAll(); return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, UInt32(mib.count), &bytes, &size, nil, 0) == 0 else { previousNetwork.removeAll(); return [] }
        let current = Self.interfaceCounters(bytes, size: size) { index in
            var nameBuffer = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
            return if_indextoname(index, &nameBuffer) == nil ? nil : String(cString: nameBuffer)
        }
        let result = current.map { id, counter in
            let rates = MetricsCounter.rates(counter, previous: previousNetwork[id], elapsed: elapsed)
            return MetricsIO(id: id, name: String(id.split(separator: ":").first ?? ""), read: rates.0, write: rates.1)
        }
        previousNetwork = current
        return result.sorted { $0.name < $1.name }
    }
    static func interfaceCounters(_ bytes: [UInt8], size: Int, name: (UInt32) -> String?) -> [String: MetricsCounter] {
        let size = min(size, bytes.count)
        var current: [String: MetricsCounter] = [:]; var offset = 0
        // Routing messages have variable-size headers: address messages can be shorter than if_msghdr.
        while offset + 4 <= size {
            let length = Int(bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self) })
            guard length >= 4, offset + length <= size else { break }
            defer { offset += length }
            guard bytes[offset + 3] == UInt8(RTM_IFINFO2), length >= MemoryLayout<if_msghdr2>.size else { continue }
            let info = bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self) }
            guard let label = name(UInt32(info.ifm_index)), label.hasPrefix("en"),
                  info.ifm_flags & IFF_UP != 0, info.ifm_flags & IFF_RUNNING != 0 else { continue }
            current["\(label):\(info.ifm_index)"] = MetricsCounter(received: info.ifm_data.ifi_ibytes, sent: info.ifm_data.ifi_obytes)
        }
        return current
    }
    private func readBattery() -> MetricsBattery? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let props = Self.properties(service) else { return nil }
        let batteryData = props["BatteryData"] as? [String: Any] ?? [:]
        func number(_ key: String) -> Double? { (props[key] as? NSNumber)?.doubleValue ?? (batteryData[key] as? NSNumber)?.doubleValue }
        let design = number("DesignCapacity"), full = number("AppleRawMaxCapacity") ?? number("NominalChargeCapacity") ?? number("MaxCapacity")
        let raw = number("AppleRawCurrentCapacity")
        let level: Double?
        if let current = number("CurrentCapacity"), let maxCapacity = number("MaxCapacity"), maxCapacity > 0 { level = min(100, max(0, current / maxCapacity * 100)) }
        else if let raw, let full, full > 0 { level = min(100, max(0, raw / full * 100)) }
        else { level = nil }
        let health = Self.batteryHealth(full: full, design: design)
        let voltage = number("Voltage").map { $0 / 1000 }
        let current = number("InstantAmperage") ?? number("Amperage")
        let temperature = number("Temperature").map { $0 / 100 }
        return .init(level: level, health: health, cycles: number("CycleCount").map(Int.init), charging: props["IsCharging"] as? Bool ?? false,
                     external: props["ExternalConnected"] as? Bool ?? false, voltage: voltage,
                     watts: voltage.flatMap { v in current.map { v * $0 / 1000 } },
                     temperature: temperature.flatMap { (0...100).contains($0) ? $0 : nil }, condition: props["BatteryHealth"] as? String)
    }
    static func batteryHealth(full: Double?, design: Double?) -> Double? {
        guard let full, let design, full > 0, design > 0 else { return nil }
        return min(100, max(0, full / design * 100))
    }
    private func readSensors() -> [MetricsSensor] {
        if sensorKeys == nil {
            sensorKeys = smc.keys().filter { $0.hasPrefix("T") && $0.utf8.count == 4 }.sorted()
        }
        var result: [MetricsSensor] = []
        let catalogue = MetricsSensorCatalog.entries(chip: cpuName)
        for key in sensorKeys ?? [] {
            guard let value = smc.value(key, allowedTypes: ["flt ", "sp78"]), value >= 1, value < 150 else { continue }
            let descriptor = catalogue[key]
            result.append(.init(id: key, name: "\(descriptor?.name ?? "Zone thermique") · \(key)", value: value, unit: "°C", group: descriptor?.group ?? "Température", includeInAverage: descriptor?.average ?? false))
        }
        if let number = smc.value("FNum"), number >= 0, number <= 16 { fanCount = Int(number) }
        if let fanCount, fanCount > 0 {
            for index in 0..<fanCount {
                let key = "F\(index)Ac"
                if let rpm = smc.value(key), rpm >= 0, rpm <= 30000 {
                    result.append(.init(id: key, name: "Ventilateur \(index + 1)", value: rpm, unit: "tr/min", group: "Ventilateurs"))
                }
            }
        }
        for (key, name, unit) in [("PSTR", "Puissance système", "W"), ("PCPC", "Puissance CPU", "W"), ("PCPG", "Puissance GPU", "W"), ("VD0R", "Tension entrée", "V")] {
            if let value = smc.value(key), value >= 0, value < 2000 { result.append(.init(id: key, name: name, value: value, unit: unit, group: "Énergie")) }
        }
        return result
    }
}
