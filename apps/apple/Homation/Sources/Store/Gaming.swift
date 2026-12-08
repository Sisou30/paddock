import Foundation

// Jeux vidéo : console (PlayStation Network + ps5-mqtt), parties tirées de l'historique « lecture en cours »,
// fiches de jeux (RAWG pour les crédits et les notes, Wikipédia pour la description, Wikidata pour les bandes-annonces).
// Même logique que la tablette (packages/core/src/domain/gaming.ts et gameinfo.ts).

enum OnlineStatus { case online, away, app, offline }
enum ConsolePower { case on, standby, unknown }

struct GameConsole {
    var power: ConsolePower
    var status: OnlineStatus?
    /// jeu en cours
    var game: (title: String, picture: String?, since: Date?)?
    var onlineId: String
    var avatar: String?
    var level: Double?
    var plus: Bool
    var lastOnline: Date?
}

struct GameSession: Hashable {
    let title: String
    let start: Date
    /// nil = toujours en cours
    var end: Date?
    func duration(_ now: Date) -> TimeInterval { (end ?? now).timeIntervalSince(start) }
}

struct GameInfo: Codable {
    var name: String
    var developers: [String] = []
    var publishers: [String] = []
    var genres: [String] = []
    /// AAAA-MM-JJ
    var released: String?
    var metacritic: Int?
    /// joueurs RAWG, sur 5
    var rating: Double?
    var ratings: Int = 0
    var description = ""
    var wikipediaURL: String?
    var rawgURL: String?
    var image: String?
    var screenshots: [String] = []
    var esrb: String?
    var playtime: Int?
    var trailers: [String] = []
    var fetchedAt = Date()
}

/// Fiche complète d'un jeu ouvert depuis une liste.
struct GamePage: Codable {
    var id: Int
    var info: GameInfo
    var tba: Bool
    var platforms: [String]
    var shots: [Shot]
    struct Shot: Codable, Hashable { let thumb: String; let large: String }
}

struct ListedGame: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let released: String?
    let tba: Bool
    let metacritic: Int?
    let rating: Double?
    let ratings: Int
    let image: String?
}

struct GameShelves: Codable {
    var upcoming: [ListedGame]
    var bestRated: [ListedGame]
    var at: Date
}

enum Games {
    private static let notAGame: Set<String> = ["", "unknown", "unavailable", "none", "null"]
    private static func known(_ e: HAEntity?) -> Bool { e.map { $0.available } ?? false }

    static func onlineStatus(_ e: HAEntity?) -> OnlineStatus? {
        guard let e, known(e) else { return nil }
        let s = e.state.lowercased()
        if s.contains("app") { return .app }
        if s.contains("away") || s.contains("busy") { return .away }
        if s.hasPrefix("online") { return .online }
        return .offline
    }

    static func console(_ e: (String) -> HAEntity?) -> GameConsole {
        let media = e(HomeConfig.PS5.console), power = e(HomeConfig.PS5.power), now = e(HomeConfig.PS5.nowPlaying)
        let status = onlineStatus(e(HomeConfig.PS5.status))
        let fromSensor = known(now) ? now!.state : ""
        let title = media?.string("media_title").flatMap { $0.isEmpty ? nil : $0 } ?? fromSensor
        let playing = !title.isEmpty && (media?.state == "playing" || (media == nil && status == .online))
        let p: ConsolePower = known(power) ? (power!.state == "on" ? .on : .standby)
            : media.map { ["on", "playing", "idle", "paused"].contains($0.state) } == true ? .on
            : status != nil ? .standby : .unknown
        let last = e(HomeConfig.PS5.lastOnline)
        return GameConsole(
            power: p, status: status,
            game: playing ? (title, media?.string("entity_picture"), media?.lastChanged) : nil,
            onlineId: known(e(HomeConfig.PS5.onlineId)) ? e(HomeConfig.PS5.onlineId)!.state : "",
            avatar: e(HomeConfig.PS5.avatar)?.string("entity_picture"),
            level: e(HomeConfig.PS5.trophyLevel)?.number,
            plus: e(HomeConfig.PS5.plus)?.state == "on",
            lastOnline: known(last) ? HADate.parse(last!.state) : nil)
    }

    /// Parties : moins d'une minute = ignorée, le même jeu repris dans les 10 min = même partie.
    static func sessions(_ history: [(Date, String)]) -> [GameSession] {
        var out: [GameSession] = []
        for (i, p) in history.enumerated() {
            let title = p.1.trimmingCharacters(in: .whitespaces)
            if notAGame.contains(title.lowercased()) { continue }
            let end = i + 1 < history.count ? history[i + 1].0 : nil
            if let end, end.timeIntervalSince(p.0) < 60 { continue }
            if let prev = out.last, prev.title == title, let pe = prev.end, p.0.timeIntervalSince(pe) < 600 { out[out.count - 1].end = end }
            else { out.append(GameSession(title: title, start: p.0, end: end)) }
        }
        return out
    }

    /// Temps de jeu (secondes) depuis `from`.
    static func playtime(_ sessions: [GameSession], from: Date, now: Date, title: String? = nil) -> TimeInterval {
        sessions.reduce(0) { t, s in
            if let title, s.title != title { return t }
            let a = max(s.start, from), b = min(s.end ?? now, now)
            return b > a ? t + b.timeIntervalSince(a) : t
        }
    }

