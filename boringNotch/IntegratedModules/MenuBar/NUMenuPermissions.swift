// Adapted for Notch Unified from baaar. Copyright 2026 laaabs. Apache-2.0.
// Changes: namespacing, lifecycle, in-memory images and macOS 15 compatibility.
import AppKit
import ApplicationServices
import ScreenCaptureKit

enum NUMenuPermissions {
    /// Required: reading and pressing status items goes through Accessibility.
    static var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    /// Optional: without it the bar shows app icons instead of the real item images.
    static var hasScreenRecording: Bool {
        CGPreflightScreenCaptureAccess()
    }

    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func requestScreenRecording() {
        SCShareableContent.getWithCompletionHandler { _, _ in }
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openScreenRecordingSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    private static func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}
