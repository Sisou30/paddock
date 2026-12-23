import Foundation

/// Where the consumption comes from, stacked under its line (direct sun, then battery, then grid), and what goes into
/// the battery, above the direct sun: `sourceBands` of packages/core/src/domain/energy.ts.
enum EnergySources {
    enum ID: String, CaseIterable { case sun, fromBattery, grid, toBattery }
    struct Band: Equatable {
        let id: ID
        /// the bottom and the top of the area, 48 half hours, kWh
        let low: [Double], high: [Double]
        /// what it adds up to today
        let kwh: Double
    }

    /// nil: the home has no sensor for this source, which is then left out.
    static func bands(green: [Double]?, discharge: [Double]?, charge: [Double]?, grid: [Double]) -> [Band] {
        let zero = [Double](repeating: 0, count: 48)
        let sun = green ?? zero, out = discharge ?? zero
        let add = { (a: [Double], b: [Double]) in zip(a, b).map { $0 + $1 } }
        let band = { (id: ID, part: [Double], low: [Double]) in Band(id: id, low: low, high: add(low, part), kwh: part.reduce(0, +)) }
        var bands: [Band] = []
        if let charge { bands.append(band(.toBattery, charge, sun)) }
        if green != nil { bands.append(band(.sun, sun, zero)) }
        if discharge != nil { bands.append(band(.fromBattery, out, sun)) }
        if grid.reduce(0, +) > 0 { bands.append(band(.grid, grid, add(sun, out))) }
        return bands
    }
}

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
