import Foundation

@main
struct BatteryEstimateChecks {
    static func main() {
        func estimate(_ plugged: Bool = false, _ charging: Bool = false, _ level: Float = 64,
                      empty: Int? = nil, full: Int? = nil, available: Bool = true) -> BatteryTimeEstimate {
            .resolve(available: available, pluggedIn: plugged, charging: charging,
                     percentage: level, minutesToEmpty: empty, minutesToFull: full)
        }
        precondition(estimate(empty: 399) == .remaining(399))
        precondition(estimate(empty: 399).compactText == "≈ 6 h 39")
        precondition(estimate(true, true, full: 80) == .charging(80))
        precondition(estimate(true, true, full: 80).detailText == "100 % dans environ 1 h 20")
        precondition(estimate(true, false, 100, full: 90) == .full)
        precondition(estimate(true, true, 100, full: 90) == .full)
        precondition(estimate(true, false, 80, empty: 399, full: 90) == .paused)
        precondition(estimate(true, false, 30, full: 90) == .paused)
        precondition(estimate(true, true, full: -1) == .calculating)
        precondition(estimate(true, true, full: 0) == .calculating)
        precondition(estimate(empty: -1, full: 80) == .calculating)
        precondition(estimate(empty: 0) == .calculating)
        precondition(estimate(empty: nil) == .calculating)
        precondition(estimate(empty: 42, available: false) == .unavailable)
        precondition(estimate(empty: 60).compactText == "≈ 1 h")
        precondition(estimate(empty: 1).compactText == "≈ 1 min")
        precondition(BatteryTimeEstimate.minutes(fromSeconds: -1) == nil)
        precondition(BatteryTimeEstimate.minutes(fromSeconds: -2) == nil)
        precondition(BatteryTimeEstimate.minutes(fromSeconds: .infinity) == nil)
        precondition(BatteryTimeEstimate.minutes(fromSeconds: .nan) == nil)
        precondition(BatteryTimeEstimate.minutes(fromSeconds: 3901) == 66)
        print("Battery estimates: 21 checks passed")
    }
}
