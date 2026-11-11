import Foundation
import Testing
import WhatCableCore
import WhatCableDarwinBackend

@Suite("Local macOS backend") struct LiveSnapshotTests {
    @MainActor @Test func snapshotRendersValidJSON() async throws {
        let snapshot = try await DarwinSnapshotProvider().snapshot()
        let context = CableSnapshotContext(snapshot: snapshot)
        #expect(context.portContexts.count == snapshot.ports.count)
        let json = try JSONFormatter.render(ports: snapshot.ports, sources: snapshot.powerSources, identities: snapshot.identities, showRaw: true, adapter: snapshot.adapter, thunderboltSwitches: snapshot.thunderboltSwitches, usbDevices: snapshot.usbDevices, displayPorts: snapshot.displayPorts)
        let object = try JSONSerialization.jsonObject(with: Data(json.utf8))
        #expect(object is [String: Any])
        print("macOS live snapshot: \(snapshot.ports.count) ports, \(snapshot.usbDevices.count) USB devices; JSON valid")
    }
}
