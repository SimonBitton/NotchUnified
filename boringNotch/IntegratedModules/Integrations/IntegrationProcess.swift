import Foundation
import Darwin

protocol IntegrationCommandRunning: Sendable {
    func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data
}

/// No shell, no stdin, no logged output or stderr. Files avoid pipe deadlocks.
struct IntegrationProcess: IntegrationCommandRunning {
    func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        try await execute(executable, arguments: arguments, input: nil, timeout: timeout)
    }
    func runWithInput(_ executable: URL, arguments: [String], input: Data, timeout: TimeInterval) async throws -> Data {
        guard input.count <= 65_536 else { throw IntegrationError.outputLimit }
        return try await execute(executable, arguments: arguments, input: input, timeout: timeout)
    }
    private func execute(_ executable: URL, arguments: [String], input: Data?, timeout: TimeInterval) async throws -> Data {
        let worker = Task.detached(priority: .utility) {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: directory) }
            let file = directory.appendingPathComponent("output")
            FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            let output = try FileHandle(forWritingTo: file)
            defer { try? output.close() }
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            var inputHandle: FileHandle?
            if let input {
                let inputFile = directory.appendingPathComponent("input")
                FileManager.default.createFile(atPath: inputFile.path, contents: input, attributes: [.posixPermissions: 0o600])
                inputHandle = try FileHandle(forReadingFrom: inputFile)
                process.standardInput = inputHandle
            } else { process.standardInput = FileHandle.nullDevice }
            defer { try? inputHandle?.close() }
            try Task.checkCancellation()
            try process.run()
            defer { Self.stop(process) }
            let deadline = Date().addingTimeInterval(timeout)
            while process.isRunning {
                try Task.checkCancellation()
                if Date() >= deadline { throw IntegrationError.timeout }
                let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue ?? 0
                if size > 2_000_000 { throw IntegrationError.outputLimit }
                try await Task.sleep(for: .milliseconds(100))
            }
            try Task.checkCancellation()
            let data = try Data(contentsOf: file)
            guard data.count <= 2_000_000 else { throw IntegrationError.outputLimit }
            guard process.terminationStatus == 0 else { throw IntegrationError.commandFailed(process.terminationStatus, data) }
            return data
        }
        return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    }
    private static func stop(_ process: Process) {
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.2)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        // Foundation reaps its child asynchronously. waitUntilExit() can hang after
        // an async task resumes on a different worker, even when the child is gone.
    }

}
