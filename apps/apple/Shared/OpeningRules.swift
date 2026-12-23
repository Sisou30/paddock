import Foundation

/// Doors and windows (`home.openings`), the same rules as the tablet (`core/domain/openings.ts`).
enum OpeningRules {
    enum State: Int { case open, unknown, closed }

    static func state(_ raw: String?) -> State {
        guard let raw, raw != "unknown", raw != "unavailable" else { return .unknown }
        return raw == "on" ? .open : .closed
    }

    /// `window`, and everything else is a door.
    static func isWindow(_ deviceClass: String?) -> Bool { deviceClass == "window" }

    /// Every person is known to be away: someone who cannot be located may be at home.
    static func nobodyHome(_ states: [String?]) -> Bool {
        !states.isEmpty && states.allSatisfy { s in
            guard let s else { return false }
            return s != "home" && s != "unknown" && s != "unavailable"
        }
    }
}
