import Foundation

@MainActor
final class NotchFileOutputPreferences {
    static let shared = NotchFileOutputPreferences()
    private static let key = "notch.fileTools.output"

    var output: OutputSettings {
        get { OutputSettings.decode(UserDefaults.standard.string(forKey: Self.key)) }
        set { UserDefaults.standard.set(newValue.stored, forKey: Self.key) }
    }
}
