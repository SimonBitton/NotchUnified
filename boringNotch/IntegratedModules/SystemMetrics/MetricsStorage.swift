// Mounted volume metadata, read-only. Driver ancestry technique adapted from Stats (MIT).
import Foundation
import IOKit
import DiskArbitration

final class MetricsStorageReader {
    private let session = DASessionCreate(kCFAllocatorDefault)
    static func candidates(_ mounted: [URL]) -> [URL] {
        var seen = Set<String>()
        return ([URL(fileURLWithPath: "/")] + mounted).compactMap { url in
            let value = url.standardizedFileURL.resolvingSymlinksInPath()
            guard value.path != "/dev", !value.path.hasPrefix("/System/Volumes/"), seen.insert(value.path).inserted else { return nil }
            return value
        }
    }
    func read() -> [MetricsVolume] {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeIsLocalKey,
            .volumeIsRemovableKey, .volumeIsInternalKey, .volumeIsReadOnlyKey, .volumeIsEncryptedKey, .volumeIsEjectableKey, .volumeLocalizedFormatDescriptionKey]
        let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) ?? []
        return Self.candidates(mounted).compactMap { url -> MetricsVolume? in
            guard let resource = try? url.resourceValues(forKeys: keys), resource.volumeIsLocal == true,
                  let total = resource.volumeTotalCapacity, let free = resource.volumeAvailableCapacity, total > 0, free >= 0 else { return nil }
            var description: [String: Any] = [:]
            var bsd: String?; var driver: String?; var medium: String?; var hardwareModel: String?; var transport: String?
            if let session, let disk = DADiskCreateFromVolumePath(nil, session, url as CFURL) {
                description = DADiskCopyDescription(disk) as? [String: Any] ?? [:]
                bsd = DADiskGetBSDName(disk).map { String(cString: $0) }
                let media = DADiskCopyIOMedia(disk)
                if media != 0 {
                    defer { IOObjectRelease(media) }
                    if let entry = Self.physicalDriver(media) {
                        defer { IOObjectRelease(entry) }
                        var id: UInt64 = 0
                        if IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS { driver = String(id) }
                        var parent: io_registry_entry_t = 0
                        if IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) == KERN_SUCCESS {
                            defer { IOObjectRelease(parent) }
                            var raw: Unmanaged<CFMutableDictionary>?
                            if IORegistryEntryCreateCFProperties(parent, &raw, nil, 0) == KERN_SUCCESS,
                               let properties = raw?.takeRetainedValue() as? [String: Any] {
                                let device = properties["Device Characteristics"] as? [String: Any]
                                medium = device?["Medium Type"] as? String
                                hardwareModel = device?["Product Name"] as? String
                                transport = (properties["Protocol Characteristics"] as? [String: Any])?["Physical Interconnect"] as? String
                            }
                        }
                    }
                }
            }
            let connection = description[kDADiskDescriptionDeviceProtocolKey as String] as? String ?? transport
            let uuid = url.path
            let volumeID: String
            if let cfUUID = description[kDADiskDescriptionVolumeUUIDKey as String], CFGetTypeID(cfUUID as CFTypeRef) == CFUUIDGetTypeID() {
                volumeID = (CFUUIDCreateString(nil, (cfUUID as! CFUUID)) as String) + ":" + url.path
            } else { volumeID = (bsd ?? uuid) + ":" + url.path }
            var volume = MetricsVolume(id: volumeID, name: resource.volumeName ?? url.lastPathComponent, total: Double(total), free: Double(free))
            volume.path = url.path
            volume.internalDevice = description[kDADiskDescriptionDeviceInternalKey as String] as? Bool ?? resource.volumeIsInternal
            volume.connection = connection
            volume.format = description[kDADiskDescriptionVolumeKindKey as String] as? String ?? resource.volumeLocalizedFormatDescription
            volume.model = (description[kDADiskDescriptionDeviceModelKey as String] as? String ?? hardwareModel)?.trimmingCharacters(in: .whitespacesAndNewlines)
            volume.bsdName = bsd
            volume.readOnly = resource.volumeIsReadOnly
            volume.encrypted = description[kDADiskDescriptionMediaEncryptedKey as String] as? Bool ?? resource.volumeIsEncrypted
            volume.ejectable = resource.volumeIsEjectable ?? description[kDADiskDescriptionMediaEjectableKey as String] as? Bool
            volume.removable = description[kDADiskDescriptionMediaRemovableKey as String] as? Bool ?? resource.volumeIsRemovable
            volume.virtual = connection == "Virtual Interface" || transport == "Virtual Interface"
            volume.driverID = volume.virtual ? nil : driver
            if let medium { volume.solidState = medium.lowercased().contains("solid") ? true : (medium.lowercased().contains("rotational") ? false : nil) }
            return volume
        }.sorted { left, right in
            if left.path == "/" { return true }; if right.path == "/" { return false }
            if left.isExternal != right.isExternal { return left.isExternal }
            return left.name.localizedStandardCompare(right.name) == .orderedAscending
        }
    }
    private static func physicalDriver(_ media: io_registry_entry_t) -> io_registry_entry_t? {
        IOObjectRetain(media)
        var entries = [media], seen = Set<UInt64>(), drivers: [io_registry_entry_t] = []
        defer { entries.forEach { IOObjectRelease($0) } }
        var index = 0
        while index < entries.count {
            let entry = entries[index]; index += 1
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS else { return nil }
            if !seen.insert(id).inserted { continue }
            guard seen.count <= 256 else { return nil }
            if IOObjectConformsTo(entry, "IOBlockStorageDriver") != 0 { drivers.append(entry); continue }
            var iterator: io_iterator_t = 0
            guard IORegistryEntryGetParentIterator(entry, kIOServicePlane, &iterator) == KERN_SUCCESS else { return nil }
            defer { IOObjectRelease(iterator) }
            while case let parent = IOIteratorNext(iterator), parent != 0 { entries.append(parent) }
            guard IOIteratorIsValid(iterator) != 0 else { return nil }
        }
        // Multiple physical backings are ambiguous: never assign another disk's activity.
        guard drivers.count == 1, let driver = drivers.first else { return nil }
        IOObjectRetain(driver)
        return driver
    }
}