    static func top(_ sessions: [GameSession], from: Date, now: Date, limit: Int = 5) -> [(title: String, time: TimeInterval)] {
        var by: [String: TimeInterval] = [:]
        for s in sessions { by[s.title, default: 0] += max(0, min(s.end ?? now, now).timeIntervalSince(max(s.start, from))) }
        return by.filter { $0.value > 0 }.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }.prefix(limit).map { $0 }
    }

    /// « EA SPORTS FC™ 26 » → « EA SPORTS FC 26 », « Astro Bot – PS5 » → « Astro Bot »
    static func clean(_ title: String) -> String {
        var t = title.replacingOccurrences(of: "[™®©]", with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s*[-–—:|]\\s*(PS5|PS4|PlayStation\\s*[45])(\\s*(Edition|Version))?\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: "\\s*\\((PS5|PS4)\\)\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
        return t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    static func norm(_ s: String) -> String { clean(s).lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "", options: .regularExpression) }

    /// Premiers paragraphes, ~700 caractères, coupés à une phrase.
    static func shorten(_ text: String, max: Int = 700) -> String {
        let t = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        guard t.count > max else { return t }
        let cut = String(t.prefix(max))
        let ends = [". ", "! ", "? "].compactMap { cut.range(of: $0, options: .backwards)?.lowerBound }
        if let end = ends.max(), cut.distance(from: cut.startIndex, to: end) > max / 2 { return String(cut[...end]) }
        return cut.replacingOccurrences(of: "\\s+\\S*$", with: "", options: .regularExpression) + "…"
    }

    static func thumb(_ url: String) -> String { url.replacingOccurrences(of: "media.rawg.io/media/", with: "media.rawg.io/media/crop/600/400/") }
    static func resize(_ url: String, _ w: Int = 420) -> String { url.replacingOccurrences(of: "media.rawg.io/media/", with: "media.rawg.io/media/resize/\(w)/-/") }

    static func pickUpcoming(_ g: [ListedGame], now: Date, n: Int = 6) -> [ListedGame] {
        Array(g.filter { $0.image != nil && ($0.released.flatMap(day) ?? .distantFuture) > now }.prefix(n))
    }
    static func pickBestRated(_ g: [ListedGame], n: Int = 6, minRatings: Int = 20) -> [ListedGame] {
        Array(g.filter { $0.image != nil && ($0.rating ?? 0) > 0 && $0.ratings >= minRatings }.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) }.prefix(n))
    }

    static func day(_ ymd: String) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.date(from: ymd)
    }

    /// Couleur d'une note Metacritic (sur 100) ou joueurs (sur 5) : bon / moyen / mauvais.
    enum Tone { case good, mixed, bad }
    static func tone(metacritic s: Int) -> Tone { s >= 75 ? .good : s >= 50 ? .mixed : .bad }
    static func tone(rating r: Double) -> Tone { r >= 4 ? .good : r >= 3 ? .mixed : .bad }

    static func youtubeThumb(_ id: String) -> URL? { URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg") }
    /// lien universel : s'ouvre dans l'appli YouTube si elle est installée, sinon dans Safari
    static func youtubeWatch(_ id: String) -> URL? { URL(string: "https://www.youtube.com/watch?v=\(id)") }
    /// Apple TV : media_player.play_media (type url) → ouvre l'appli YouTube
    static func youtubeApp(_ id: String) -> String { "youtube://www.youtube.com/watch?v=\(id)" }

    static let genresFR: [String: String] = [
        "Action": "Action", "Adventure": "Aventure", "RPG": "RPG", "Shooter": "Tir", "Platformer": "Plates-formes", "Racing": "Course", "Sports": "Sport",
        "Strategy": "Stratégie", "Puzzle": "Réflexion", "Simulation": "Simulation", "Fighting": "Combat", "Family": "Famille", "Indie": "Indépendant",
        "Arcade": "Arcade", "Casual": "Casual", "Massively Multiplayer": "MMO", "Educational": "Éducatif", "Card": "Cartes", "Board Games": "Jeux de société",
    ]
    static func genre(_ g: String) -> String { genresFR[g] ?? g }
    static func esrb(_ n: String) -> String {
        ["Everyone": "Tout public", "Everyone 10+": "10 ans et +", "Teen": "13 ans et +", "Mature": "17 ans et +", "Adults Only": "18 ans et +"][n] ?? n
    }

    /// 45 min, 1 h 40, 6 h
    static func hm(_ t: TimeInterval) -> String {
        let m = Int((t / 60).rounded())
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h " + String(format: "%02d", m % 60)
    }
    /// « aujourd'hui 21:30 », « hier 21:30 », « mer. 21:30 »
    static func when(_ d: Date, now: Date) -> String {
        let cal = Calendar.current
        let diff = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        let p = diff == 0 ? "aujourd'hui" : diff == 1 ? "hier" : Fmt.weekdayShort(d).lowercased()
        return "\(p) \(Fmt.time(d))"
    }
    /// « 12 min », « 2 h », « 3 j »
    static func since(_ d: Date, now: Date) -> String {
        let m = Int(now.timeIntervalSince(d) / 60)
        return m < 60 ? "\(max(1, m)) min" : m < 48 * 60 ? "\(m / 60) h" : "\(m / 1440) j"
    }
    static func longDate(_ ymd: String) -> String? {
        day(ymd).map { $0.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR"))) }
    }
}
