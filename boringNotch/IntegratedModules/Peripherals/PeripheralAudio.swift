import CoreAudio
import Foundation

enum PeripheralAudio {
    enum Direction: String, CaseIterable, Identifiable {
        case output = "Sortie audio"
        case input = "Entrée audio"

        var id: Self { self }

        var scope: AudioObjectPropertyScope {
            self == .output ? kAudioDevicePropertyScopeOutput : kAudioDevicePropertyScopeInput
        }

        var selector: AudioObjectPropertySelector {
            self == .output ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
        }
    }

    struct Device: Identifiable {
        let id: AudioDeviceID
        let name: String
    }

    static func devices(for direction: Direction) -> [Device] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var devices = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &devices, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
        guard !ids.isEmpty else { return [] }
        let status = ids.withUnsafeMutableBytes { bytes in
            AudioObjectGetPropertyData(system, &devices, 0, nil, &size, bytes.baseAddress!)
        }
        guard status == noErr else { return [] }

        return ids.prefix(Int(size) / MemoryLayout<AudioDeviceID>.stride).compactMap { id in
            var streams = address(kAudioDevicePropertyStreams, scope: direction.scope)
            var streamSize: UInt32 = 0
            guard id != kAudioObjectUnknown,
                  AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize) == noErr,
                  streamSize > 0 else { return nil }

            var nameAddress = address(kAudioObjectPropertyName)
            var name: Unmanaged<CFString>?
            var size = UInt32(MemoryLayout.size(ofValue: name))
            guard AudioObjectGetPropertyData(id, &nameAddress, 0, nil, &size, &name) == noErr,
                  let name else { return nil }
            return Device(id: id, name: name.takeRetainedValue() as String)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func current(_ direction: Direction) -> AudioDeviceID {
        var property = address(direction.selector)
        var value = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: value))
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &property, 0, nil, &size, &value)
        return status == noErr ? value : AudioDeviceID(kAudioObjectUnknown)
    }

    static func select(_ device: AudioDeviceID, for direction: Direction) -> OSStatus {
        var property = address(direction.selector)
        var value = device
        return AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &property, 0, nil, UInt32(MemoryLayout.size(ofValue: value)), &value
        )
    }

    static func updates() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let selectors = [kAudioHardwarePropertyDevices, Direction.input.selector, Direction.output.selector]
            let listener: AudioObjectPropertyListenerBlock = { _, _ in continuation.yield(()) }
            let system = AudioObjectID(kAudioObjectSystemObject)
            let registered = selectors.filter { selector in
                var property = address(selector)
                return AudioObjectAddPropertyListenerBlock(system, &property, .main, listener) == noErr
            }
            continuation.onTermination = { _ in
                for selector in registered {
                    var property = address(selector)
                    AudioObjectRemovePropertyListenerBlock(system, &property, .main, listener)
                }
            }
            continuation.yield(())
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
