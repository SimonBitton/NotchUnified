import Foundation

enum OpenShelfImport {
    private struct Store: Decodable {
        let shelves: [Shelf]
    }

    private struct Shelf: Decodable {
        let items: [Item]
    }

    private struct Item: Decodable {
        let path: String
        let bookmark: Data?

        var url: URL {
            if let bookmark {
                var stale = false
                if let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &stale),
                   FileManager.default.fileExists(atPath: resolved.path) {
                    return resolved
                }
            }
            return URL(fileURLWithPath: path)
        }
    }

    static var defaultURL: URL {
        URL.applicationSupportDirectory.appendingPathComponent("OpenShelf/shelves.json")
    }

    static func read(from url: URL) throws -> (files: [URL], missing: Int) {
        let store = try JSONDecoder().decode(Store.self, from: Data(contentsOf: url))
        let items = store.shelves.flatMap(\.items)
        var seen = Set<URL>()
        var files: [URL] = []
        var missing = 0

        for item in items {
            let url = item.url.standardizedFileURL
            guard seen.insert(url).inserted else { continue }
            if FileManager.default.fileExists(atPath: url.path) {
                files.append(url)
            } else {
                missing += 1
            }
        }
        return (files, missing)
    }
}
