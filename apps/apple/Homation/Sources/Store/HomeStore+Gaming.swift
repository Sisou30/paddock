import Foundation
import WidgetKit
import UIKit

/// Jeux : état de la PS5, parties, fiches de jeux et listes (gardées sur l'iPhone).
extension HomeStore {
    var ps5: GameConsole {
        var c = Games.console { self.entities[$0] }
        if let h = ps5Held, h.until > Date() { c.power = h.power }
        return c
    }
    var gameSessions: [GameSession] { Games.sessions(gameHistory) }

    /// ps5-mqtt : sortie de veille / mise en veille. Le bouton suit tout de suite, la console met ~20 s.
    func ps5Power(_ on: Bool) {
        ps5Held = (on ? .on : .standby, Date().addingTimeInterval(30))
        call("switch", on ? "turn_on" : "turn_off", ["entity_id": HomeConfig.PS5.power])
    }

    /// Ouvre une bande-annonce dans l'appli YouTube d'une Apple TV.
    func playTrailer(on media: String, _ id: String) {
        call("media_player", "play_media", ["entity_id": media, "media_content_type": "url", "media_content_id": Games.youtubeApp(id)])
    }

    /// Réglages communs (paddock.yaml, servis par l'intégration Paddock aux appareils connectés) :
    /// la clé RAWG est la même pour la tablette, l'iPhone et tout autre appareil. Gardée dans le trousseau pour le hors-ligne.
    func loadPaddockConfig() async {
        let r: [String: Any]
        do {
            guard let answer = try await client.send(["type": "paddock/config"]) as? [String: Any] else {
                configProblem = .invalid("Home Assistant a renvoyé des réglages vides."); return
            }
            r = answer
        } catch HAError.server(let message, let code) {
            // Home Assistant answered no: the integration is missing, or paddock.yaml is not there or cannot be read
            switch code {
            case "unknown_command": configProblem = .noIntegration
            case "not_found": configProblem = .noFile
            default: configProblem = .invalid(message)
            }
            return
        } catch { return }   // the connection dropped: the next one asks again
        applyHome(r)
        if !demo { Task { await checkIntegration() } }
        let firstMovies = moviesCfg == nil
        moviesCfg = MoviesCfg(r["movies"] as? [String: Any])
        if firstMovies, moviesCfg != nil { Task { await loadMovies(force: true) } }
        if demo { return }   // the key of the example is not kept on the device
        let key = ((r["gaming"] as? [String: Any])?["rawgKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let new = key?.isEmpty == false ? key : nil
        guard new != Keychain.get("rawg.key") else { return }
        Keychain.set("rawg.key", new)
        hasRawgKey = new != nil
        shelves = nil; shelvesError = false; gameMissed = [:]
        await loadShelves()
    }

    /// La version de l'intégration Paddock : plus ancienne que celle de l'app, des écrans perdent ce qui est nouveau.
    func checkIntegration() async {
        do {
            let info = try await client.send(["type": "paddock/info"]) as? [String: Any]
            integrationVersion = info?["version"] as? String
            integrationOutdated = HomeConfig.olderThan(integrationVersion)
        } catch HAError.server {
            // avant 0.12.0, la commande n'existait pas
            integrationVersion = nil; integrationOutdated = true
        } catch {}
    }

    /// The home itself comes from the same answer: lights, shutters, cameras… (Shared/HomeConfig.swift).
    /// Sorted keys, so the same settings give the same text and nothing is redrawn for nothing.
    private func applyHome(_ answer: [String: Any]) {
        guard let json = try? JSONSerialization.data(withJSONObject: answer, options: [.sortedKeys]) else { return }
        let text = String(data: json, encoding: .utf8)
        if HomeConfig.loaded, text == (demo ? demoApplied : Keychain.get("paddock.config")) { configProblem = nil; return }
        do { try HomeConfig.take(json: json, keep: !demo) } catch {
            configProblem = .invalid(error.localizedDescription); return
        }
        configProblem = nil
        demoApplied = demo ? text : nil
        if !HomeConfig.speakers.contains(where: { $0.entity == speaker }) { speaker = HomeConfig.defaultSpeaker }
        if playlistChoice.isEmpty { playlistChoice = HomeConfig.playlistName }
        lastRing = entities[HomeConfig.doorbellEvent]?.state
        configVersion += 1
        WidgetCenter.shared.reloadAllTimelines()
        // what depends on the entities of the home is read again
        Task { await loadForecast() }; Task { await loadEvents() }; Task { await loadEnergy() }; Task { await loadPlaylist() }; Task { await loadGameHistory() }
    }

    /// pochette : celle de la console pendant la partie, sinon celle gardée, sinon l'illustration RAWG
    func gameCover(_ title: String, live: String? = nil) -> URL? {
        if let live, let u = imageURL(live) { return u }
        if let u = gameCovers[title] { return u }
        return gameInfos[title]?.image.flatMap(URL.init(string:))
    }

    // MARK: historique « lecture en cours » (30 jours)

    func loadGameHistory() async {
        let id = HomeConfig.PS5.nowPlaying
        guard let r = try? await client.send(["type": "history/history_during_period", "start_time": HADate.iso(Date().addingTimeInterval(-30 * 86400)),
                                              "entity_ids": [id], "minimal_response": true, "no_attributes": true]) as? [String: Any] else { return }
        gameHistory = ((r[id] as? [[String: Any]]) ?? []).compactMap { p in
            let t = (p["lu"] as? NSNumber)?.doubleValue ?? (p["lc"] as? NSNumber)?.doubleValue ?? 0
            guard t > 0 else { return nil }
            return (Date(timeIntervalSince1970: t), p["s"] as? String ?? "")
        }
        lastNowPlaying = e(id)?.state
        gameEntityChanged(HomeConfig.PS5.console)
    }

    func gameEntityChanged(_ id: String) {
        if id == HomeConfig.PS5.nowPlaying {
            let s = e(id)?.state
            if s != lastNowPlaying { lastNowPlaying = s; Task { try? await Task.sleep(for: .seconds(2)); await loadGameHistory() } }
        } else if let m = e(HomeConfig.PS5.console), m.state == "playing", let title = m.string("media_title"), !title.isEmpty, let pic = m.string("entity_picture") {
            cacheCover(title, pic)
        }
    }

    // MARK: fiches

    /// Cherche un jeu une fois (RAWG pour les crédits et Metacritic, Wikipédia pour la description, Wikidata pour les bandes-annonces).
    func loadGameInfo(_ title: String) async {
        if gameLoading.contains(title) { return }
        if let k = gameInfos[title], Date().timeIntervalSince(k.fetchedAt) < 30 * 86400 { return }
        if let m = gameMissed[title], Date().timeIntervalSince(m) < 86400 { return }
        gameLoading.insert(title); defer { gameLoading.remove(title) }
        let key = Keychain.get("rawg.key")
        // tâche indépendante : quitter l'écran pendant la recherche ne doit pas la faire échouer
        let found = await Task.detached { () -> GameInfo? in
            async let r = GameAPI.rawgInfo(title, key: key)
            async let w = GameAPI.wikipedia(title)
            var info = await r
            if let wiki = await w {
                if info == nil { info = GameInfo(name: Games.clean(title)) }
                info!.description = wiki.text; info!.wikipediaURL = wiki.url
                if let item = wiki.item { info!.trailers = await GameAPI.trailers(item) }
            }
            return info
        }.value
        if let info = found { gameInfos[title] = info; saveGameCaches() } else { gameMissed[title] = Date() }
    }

    func loadGamePage(_ id: Int) async {
        guard let key = Keychain.get("rawg.key"), !gameLoading.contains("#\(id)") else { return }
        if let p = gamePages[id], Date().timeIntervalSince(p.info.fetchedAt) < 7 * 86400 { return }
        gameLoading.insert("#\(id)"); defer { gameLoading.remove("#\(id)") }
        if let p = await Task.detached(operation: { await GameAPI.page(id, key: key) }).value { gamePages[id] = p; gamePageFailed.remove(id); saveGameCaches() } else { gamePageFailed.insert(id) }
    }

    /// « Bientôt sur PS5 » et « Les mieux notés », rafraîchies deux fois par jour.
    func loadShelves(force: Bool = false) async {
        guard let key = Keychain.get("rawg.key"), !gameLoading.contains("shelves") else { return }
        if !force, let s = shelves, Date().timeIntervalSince(s.at) < 12 * 3600 { return }
        gameLoading.insert("shelves"); defer { gameLoading.remove("shelves") }
        if let s = await Task.detached(operation: { await GameAPI.shelves(key: key) }).value { shelves = s; shelvesError = false; saveGameCaches() } else { shelvesError = true }
    }

    // MARK: cache sur l'iPhone

    private static var coversDir: URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("GameCovers", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// Les adresses d'images de Home Assistant expirent : la pochette est copiée pour garder celle des jeux passés.
    private func cacheCover(_ title: String, _ picture: String) {
        let file = Self.coversDir.appendingPathComponent((Games.norm(title).isEmpty ? String(abs(title.hashValue)) : Games.norm(title)) + ".img")
        if let d = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date, Date().timeIntervalSince(d) < 7 * 86400 {
            if gameCovers[title] == nil { gameCovers[title] = file; saveGameCaches() }
            return
        }
        guard let url = imageURL(picture), !gameLoading.contains("cover:" + title) else { return }
        gameLoading.insert("cover:" + title)
        Task {
            defer { gameLoading.remove("cover:" + title) }
            guard let (data, resp) = try? await URLSession.shared.data(from: url), (resp as? HTTPURLResponse)?.statusCode ?? 0 < 400, UIImage(data: data) != nil else { return }
            try? data.write(to: file)
            gameCovers[title] = file
            saveGameCaches()
        }
    }

    func loadGameCaches() {
        let d = UserDefaults.standard, dec = JSONDecoder()
        if let x = d.data(forKey: "games.infos"), let v = try? dec.decode([String: GameInfo].self, from: x) { gameInfos = v }
        if let x = d.data(forKey: "games.pages"), let v = try? dec.decode([Int: GamePage].self, from: x) { gamePages = v }
        if let x = d.data(forKey: "games.shelves"), let v = try? dec.decode(GameShelves.self, from: x) { shelves = v }
        if let v = d.dictionary(forKey: "games.covers") as? [String: String] {
            gameCovers = v.reduce(into: [:]) { o, kv in
                let f = Self.coversDir.appendingPathComponent(kv.value)
                if FileManager.default.fileExists(atPath: f.path) { o[kv.key] = f }
            }
        }
    }

    private func saveGameCaches() {
        let d = UserDefaults.standard, enc = JSONEncoder()
        let infos = Dictionary(uniqueKeysWithValues: gameInfos.sorted { $0.value.fetchedAt > $1.value.fetchedAt }.prefix(40).map { ($0.key, $0.value) })
        let pages = Dictionary(uniqueKeysWithValues: gamePages.sorted { $0.value.info.fetchedAt > $1.value.info.fetchedAt }.prefix(24).map { ($0.key, $0.value) })
        d.set(try? enc.encode(infos), forKey: "games.infos")
        d.set(try? enc.encode(pages), forKey: "games.pages")
        d.set(try? enc.encode(shelves), forKey: "games.shelves")
        d.set(gameCovers.mapValues { $0.lastPathComponent }, forKey: "games.covers")
    }
}

/// Appels RAWG / Wikipédia / Wikidata (la clé RAWG vient du trousseau, jamais du code).
enum GameAPI {
    static func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? s
    }

    static func json(_ s: String) async -> Any? {
        guard let u = URL(string: s) else { return nil }
        var r = URLRequest(url: u); r.timeoutInterval = 15
        r.setValue("Paddock/1.0 (iPhone; maison)", forHTTPHeaderField: "User-Agent")
        guard let (d, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode ?? 0 < 400 else { return nil }
        return try? JSONSerialization.jsonObject(with: d)
    }

    static func fromRawg(_ g: [String: Any]) -> GameInfo {
        func names(_ k: String) -> [String] { (g[k] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String } }
        var i = GameInfo(name: g["name"] as? String ?? "")
        i.developers = names("developers"); i.publishers = names("publishers"); i.genres = names("genres")
        i.released = g["released"] as? String
        i.metacritic = (g["metacritic"] as? NSNumber)?.intValue
        if let r = (g["rating"] as? NSNumber)?.doubleValue, r > 0 { i.rating = (r * 10).rounded() / 10 }
        i.ratings = (g["ratings_count"] as? NSNumber)?.intValue ?? 0
        i.description = Games.shorten(g["description_raw"] as? String ?? "")
        if let slug = g["slug"] as? String { i.rawgURL = "https://rawg.io/games/\(slug)" }
        i.image = g["background_image"] as? String
        // la première « short screenshot » est l'illustration elle-même
        i.screenshots = (g["short_screenshots"] as? [[String: Any]] ?? []).dropFirst().prefix(4).compactMap { ($0["image"] as? String).map { Games.thumb($0) } }
        i.esrb = (g["esrb_rating"] as? [String: Any])?["name"] as? String
        if let p = (g["playtime"] as? NSNumber)?.intValue, p > 0 { i.playtime = p }
        return i
    }

    static func rawgInfo(_ title: String, key: String?) async -> GameInfo? {
        guard let key else { return nil }
        guard let found = await json("https://api.rawg.io/api/games?key=\(key)&search=\(enc(Games.clean(title)))&search_precise=true&page_size=5") as? [String: Any],
              let results = found["results"] as? [[String: Any]], !results.isEmpty else { return nil }
        let wanted = Games.norm(title)
        let onPs: ([String: Any]) -> Bool = { r in
            (r["platforms"] as? [[String: Any]] ?? []).contains { (($0["platform"] as? [String: Any])?["slug"] as? String ?? "").contains("playstation") }
        }
        let best = results.first { Games.norm($0["name"] as? String ?? "") == wanted } ?? results.first(where: onPs) ?? results[0]
        guard let id = (best["id"] as? NSNumber)?.intValue, var game = await json("https://api.rawg.io/api/games/\(id)?key=\(key)") as? [String: Any] else { return nil }
        // captures, classification et durée : dans les résultats de recherche
        game["short_screenshots"] = best["short_screenshots"]
        if game["esrb_rating"] == nil || game["esrb_rating"] is NSNull { game["esrb_rating"] = best["esrb_rating"] }
        if (game["playtime"] as? NSNumber)?.intValue ?? 0 == 0 { game["playtime"] = best["playtime"] }
        return fromRawg(game)
    }

    /// Résumé de l'article Wikipédia, vérifié comme portant bien sur un jeu vidéo.
    static func wikipedia(_ title: String) async -> (text: String, url: String, item: String?)? {
        let base = "https://fr.wikipedia.org"
        guard let s = await json("\(base)/w/api.php?action=query&list=search&srsearch=\(enc(Games.clean(title) + " jeu vidéo"))&srlimit=3&format=json") as? [String: Any],
              let hits = (s["query"] as? [String: Any])?["search"] as? [[String: Any]] else { return nil }
        for h in hits {
            guard let t = h["title"] as? String,
                  let p = await json("\(base)/api/rest_v1/page/summary/\(enc(t.replacingOccurrences(of: " ", with: "_")))") as? [String: Any] else { continue }
            let extract = p["extract"] as? String ?? ""
            let about = ((p["description"] as? String ?? "") + " " + extract).lowercased()
            if !extract.isEmpty, p["type"] as? String != "disambiguation", about.contains("jeu vidéo") {
                let url = ((p["content_urls"] as? [String: Any])?["desktop"] as? [String: Any])?["page"] as? String ?? "\(base)/wiki/\(enc(t))"
                return (Games.shorten(extract, max: 1200), url, p["wikibase_item"] as? String)
            }
        }
        return nil
    }

    /// Bandes-annonces officielles d'un élément Wikidata (identifiants YouTube, P1651), les plus récentes d'abord.
    static func trailers(_ item: String) async -> [String] {
        guard let r = await json("https://www.wikidata.org/w/api.php?action=wbgetclaims&entity=\(item)&property=P1651&format=json") as? [String: Any],
              let claims = (r["claims"] as? [String: Any])?["P1651"] as? [[String: Any]] else { return [] }
        var seen = Set<String>(), out: [String] = []
        for c in claims {
            guard let v = (((c["mainsnak"] as? [String: Any])?["datavalue"] as? [String: Any])?["value"]) as? String,
                  v.range(of: "^[\\w-]{11}$", options: .regularExpression) != nil, seen.insert(v).inserted else { continue }
            out.append(v)
        }
        return Array(out.reversed().prefix(4))
    }

    static func listed(_ results: [[String: Any]]) -> [ListedGame] {
        results.compactMap { g in
            guard let id = (g["id"] as? NSNumber)?.intValue, let name = g["name"] as? String else { return nil }
            let r = (g["rating"] as? NSNumber)?.doubleValue ?? 0
            return ListedGame(id: id, name: name, released: g["released"] as? String, tba: g["tba"] as? Bool ?? false,
                              metacritic: (g["metacritic"] as? NSNumber)?.intValue, rating: r > 0 ? r : nil,
                              ratings: (g["ratings_count"] as? NSNumber)?.intValue ?? 0,
                              image: (g["background_image"] as? String).map { Games.resize($0) })
        }
    }

    static func shelves(key: String) async -> GameShelves? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        let now = Date(), d = { (days: Double) in f.string(from: now.addingTimeInterval(days * 86400)) }
        let p = HomeConfig.PS5.rawgPlatform
        async let up = json("https://api.rawg.io/api/games?key=\(key)&platforms=\(p)&dates=\(d(1)),\(d(365))&ordering=-added&page_size=12")
        async let best = json("https://api.rawg.io/api/games?key=\(key)&platforms=\(p)&dates=\(d(-365)),\(d(0))&ordering=-rating&page_size=40")
        guard let u = (await up as? [String: Any])?["results"] as? [[String: Any]], let b = (await best as? [String: Any])?["results"] as? [[String: Any]] else { return nil }
        return GameShelves(upcoming: listed(u), bestRated: listed(b), at: now)
    }

    static func page(_ id: Int, key: String) async -> GamePage? {
        async let g = json("https://api.rawg.io/api/games/\(id)?key=\(key)")
        async let s = json("https://api.rawg.io/api/games/\(id)/screenshots?key=\(key)&page_size=12")
        guard let game = await g as? [String: Any] else { return nil }
        let shots = ((await s as? [String: Any])?["results"] as? [[String: Any]] ?? []).compactMap { $0["image"] as? String }
        var info = fromRawg(game)
        if let wiki = await wikipedia(info.name) {
            info.description = wiki.text; info.wikipediaURL = wiki.url
            if let item = wiki.item { info.trailers = await trailers(item) }
        }
        let platforms = (game["platforms"] as? [[String: Any]] ?? []).compactMap { ($0["platform"] as? [String: Any])?["name"] as? String }
        return GamePage(id: id, info: info, tba: game["tba"] as? Bool ?? false, platforms: platforms,
                        shots: shots.map { .init(thumb: Games.thumb($0), large: Games.resize($0, 1280)) })
    }
}
