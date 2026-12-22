import Foundation

/// Ties a notification about a camera to what was recorded of it.
enum EventMatch {
    /// The recordings' folder is the camera's name as the integration spells it ("Porte_d_entrée").
    static func sameCamera(folder: String, names: [String]) -> Bool {
        func plain(_ s: String) -> String { String(s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }) }
        let f = plain(folder)
        return !f.isEmpty && names.contains { plain($0) == f }
    }

    /// The event closest to the notification: its picture may be named a little before, a recording a while after.
    static func nearest(_ dates: [Date], to sent: Date) -> Int? {
        dates.indices
            .filter { (-90...180).contains(dates[$0].timeIntervalSince(sent)) }
            .min { abs(dates[$0].timeIntervalSince(sent)) < abs(dates[$1].timeIntervalSince(sent)) }
    }
}
