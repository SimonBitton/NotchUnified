// IOReport/DVFS technique inspired by Stats CPU/readers.swift and Kit/helpers.swift (MIT).
// Runtime-loaded, read-only, unavailable symbols or mismatched tables yield nil.
import Foundation
import IOKit
import Darwin

final class MetricsFrequency {
    typealias CopyChannels = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFDictionary>?
    typealias Subscribe = @convention(c) (UnsafeMutableRawPointer?, CFMutableDictionary?, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>?, UInt64, CFTypeRef?) -> OpaquePointer?
    typealias Sample = @convention(c) (OpaquePointer?, CFMutableDictionary?, CFTypeRef?) -> Unmanaged<CFDictionary>?
    typealias Delta = @convention(c) (CFDictionary?, CFDictionary?, CFTypeRef?) -> Unmanaged<CFDictionary>?
    typealias Count = @convention(c) (CFDictionary?) -> Int32
    typealias Name = @convention(c) (CFDictionary?) -> Unmanaged<CFString>?
    typealias StateName = @convention(c) (CFDictionary?, Int32) -> Unmanaged<CFString>?
    typealias Residency = @convention(c) (CFDictionary?, Int32) -> Int64
    // A single set of subscriptions is kept for the lifetime of the monitor, as in Stats.
    // No sampling or polling happens while the module is hidden.
    private let library: UnsafeMutableRawPointer?
    private var sample: Sample?; private var delta: Delta?; private var count: Count?
    private var channelName: Name?; private var stateName: StateName?; private var residency: Residency?
    private var subscriptions: [(OpaquePointer, CFMutableDictionary, String)] = []
    private var previous: [String: CFDictionary] = [:]
    private var tables: [String: [Double]] = [:]
    init() {
        library = dlopen("/usr/lib/libIOReport.dylib", RTLD_LAZY | RTLD_LOCAL)
        guard let library else { return }
        func load<T>(_ name: String, _: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: T.self) } }
        guard let copy = load("IOReportCopyChannelsInGroup", CopyChannels.self),
              let subscribe = load("IOReportCreateSubscription", Subscribe.self) else { return }
        sample = load("IOReportCreateSamples", Sample.self); delta = load("IOReportCreateSamplesDelta", Delta.self)
        count = load("IOReportStateGetCount", Count.self); channelName = load("IOReportChannelGetChannelName", Name.self)
        stateName = load("IOReportStateGetNameForIndex", StateName.self); residency = load("IOReportStateGetResidency", Residency.self)
        guard sample != nil, delta != nil, count != nil, channelName != nil, stateName != nil, residency != nil else { return }
        for (group, subgroup, id) in [("CPU Stats", "CPU Core Performance States", "cpu"), ("GPU Stats", "GPU Performance States", "gpu")] {
            guard let source = copy(group as CFString, subgroup as CFString, 0, 0, 0)?.takeRetainedValue(),
                  let channels = CFDictionaryCreateMutableCopy(nil, 0, source) else { continue }
            var output: Unmanaged<CFMutableDictionary>?
            if let subscription = subscribe(nil, channels, &output, 0, nil) { subscriptions.append((subscription, channels, id)) }
            output?.release()
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("pmgr"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            for (name, key) in [("e", "voltage-states1-sram"), ("p", "voltage-states5-sram"), ("m", "voltage-states22-sram"), ("g", "voltage-states9-sram")] {
                if let data = IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? Data {
                    tables[name] = Self.frequencies(data)
                }
            }
        }
    }
    static func frequencies(_ data: Data) -> [Double] {
        guard !data.isEmpty, data.count % 8 == 0 else { return [] }
        let bytes = Array(data)
        let raw = stride(from: 0, to: bytes.count, by: 8).map { offset in
            (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[offset + $1]) << ($1 * 8) }
        }
        // Older SoCs publish Hz; M4 and later publish kHz. Reject implausible tables.
        let divisor: Double = (raw.max() ?? 0) >= 100_000_000 ? 1_000_000 : 1000
        let values = raw.map { Double($0) / divisor }
        return values.enumerated().allSatisfy { ($0.offset == 0 && $0.element == 0) || ($0.element >= 10 && $0.element <= 10000) } ? values : []
    }
    func reset() { previous.removeAll() }
    func read() -> [String: Double] {
        guard let sample, let delta, let count, let channelName, let stateName, let residency else { return [:] }
        var values: [String: [(Double, Double)]] = [:]
        for (subscription, channels, id) in subscriptions {
            guard let current = sample(subscription, channels, nil)?.takeRetainedValue() else { continue }
            defer { previous[id] = current }
            guard let prior = previous[id], let diff = delta(prior, current, nil)?.takeRetainedValue(),
                  let dictionary = diff as? [String: Any], let items = dictionary["IOReportChannels"] as? NSArray else { continue }
            for item in items {
                guard let entry = item as? NSDictionary else { continue }
                let dict = entry as CFDictionary
                let name = channelName(dict)?.takeUnretainedValue() as String? ?? ""
                let tableKey: String
                if id == "gpu" { guard name == "GPUPH" else { continue }; tableKey = "g" }
                else if name.contains("ECPU") { tableKey = "e" }
                else if name.contains("MCPU") { tableKey = "m" }
                else if name.contains("PCPU") { tableKey = "p" }
                else { continue }
                let n = count(dict)
                guard n > 0, n < 256, var table = tables[tableKey], !table.isEmpty else { continue }
                var active: [Double] = []
                for index in 0..<n {
                    let state = stateName(dict, index)?.takeUnretainedValue() as String? ?? ""
                    if ["IDLE", "OFF", "DOWN"].contains(state.uppercased()) { continue }
                    active.append(Double(max(0, residency(dict, index))))
                }
                if id == "gpu", table.first == 0 { table.removeFirst() }
                guard active.count == table.count else { continue }
                let duration = active.reduce(0, +)
                guard duration > 0 else { continue }
                let weighted = zip(table, active).reduce(0.0) { $0 + $1.0 * $1.1 }
                values[tableKey, default: []].append((weighted, duration))
            }
        }
        return values.compactMapValues { samples in
            let duration = samples.reduce(0) { $0 + $1.1 }
            return duration > 0 ? samples.reduce(0) { $0 + $1.0 } / duration : nil
        }
    }
}
