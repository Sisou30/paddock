import Foundation

/// Caméras : mode de surveillance, sonnette, événements enregistrés, flux vidéo.
extension HomeStore {

    // MARK: surveillance (HomeBase eufy)

    static let securityModes: [(key: String, label: String, symbol: String)] = [
        ("Home", "Maison", "house.fill"), ("Away", "Absent", "shield.fill"), ("Disarmed", "Désarmé", "lock.open.fill")
    ]

    var securityMode: String? {
        if let h = securityHeld, h.until > .now { return h.mode }
        guard let s = e(HomeConfig.securityMain), s.available else { return nil }
        return s.state
    }

    func setSecurity(_ mode: String) {
        securityHeld = (mode, Date().addingTimeInterval(8))
        for id in HomeConfig.securityAll where e(id) != nil {
            call("select", "select_option", ["entity_id": id, "option": mode])
        }
    }

    // MARK: sonnette

    func doorbellChanged(_ e: HAEntity?) {
        guard let e, e.available, e.state != lastRing else { return }
        lastRing = e.state
        // un nouvel horodatage = un nouvel événement ; on ne réagit qu'aux sonneries récentes
        if let t = HADate.parse(e.state), Date().timeIntervalSince(t) > 60 { return }
        if let type = e.string("event_type"), type != "ring" { return }
        ringAt = .now
        liveCamera = HomeConfig.doorbellCamera
    }

    /// The names under which the integration may have filed a camera's recordings.
    func folderNames(_ camera: String) -> [String] {
        [HomeConfig.cameras.first { $0.id == camera }?.name, e(camera)?.name].compactMap { $0 }
    }

    /// The camera a folder of recordings belongs to.
    func camera(ofFolder folder: String) -> String? {
        HomeConfig.cameras.first { EventMatch.sameCamera(folder: folder, names: folderNames($0.id)) }?.id
    }

    var ringing: Bool { ringAt.map { Date().timeIntervalSince($0) < 120 } ?? false }

    // MARK: flux

    /// URL HLS du direct (`camera/stream`), utilisée si le WebRTC échoue.
    func hlsURL(_ camera: String) async -> URL? {
        guard let r = try? await client.send(["type": "camera/stream", "entity_id": camera, "format": "hls"]) as? [String: Any],
              let u = r["url"] as? String else { return nil }
        return imageURL(u)
    }

    /// Paramètres pour le lecteur WebRTC embarqué (adresse WebSocket + jeton, restent sur l'iPhone).
    var webRTCParams: (ws: URL, base: URL, token: String)? {
        guard let base = client.baseURL, let token = Keychain.get("ha.token"),
              var c = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        c.scheme = c.scheme == "https" ? "wss" : "ws"; c.path = "/api/websocket"
        guard let ws = c.url else { return nil }
        return (ws, base, token)
    }

    // MARK: événements enregistrés

    func loadCamEvents(force: Bool = false) async {
        if camEventsLoading { return }
        if !force, let t = camEventsLoadedAt, Date().timeIntervalSince(t) < 30 { return }
        camEventsLoading = true
        defer { camEventsLoading = false }
        guard let root = try? await client.send(["type": "media_source/browse_media", "media_content_id": HomeConfig.eventsRoot]) as? [String: Any] else { return }
        let dirs = ((root["children"] as? [[String: Any]]) ?? []).filter { $0["can_expand"] as? Bool == true }
        var files: [(dir: String, name: String, id: String)] = []
        for d in dirs {
            guard let did = d["media_content_id"] as? String, let title = d["title"] as? String,
                  let r = try? await client.send(["type": "media_source/browse_media", "media_content_id": did]) as? [String: Any] else { continue }
            for c in (r["children"] as? [[String: Any]]) ?? [] {
                if let n = c["title"] as? String, let id = c["media_content_id"] as? String { files.append((title, n, id)) }
            }
        }
        // 2026-11-18_19-02-13_Salon_person.jpg
        let re = #/^(\d{4})-(\d{2})-(\d{2})_(\d{2})-(\d{2})-(\d{2})_(.+)\.(jpe?g|png|mp4)$/#.ignoresCase()
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        struct F { let dir: String; let id: String; let date: Date; let kind: String; let video: Bool }
        let parsed: [F] = files.compactMap { f in
            guard let m = f.name.wholeMatch(of: re),
                  let d = cal.date(from: DateComponents(year: Int(m.1), month: Int(m.2), day: Int(m.3), hour: Int(m.4), minute: Int(m.5), second: Int(m.6))) else { return nil }
            let rest = String(m.7), pre = f.dir + "_"
            let kind = (rest.hasPrefix(pre) ? String(rest.dropFirst(pre.count)) : String(rest.split(separator: "_").last ?? "")).lowercased()
            let video = m.8.lowercased() == "mp4"
            return F(dir: f.dir, id: f.id, date: d, kind: kind, video: video)
        }.sorted { $0.date < $1.date }
        // les photos « live » périodiques ne sont pas des événements, mais peuvent illustrer un événement sans photo
        let snapshots = parsed.filter { $0.kind == "live" && !$0.video }
        var evs: [CamEvent] = []
        for f in parsed where !(f.kind == "live" && !f.video) {
            if let i = evs.lastIndex(where: { $0.dir == f.dir && f.date.timeIntervalSince($0.end) < 60 }) {
                evs[i].end = f.date
                if f.video { evs[i].video = f.id }
                else { evs[i].image = f.id; if evs[i].kind == "motion" && f.kind != "motion" { evs[i].kind = f.kind } }
            } else {
                evs.append(CamEvent(dir: f.dir, date: f.date, end: f.date, kind: f.kind, image: f.video ? nil : f.id, video: f.video ? f.id : nil))
            }
        }
        for i in evs.indices where evs[i].image == nil {
            let e = evs[i]
            evs[i].image = snapshots.first { $0.dir == e.dir && $0.date >= e.date.addingTimeInterval(-60) && $0.date <= e.end.addingTimeInterval(60) }?.id
        }
        // pas de limite globale : une caméra très active ne doit pas faire disparaître les autres (la sonnette…)
        let week = Date().addingTimeInterval(-7 * 86400)
        camEvents = evs.filter { $0.date > week }.sorted { $0.date > $1.date }
        camEventsLoadedAt = .now
    }

    /// URL signée d'un fichier d'événement (`media_source/resolve_media`), mise en cache 55 min.
    func resolveMedia(_ id: String) async -> URL? {
        if let c = mediaURLs[id], c.exp > .now { return c.url }
        guard let r = try? await client.send(["type": "media_source/resolve_media", "media_content_id": id, "expires": 3600]) as? [String: Any],
              let u = r["url"] as? String, let url = imageURL(u) else { return nil }
        mediaURLs[id] = (url, Date().addingTimeInterval(3300))
        return url
    }

    /// caméras où une personne est détectée en ce moment
    var personAlerts: [HomeConfig.Camera] { HomeConfig.cameras.filter { isOn($0.person) } }
}
