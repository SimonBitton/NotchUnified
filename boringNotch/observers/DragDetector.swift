//
//  DragDetector.swift
//  boringNotch
//
//  Created by Alexander on 2025-11-20.
//

import Cocoa
import UniformTypeIdentifiers

final class DragDetector {
    static let activationDelay: Duration = .milliseconds(300)

    static func activationSize(for closedNotchSize: CGSize) -> CGSize {
        CGSize(width: closedNotchSize.width + 16, height: max(28, closedNotchSize.height + 12))
    }

    var onDragDwell: (@MainActor () -> Void)?

    private var mouseDownMonitor: Any?
    private var mouseDraggedMonitor: Any?
    private var mouseUpMonitor: Any?

    private var pasteboardChangeCount: Int = -1
    private var isDragging: Bool = false
    private var isContentDragging: Bool = false
    private var hasEnteredNotchRegion: Bool = false
    private var dwellTask: Task<Void, Never>?

    private let notchRegion: CGRect
    private let dragPasteboard = NSPasteboard(name: .drag)

    init(notchRegion: CGRect) {
        self.notchRegion = notchRegion
    }

    // MARK: - Private Helpers
    
    /// Checks if the drag pasteboard contains valid content types that can be dropped on the shelf
    private func hasValidDragContent() -> Bool {
        let validTypes: [NSPasteboard.PasteboardType] = [
            .fileURL,
            NSPasteboard.PasteboardType(UTType.url.identifier),
            .string
        ]
        return dragPasteboard.types?.contains(where: validTypes.contains) ?? false
    }

    func startMonitoring() {
        stopMonitoring()

        // Track pasteboard to detect content drag
        mouseDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            guard let self = self else { return }
            self.cancelDwell()
            self.pasteboardChangeCount = self.dragPasteboard.changeCount
            self.isDragging = true
            self.isContentDragging = false
        }

        // Track drag movement and notch region intersection
        mouseDraggedMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged]) { [weak self] _ in
            guard let self = self else { return }
            guard self.isDragging else { return }

            let newContent = self.dragPasteboard.changeCount != self.pasteboardChangeCount
            
            // Detect if actual content is being dragged AND it's valid content
            if newContent && !self.isContentDragging && self.hasValidDragContent() {
                self.isContentDragging = true
            }

            guard self.isContentDragging else { return }
            let containsMouse = self.notchRegion.contains(NSEvent.mouseLocation)
            if containsMouse && !self.hasEnteredNotchRegion {
                self.hasEnteredNotchRegion = true
                self.dwellTask = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: Self.activationDelay) }
                    catch { return }
                    guard let self, !Task.isCancelled,
                          NSEvent.pressedMouseButtons & 1 != 0,
                          self.notchRegion.contains(NSEvent.mouseLocation) else { return }
                    self.onDragDwell?()
                }
            } else if !containsMouse && self.hasEnteredNotchRegion {
                self.cancelDwell()
            }
        }

        mouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] _ in
            guard let self = self else { return }
            guard self.isDragging else { return }
            
            self.isDragging = false
            self.isContentDragging = false
            self.cancelDwell()
            self.pasteboardChangeCount = -1
        }
    }

    func stopMonitoring() {
        [mouseDownMonitor, mouseDraggedMonitor, mouseUpMonitor].forEach { monitor in
            if let monitor = monitor {
                NSEvent.removeMonitor(monitor)
            }
        }
        mouseDownMonitor = nil
        mouseDraggedMonitor = nil
        mouseUpMonitor = nil
        isDragging = false
        isContentDragging = false
        cancelDwell()
    }

    private func cancelDwell() {
        dwellTask?.cancel()
        dwellTask = nil
        hasEnteredNotchRegion = false
    }

    deinit {
        stopMonitoring()
    }
}
