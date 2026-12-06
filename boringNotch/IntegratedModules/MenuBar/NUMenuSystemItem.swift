// Adapted from baaar. Copyright 2026 laaabs. Apache-2.0.
import Foundation
enum NUMenuSystemItem: Int, CaseIterable, Sendable {
    case battery = 0
    case bluetooth = 1
    case clock = 2
    case displays = 3
    case keyboard = 4
    case sound = 5
    case wifi = 6
    case screenMirroring = 7
    case controlCenter = 8

    /// The key used in place of a bundle identifier wherever apps and system items mix.
    var key: String {
        "system.\(self)"
    }

    init?(key: String) {
        guard let item = Self.allCases.first(where: { $0.key == key }) else { return nil }
        self = item
    }

    var symbolName: String {
        switch self {
        case .battery: "battery.75percent"
        case .bluetooth: "wave.3.right"
        case .clock: "clock"
        case .displays: "sun.max"
        case .keyboard: "light.max"
        case .sound: "speaker.wave.2.fill"
        case .wifi: "wifi"
        case .screenMirroring: "rectangle.on.rectangle"
        case .controlCenter: "switch.2"
        }
    }

    var title: String {
        switch self {
        case .battery: String(localized: "Battery", comment: "Apple menu bar item")
        case .bluetooth: String(localized: "Bluetooth", comment: "Apple menu bar item")
        case .clock: String(localized: "Clock", comment: "Apple menu bar item")
        case .displays: String(localized: "Displays", comment: "Apple menu bar item")
        case .keyboard: String(localized: "Keyboard Brightness", comment: "Apple menu bar item")
        case .sound: String(localized: "Sound", comment: "Apple menu bar item")
        case .wifi: String(localized: "Wi-Fi", comment: "Apple menu bar item")
        case .screenMirroring: String(localized: "Screen Mirroring", comment: "Apple menu bar item")
        case .controlCenter: String(localized: "Control Center", comment: "Apple menu bar item")
        }
    }
}
