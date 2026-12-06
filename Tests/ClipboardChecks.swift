import AppKit

@main struct ClipboardChecks {
    @MainActor static func main() throws {
        let suite = "NotchClipboardChecks.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let board = NSPasteboard.withUniqueName()
        defer { defaults.removePersistentDomain(forName: suite); board.releaseGlobally() }
        let monitor = ClipboardMonitor(userDefaults: defaults, pasteboard: board)
        precondition(!monitor.isMonitoring)
        monitor.start()
        defer { monitor.stop() }
        func copy(_ text: String) {
            board.clearContents()
            board.setString(text, forType: .string)
            monitor.checkPasteboard()
        }
        copy("favorite")
        monitor.toggleFavorite(monitor.items[0])
        copy("favorite")
        precondition(monitor.items.count == 1 && monitor.items[0].isFavorite)
        monitor.setMaxItems(10)
        for index in 0..<20 { copy("text \(index)") }
        precondition(monitor.items.count == 10 && monitor.items.contains { $0.content == "favorite" })
        monitor.setMaxItems(15)
        for index in 20..<35 { copy("text \(index)") }
        precondition(monitor.items.count == 15)
        let file = URL(fileURLWithPath: "/tmp/example.txt")
        board.clearContents()
        board.writeObjects([file as NSURL])
        monitor.checkPasteboard()
        let captured = monitor.items[0]
        precondition(captured.type == .file && captured.preview == "example.txt")
        precondition(monitor.copyToPasteboard(captured))
        precondition((board.readObjects(forClasses: [NSURL.self]) as? [URL])?.first == file)
        let count = monitor.items.count
        monitor.checkPasteboard()
        precondition(monitor.items.count == count)
        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor.red.setFill()
        CGRect(x: 0, y: 0, width: 4, height: 4).fill()
        image.unlockFocus()
        let png = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        let item = ClipboardItem(id: UUID(), content: "image:" + png.base64EncodedString(), type: .image, timestamp: Date(), isFavorite: false)
        precondition(monitor.copyToPasteboard(item))
        precondition(NSImage(data: board.data(forType: .tiff)!) != nil)
        precondition(item.preview == "Image copiée")
        monitor.stop()
        copy("should not be captured")
        precondition(!monitor.items.contains { $0.content == "should not be captured" })
        let reloaded = ClipboardMonitor(userDefaults: defaults, pasteboard: board)
        precondition(reloaded.items == monitor.items && !reloaded.isMonitoring)
        print("PASS: clipboard deduplication, favorites, live limit changes, file/image round trip, self-copy suppression, pause and persistence on isolated pasteboard")
    }
}
