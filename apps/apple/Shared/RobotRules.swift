import Foundation

/// What a robot without a `modes` grid offers, as the tablet reads it (`cleaning.ts`).
enum RobotRules {
    /// The levels of suction: the robot's `fan_speed_list`. "off" is no suction at all, not a cleaning level.
    static func levels(_ fanSpeeds: [String]) -> [String] { fanSpeeds.filter { $0 != "off" } }

    private static let known = ["quiet": "Silencieux", "balanced": "Équilibré", "turbo": "Turbo", "max": "Max",
                                "max_plus": "Max+", "smart_mode": "Intelligent", "custom": "Personnalisé"]

    static func levelLabel(_ id: String, _ labels: [String: String]) -> String {
        // brands spell the same speed differently ("Max+", "Smart Mode", "quiet"): one key for all of them
        let key = id.lowercased().replacingOccurrences(of: "+", with: "_plus").replacingOccurrences(of: " ", with: "_")
        return labels[id] ?? known[key] ?? id
    }

    /// A reading with its unit; nil when the sensor says nothing useful.
    static func reading(_ state: String?, unit: String?) -> String? {
        guard let state, !["unknown", "unavailable", "", "none"].contains(state) else { return nil }
        return unit.map { "\(state) \($0)" } ?? state
    }
}
