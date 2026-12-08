import Foundation

/// Un état Home Assistant (`state_changed` / `get_states`).
struct HAEntity: Identifiable {
    let id: String
    var state: String
    var attributes: [String: Any]
    var lastChanged: Date?
    var lastUpdated: Date?

    init(id: String, state: String, attributes: [String: Any] = [:], lastChanged: Date? = nil, lastUpdated: Date? = nil) {
        self.id = id; self.state = state; self.attributes = attributes; self.lastChanged = lastChanged; self.lastUpdated = lastUpdated
    }

    init?(json: [String: Any]) {
        guard let id = json["entity_id"] as? String else { return nil }
        self.id = id
        self.state = json["state"] as? String ?? "unknown"
        self.attributes = json["attributes"] as? [String: Any] ?? [:]
        self.lastChanged = HADate.parse(json["last_changed"] as? String)
        self.lastUpdated = HADate.parse(json["last_updated"] as? String)
    }

    var name: String { attributes["friendly_name"] as? String ?? id }
    var isOn: Bool { state == "on" }
    var available: Bool { state != "unavailable" && state != "unknown" }
    var number: Double? { Double(state) }
    var domain: String { String(id.split(separator: ".").first ?? "") }

    func string(_ k: String) -> String? { attributes[k] as? String }
    func double(_ k: String) -> Double? {
        if let n = attributes[k] as? NSNumber { return n.doubleValue }
        if let s = attributes[k] as? String { return Double(s) }
        return nil
    }
    func int(_ k: String) -> Int? { double(k).map { Int($0) } }
    func bool(_ k: String) -> Bool? { attributes[k] as? Bool }
    func strings(_ k: String) -> [String] { attributes[k] as? [String] ?? [] }
    func date(_ k: String) -> Date? { HADate.parse(attributes[k] as? String) }

    /// Titre réellement en lecture : écarte les faux titres (identifiant d'appli comme
    /// « com.apple.tvairplayd » que les HomePod renvoient pour une session AirPlay vide).
    var mediaTitle: String? {
        guard let t = string("media_title")?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        if t == string("app_id") || t.wholeMatch(of: #/(com|net|org|io)\.[A-Za-z0-9_.-]+/#) != nil { return nil }
        return t
    }
}

enum HADate {
    private static let f1: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    private static let f2: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()
    private static let day: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    static func parse(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        return f1.date(from: s) ?? f2.date(from: s) ?? day.date(from: s)
    }
    static func iso(_ d: Date) -> String { f2.string(from: d) }
}
