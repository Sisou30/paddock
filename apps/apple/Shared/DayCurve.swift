import Foundation

/// The half hours a day chart can draw: those that hold a measure.
enum DayCurve {
    struct Point: Equatable {
        let slot: Int
        /// what the slot's kWh were measured over, to turn them into an average power
        let hours: Double
        /// where to draw it, in seconds since midnight: its middle, or the last measure while it runs
        let at: TimeInterval
    }

    /// `upTo`: the end of the last measure, in seconds since midnight.
    static func points(upTo: TimeInterval) -> [Point] {
        let end = min(max(upTo, 0), 86_400)
        return (0..<48).compactMap { i in
            let start = Double(i) * 1800
            guard start < end else { return nil }
            let full = end >= start + 1800
            return Point(slot: i, hours: (full ? 1800 : end - start) / 3600, at: full ? start + 900 : end)
        }
    }
}
