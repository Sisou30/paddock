import Foundation

/// What a robot without a `modes` grid offers, as the tablet reads it (`cleaning.ts`).
enum RobotRules {
    /// The error code a robot reports, nil when none: the rule of `toRobot` in packages/core/src/domain/cleaning.ts.
    /// The Roborock error sensor says "none" when all is well.
    static func error(_ state: String?) -> String? {
        guard let state, !["none", "no_error", "unknown", "unavailable", ""].contains(state) else { return nil }
        return state
    }

    /// The levels of suction: the robot's `fan_speed_list`. "off" is no suction at all, not a cleaning level.
    static func levels(_ fanSpeeds: [String]) -> [String] { fanSpeeds.filter { $0 != "off" } }

    private static let known = ["quiet": "Silencieux", "balanced": "Équilibré", "turbo": "Turbo", "max": "Max",
                                "max_plus": "Max+", "smart_mode": "Intelligent", "custom": "Personnalisé"]

    static func levelLabel(_ id: String, _ labels: [String: String]) -> String {
        // brands spell the same speed differently ("Max+", "Smart Mode", "quiet"): one key for all of them
        let key = id.lowercased().replacingOccurrences(of: "+", with: "_plus").replacingOccurrences(of: " ", with: "_")
        return labels[id] ?? known[key] ?? id
    }

    static func startTitle(selected: Int, zone: String?, paused: Bool, hasRooms: Bool) -> String {
        if let zone { return "Nettoyer \(zone.lowercased())" }
        if selected > 0 { return "Nettoyer \(selected) pièce\(selected > 1 ? "s" : "")" }
        if paused { return "Reprendre" }
        return hasRooms ? "Nettoyer toute la maison" : "Démarrer"
    }

    static func canPause(supportedFeatures: Int?) -> Bool { (supportedFeatures ?? 0) & 4 != 0 }

    /// A reading with its unit; nil when the sensor says nothing useful.
    static func reading(_ state: String?, unit: String?) -> String? {
        guard let state, !["unknown", "unavailable", "", "none"].contains(state) else { return nil }
        return unit.map { "\(state) \($0)" } ?? state
    }
}
