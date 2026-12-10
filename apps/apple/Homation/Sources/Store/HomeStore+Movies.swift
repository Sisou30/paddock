import Foundation

// Films : bibliothèque Plex lue par le petit serveur de la maison (movies.server dans paddock.yaml),
// lancement sur une Apple TV par le script Home Assistant (movies.playScript). Comme sur la tablette.

struct MoviesCfg {
    struct TV: Hashable { let media: String; let remote: String; let name: String; let keyword: String; let remoteTitle: String }
    let server: String
    let playScript: String
    let tvs: [TV]

    init?(_ d: [String: Any]?) {
        guard let d, let server = d["server"] as? String, let script = d["playScript"] as? String else { return nil }
        self.server = server.hasSuffix("/") ? String(server.dropLast()) : server
        playScript = script
        tvs = (d["tvs"] as? [[String: Any]] ?? []).compactMap { t in
            guard let media = t["media"] as? String, let remote = t["remote"] as? String else { return nil }
            let name = t["name"] as? String ?? media
            return TV(media: media, remote: remote, name: name, keyword: t["plexKeyword"] as? String ?? "", remoteTitle: t["remoteTitle"] as? String ?? name)
        }
    }
}

struct Movie: Decodable, Identifiable, Hashable {
    struct Person: Decodable, Hashable { let name: String; let role: String?; let photo: String? }
    let key: String
    let title: String
    let year: Int?
    let library: String?
    let durationMin: Int?
    let rating: Double?
    let contentRating: String?
    let genres: [String]?
    let summary: String?
    let viewed: Bool?
    let progress: Double?
    let poster: String?
    let backdrop: String?
    // fiche complète (/item/:key)
    let studio: String?
    let directors: [String]?
    let countries: [String]?
    let cast: [Person]?
    var id: String { key }
    var watched: Bool { viewed ?? false }
    var done: Double { progress ?? 0 }
    var remaining: Int { (durationMin ?? 0) > 0 && done > 0.02 ? Int((Double(durationMin!) * (1 - done)).rounded()) : 0 }

    static func duration(_ m: Int?) -> String {
        guard let m, m > 0 else { return "" }
        return m >= 60 ? "\(m / 60) h " + String(format: "%02d", m % 60) : "\(m) min"
    }
}

enum MoviesView: String, CaseIterable {
    case recent, unwatched, ondeck
    var label: String { switch self { case .recent: "Ajoutés récemment"; case .unwatched: "À voir"; case .ondeck: "Reprendre" } }
}

extension HomeStore {
    func movieImage(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("/"), let s = moviesCfg?.server { return URL(string: s + path) }
        return URL(string: path)
    }

    /// Recharge la bibliothèque (section / vue), au plus toutes les 2 min sans changement.
    func loadMovies(section: String? = nil, view: MoviesView? = nil, force: Bool = false) async {
        guard let cfg = moviesCfg, !demo else { return }
        let changed = (section != nil && section != movieSection) || (view != nil && view != movieView)
        if let section { movieSection = section }
        if let view { movieView = view }
        if !changed, !force, let at = moviesLoadedAt, Date().timeIntervalSince(at) < 120, !movies.isEmpty { return }
        if changed { movies = [] }
        moviesLoading = true; moviesError = false
        defer { moviesLoading = false }
        let q = movieSection.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? movieSection
        guard let url = URL(string: "\(cfg.server)/library?section=\(q)&view=\(movieView.rawValue)&limit=60") else { return }
        struct Resp: Decodable { struct S: Decodable { let title: String }; let sections: [S]?; let items: [Movie]?; let error: String? }
        do {
            var req = URLRequest(url: url); req.cachePolicy = .reloadIgnoringLocalCacheData; req.timeoutInterval = 15
            let (data, _) = try await URLSession.shared.data(for: req)
            let r = try JSONDecoder().decode(Resp.self, from: data)
            if r.error != nil { moviesError = true; return }
            movies = r.items ?? []
            if let s = r.sections, !s.isEmpty { movieSections = s.map(\.title) }
            moviesLoadedAt = Date()
        } catch { moviesError = true }
    }

    /// Fiche complète (réalisateur, casting…) ; la fiche courte de la liste s'affiche en attendant.
    func loadMovieSheet(_ m: Movie) async -> Movie? {
        guard let cfg = moviesCfg, let url = URL(string: "\(cfg.server)/item/\(m.key)") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return try? JSONDecoder().decode(Movie.self, from: data)
    }

    /// Ouvre le film dans Plex sur l'Apple TV choisie (script Home Assistant), reprise si déjà commencé.
    func playMovie(_ m: Movie, on tv: MoviesCfg.TV) {
        guard let cfg = moviesCfg else { return }
        call("script", "turn_on", ["entity_id": cfg.playScript, "variables": [
            "title": m.title, "library": m.library ?? movieSection, "resume": m.done > 0.02, "tv": tv.media, "room": tv.keyword,
        ] as [String: Any]])
    }

    /// Télécommande d'une Apple TV.
    func remote(_ key: String, tv: MoviesCfg.TV) {
        switch key {
        case "power": call("remote", "toggle", ["entity_id": tv.remote])
        case "mute": call("media_player", "volume_mute", ["entity_id": tv.media, "is_volume_muted": !(e(tv.media)?.bool("is_volume_muted") ?? false)])
        default:
            let k = ["ok": "select", "back": "menu", "vdown": "volume_down", "vup": "volume_up"][key] ?? key
            call("remote", "send_command", ["entity_id": tv.remote, "command": k])
        }
    }
}
