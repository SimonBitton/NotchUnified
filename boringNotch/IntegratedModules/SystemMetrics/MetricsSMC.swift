// Read-only AppleSMC transport adapted from exelban/stats SMC/smc.swift (MIT).
// Copyright (c) 2019 Serhiy Mytrovtsiy. Full notice: Stats-MIT-LICENSE.txt.
// No write command, fan control, privileged helper or firmware change is included.
import Foundation
import IOKit

final class MetricsSMC {
    private struct Packet {
        struct Version { var major: UInt8 = 0; var minor: UInt8 = 0; var build: UInt8 = 0; var reserved: UInt8 = 0; var release: UInt16 = 0 }
        struct Limits { var version: UInt16 = 0; var length: UInt16 = 0; var cpu: UInt32 = 0; var gpu: UInt32 = 0; var memory: UInt32 = 0 }
        struct Info { var size: UInt32 = 0; var type: UInt32 = 0; var attributes: UInt8 = 0 }
        var key: UInt32 = 0
        var version = Version()
        var limits = Limits()
        var info = Info()
        var padding: UInt16 = 0
        var result: UInt8 = 0
        var status: UInt8 = 0
        var command: UInt8 = 0
        var index: UInt32 = 0
        var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) = (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
    }
    private var connection: io_connect_t = 0
    private var cache: [UInt32: Packet.Info] = [:]
    init() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        if IOServiceOpen(service, mach_task_self_, 0, &connection) != KERN_SUCCESS { connection = 0 }
    }
    deinit { if connection != 0 { IOServiceClose(connection) } }
    var available: Bool { connection != 0 }
    private func call(_ input: inout Packet) -> Packet? {
        guard available else { return nil }
        var output = Packet(); var size = MemoryLayout<Packet>.stride
        let status = IOConnectCallStructMethod(connection, 2, &input, MemoryLayout<Packet>.stride, &output, &size)
        guard status == KERN_SUCCESS, output.result == 0, size == MemoryLayout<Packet>.stride else { return nil }
        return output
    }
    private static func code(_ key: String) -> UInt32 { key.utf8.reduce(0) { ($0 << 8) | UInt32($1) } }
    private static func string(_ key: UInt32) -> String {
        String(bytes: [24,16,8,0].map { UInt8((key >> $0) & 255) }, encoding: .ascii) ?? ""
    }
    func keys() -> [String] {
        guard let count = value("#KEY"), count >= 0, count <= 16384 else { return [] }
        return (0..<Int(count)).compactMap { index in
            var input = Packet(); input.command = 8; input.index = UInt32(index)
            return call(&input).map { Self.string($0.key) }
        }
    }
    func value(_ key: String, allowedTypes: Set<String>? = nil) -> Double? {
        guard key.utf8.count == 4 else { return nil }
        let code = Self.code(key)
        var input = Packet(); input.key = code
        let info: Packet.Info
        if let existing = cache[code] { info = existing }
        else {
            input.command = 9
            guard let packet = call(&input), packet.info.size > 0, packet.info.size <= 32 else { return nil }
            info = packet.info; cache[code] = info
        }
        if let allowedTypes, !allowedTypes.contains(Self.string(info.type)) { return nil }
        input.info.size = info.size; input.command = 5
        guard var packet = call(&input) else { cache.removeValue(forKey: code); return nil }
        let bytes = withUnsafeBytes(of: &packet.bytes) { Array($0.prefix(Int(info.size))) }
        return Self.decode(bytes, type: Self.string(info.type))
    }
    static func decode(_ bytes: [UInt8], type: String) -> Double? {
        let value: Double
        switch type {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = (0..<4).reduce(UInt32(0)) { $0 | (UInt32(bytes[$1]) << ($1 * 8)) }
            let float = Float(bitPattern: bits)
            guard float.isFinite, float == 0 || float.isNormal else { return nil }
            value = Double(float)
        case "ui8 ": guard let first = bytes.first else { return nil }; value = Double(first)
        case "ui16", "ui32":
            let size = type == "ui16" ? 2 : 4
            guard bytes.count >= size else { return nil }
            value = Double(bytes.prefix(size).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
        case "fpe2":
            guard bytes.count >= 2 else { return nil }
            value = Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        default:
            // Signed SMC fixed-point types encode the number of fractional bits in hex.
            guard type.hasPrefix("sp"), type.count == 4, bytes.count >= 2,
                  let fractionalBits = Int(String(type.last!), radix: 16) else { return nil }
            value = Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / pow(2, Double(fractionalBits))
        }
        return value.isFinite ? value : nil
    }
}
