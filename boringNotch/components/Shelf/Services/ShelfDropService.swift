//
//  ShelfDropService.swift
//  boringNotch
//
//  Created by Alexander on 2025-09-26.
//

import AppKit
import Foundation
import UniformTypeIdentifiers

struct ShelfDropService {
    static func prepareLoad(from providers: [NSItemProvider]) -> () async -> [ShelfItem] {
        let requests = providers.map { provider in
            // A SwiftUI drop grants access to the original provider only during its callback.
            let fileURLs = AsyncStream<URL> { continuation in
                let type = UTType.fileURL.identifier
                guard provider.hasItemConformingToTypeIdentifier(type) else {
                    continuation.finish()
                    return
                }
                provider.loadFileURL(typeIdentifier: type) { url in
                    if let url { continuation.yield(url) }
                    continuation.finish()
                }
            }
            return (provider, fileURLs)
        }
        return {
            var results: [ShelfItem] = []
            for (provider, fileURLs) in requests {
                var iterator = fileURLs.makeAsyncIterator()
                if let item = await processProvider(provider, fileURL: await iterator.next()) {
                    results.append(item)
                }
            }
            return results
        }
    }
    
    private static func processProvider(_ provider: NSItemProvider, fileURL: URL?) async -> ShelfItem? {
        if let fileURL {
            if let bookmark = createBookmark(for: fileURL) {
                return await ShelfItem(kind: .file(bookmark: bookmark), isTemporary: false)
            }
            return nil
        }
        
        if let url = await provider.extractURL() {
            if url.isFileURL {
                if let bookmark = createBookmark(for: url) {
                    return await ShelfItem(kind: .file(bookmark: bookmark), isTemporary: false)
                }
            } else {
                return await ShelfItem(kind: .link(url: url), isTemporary: false)
            }
            return nil
        }
        
        if let text = await provider.extractText() {
            return await ShelfItem(kind: .text(string: text), isTemporary: false)
        }
        
        if let data = await provider.loadData() {
            if let tempDataURL = await TemporaryFileStorageService.shared.createTempFile(for: .data(data, suggestedName: provider.suggestedName)),
               let bookmark = createBookmark(for: tempDataURL) {
                return await ShelfItem(kind: .file(bookmark: bookmark), isTemporary: true)
            }
            return nil
        }
        
        if let fileURL = await provider.extractItem() {
            if let bookmark = createBookmark(for: fileURL) {
                return await ShelfItem(kind: .file(bookmark: bookmark), isTemporary: false)
            }
        }
        
        return nil
    }
    
    private static func createBookmark(for url: URL) -> Data? {
        return (try? Bookmark(url: url))?.data
    }
}

