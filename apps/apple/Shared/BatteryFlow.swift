import Foundation

/// Which way a battery's current runs. The same rules as `batteryFlowFromState` and `batteryFlow` of
/// `packages/core/src/domain/energy.ts`: change both.
enum BatteryFlow: Equatable {
    case charging, discharging, idle

    /// How full the battery is drawn, 0–100: against its capacity, else (a virtual one) against `batteryScaleKwh`, 100 kWh by default.
    static func level(kwh: Double, capacity: Double?, scale: Double?) -> Double {
        let full = [capacity, scale].compactMap { $0 }.first { $0 > 0 } ?? 100
        return max(0, min(100, kwh / full * 100))
    }

    /// Without a new reading for this long, a direction worked out from the level is dropped (the battery is no longer shown as moving).
    static let holdSeconds = 600.0

    /// What a sensor of paddock.yaml (`energy.batteryState`) says: `charging` or `discharging`; any other state
    /// means neither (idle, standby, full, off…). An empty or unknown state gives nil: no answer.
    static func from(state: String?) -> BatteryFlow? {
        switch state {
        case nil, "unknown", "unavailable", "": nil
        case "charging": .charging
        case "discharging": .discharging
        default: .idle
        }
    }

    /// The direction from two readings of the level: a change smaller than `tolerance` is noise, not a flow.
    /// Without an earlier reading there is no direction yet.
    static func guess(previous: Double?, current: Double, tolerance: Double = 0.02) -> BatteryFlow {
        guard let previous else { return .idle }
        let change = current - previous
        if change > tolerance { return .charging }
        if change < -tolerance { return .discharging }
        return .idle
    }
}
