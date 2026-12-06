import AppKit
import Security
import ApplicationServices

@MainActor
enum NotchPermissionDiagnostics {
    static var otherInstances: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "local.simon.notchunified")
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated }
    }

    static var identitySummary: String {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return "Signature indisponible" }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else {
            return "Signature indisponible"
        }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let info = information as? [String: Any] else { return "Signature indisponible" }
        let flags = info[kSecCodeInfoFlags as String] as? UInt32 ?? 0
        return flags & 2 != 0
            ? "Signature ad hoc · une recompilation peut nécessiter une nouvelle autorisation."
            : "Signature avec certificat · utilisez cette installation dans les réglages macOS."
    }

    // Explicit, read-only diagnostic entry point for verification from this
    // application's own signed process, never from a CLI impersonating it.
    static func writeReportIfRequested() {
        guard let index = CommandLine.arguments.firstIndex(of: "--permission-report"),
              CommandLine.arguments.indices.contains(index + 1) else { return }
        Task {
            var states: [String: String] = [:]
            for access in NotchPermissionsSettings.Access.allCases {
                states[access.rawValue] = await access.status().label
            }
            writeReport(states)
        }
        if CommandLine.arguments.contains("--show-permissions") {
            DispatchQueue.main.async { SettingsWindowController.shared.showPermissions() }
        }
    }

    static func writeReport(_ states: [String: String]) {
        guard let index = CommandLine.arguments.firstIndex(of: "--permission-report"),
              CommandLine.arguments.indices.contains(index + 1) else { return }
        let url = URL(fileURLWithPath: CommandLine.arguments[index + 1])
        let report: [String: Any] = [
            "bundleID": Bundle.main.bundleIdentifier ?? "",
            "path": Bundle.main.bundleURL.path,
            "pid": ProcessInfo.processInfo.processIdentifier,
            "sampledAt": Date().timeIntervalSince1970,
            "accessibilityTrusted": AXIsProcessTrusted(),
            "signature": identitySummary,
            "otherInstances": otherInstances.count,
            "permissions": states
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
    }
}
