import OSLog
enum NUMenuLog {
    static func write(_ message: String) { Logger(subsystem: "NotchUnified", category: "MenuBar").error("\(message, privacy: .public)") }
}
