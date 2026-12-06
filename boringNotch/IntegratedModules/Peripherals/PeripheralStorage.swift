import AppKit

enum PeripheralStorage {
    static func volumes() -> [MetricsVolume] {
        MetricsStorageReader().read().filter { $0.isExternal && $0.path != "/" }
    }

    static func mountedURL(for volume: MetricsVolume) throws -> URL {
        guard let current = volumes().first(where: { $0.id == volume.id && $0.path == volume.path }),
              current.bsdName == volume.bsdName else {
            throw CocoaError(.fileNoSuchFile)
        }
        return URL(fileURLWithPath: current.path, isDirectory: true)
    }

    static func copy(_ source: URL, to volume: MetricsVolume) throws {
        let destination = try mountedURL(for: volume)
        let target = destination.appendingPathComponent(source.lastPathComponent)
        let staging = destination.appendingPathComponent(".notch-copy-\(UUID().uuidString)")
        let sourcePath = source.resolvingSymlinksInPath().standardizedFileURL.path
        guard sourcePath != destination.path, !staging.path.hasPrefix(sourcePath.hasSuffix("/") ? sourcePath : sourcePath + "/") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }

        let manager = FileManager.default
        defer { try? manager.removeItem(at: staging) }
        try manager.copyItem(at: source, to: staging)
        try manager.moveItem(at: staging, to: target)
    }
}
