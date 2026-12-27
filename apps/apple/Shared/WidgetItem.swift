import Foundation

/// One button a widget can show, built from what `paddock.yaml` names: each home gets its own list.
/// No AppIntents and no network here, so the Mac tests it; `WidgetIntents.swift` runs it.
struct WidgetItem: Identifiable {
    enum Kind {
        case gate(HomeConfig.GateSpec)
        case light(String)
        case cover(String)
        case device(HomeConfig.Device)
        case allOff, coversOpen, coversClose, cinema, music, surveillance, away, atHome
        /// The Paddock alarm: shown, never commanded from a widget. A press opens the app.
        case alarm
    }

    /// What a press sends to Home Assistant.
    struct Call: Equatable {
        let domain: String, service: String
        let entities: [String]
        var option: String? = nil
    }

    /// Kept in the widget's settings: it names the thing, not its place in a list.
    let id: String
    let name: String
    let symbol: String
    let kind: Kind

    /// Disarms the house: only with the iPhone unlocked.
    var needsUnlock: Bool {
        switch kind {
        case .surveillance, .atHome: true
        default: false
        }
    }

    /// The entity whose state lights the button up (nil: a button that does one thing).
    var stateEntity: String? {
        switch kind {
        case .gate(let g):
            // a switch or a script tells nothing about the gate
            (g.sensor ?? g.command).hasPrefix("cover.") || (g.sensor ?? "").hasPrefix("binary_sensor.") ? g.sensor ?? g.command : nil
        case .light(let e), .cover(let e): e
        case .device(let d): d.entity
        case .cinema: HomeConfig.cinema
        case .music: HomeConfig.defaultSpeaker
        case .surveillance, .away, .atHome: HomeConfig.securityMain
        case .alarm: "paddock.alarm"
        case .allOff, .coversOpen, .coversClose: nil
        }
    }

    func isActive(_ e: HAEntity?) -> Bool {
        guard let e else { return false }
        switch kind {
        case .gate: return ["open", "opening"].contains(HomeConfig.gateWord(e))
        case .cover: return e.state == "open" || e.state == "opening"
        case .music: return e.state == "playing"
        case .surveillance, .away: return e.state == "Away"
        case .atHome: return e.state == "Home"
        case .alarm: return e.available && e.state != "disarmed"
        default: return e.state == "on"
        }
    }

    /// The words under the name.
    func status(_ e: HAEntity?) -> String {
        guard let e, e.available else { return stateEntity == nil ? "" : "—" }
        let moving = ["open": "Ouvert", "closed": "Fermé", "opening": "Ouverture…", "closing": "Fermeture…"]
        switch kind {
        case .gate: let w = HomeConfig.gateWord(e); return moving[w] ?? w
        case .cover: return moving[e.state] ?? e.state
        case .device(let d): return e.isOn ? (d.on.isEmpty ? "Allumé" : d.on) : (d.off.isEmpty ? "Éteint" : d.off)
        case .music: return e.state == "playing" ? (e.string("media_title") ?? "Lecture") : "En pause"
        case .surveillance: return isActive(e) ? "Activée" : "Désactivée"
        case .away, .atHome: return isActive(e) ? "Actif" : "—"
        case .alarm: return ["disarmed": "Désarmée", "arming": "Activation…", "armed": "Armée", "pending": "Entrée…", "triggered": "Alerte !"][e.state] ?? "—"
        default: return e.isOn ? "Allumé" : "Éteint"
        }
    }

    /// What a press does, from the state read just before.
    func calls(state e: HAEntity?) -> [Call] {
        switch kind {
        case .gate(let g):
            let word = e.map(HomeConfig.gateWord) ?? "closed"
            let call = g.service(opening: word == "closed" || word == "closing")
            return [Call(domain: call.domain, service: call.service, entities: [g.command])]
        // homeassistant.*: a lamp may be wired to a relay, a switch rather than a light
        case .light(let id): return [Call(domain: "homeassistant", service: "toggle", entities: [id])]
        case .device(let d): return [Call(domain: "homeassistant", service: "toggle", entities: [d.entity])]
        case .cover(let id):
            let open = e?.state == "open" || e?.state == "opening"
            return [Call(domain: "cover", service: open ? "close_cover" : "open_cover", entities: [id])]
        case .allOff:
            let lamps = Call(domain: "homeassistant", service: "turn_off", entities: HomeConfig.lights.map(\.entity))
            return HomeConfig.amp.isEmpty ? [lamps] : [lamps, Call(domain: "switch", service: "turn_off", entities: [HomeConfig.amp])]
        case .coversOpen: return [Call(domain: "cover", service: "open_cover", entities: HomeConfig.allCovers.map(\.entity))]
        case .coversClose: return [Call(domain: "cover", service: "close_cover", entities: HomeConfig.allCovers.map(\.entity))]
        case .cinema: return [Call(domain: "homeassistant", service: "toggle", entities: [HomeConfig.cinema])]
        case .music: return [Call(domain: "media_player", service: "media_play_pause", entities: [HomeConfig.defaultSpeaker])]
        case .surveillance: return security(e?.state == "Away" ? "Home" : "Away")
        case .away: return security("Away")
        case .atHome: return security("Home")
        case .alarm: return []
        }
    }

    private func security(_ option: String) -> [Call] {
        HomeConfig.securityAll.map { Call(domain: "select", service: "select_option", entities: [$0], option: option) }
    }

    /// Everything this home can put on a widget, in the order the picker lists it.
    static var all: [WidgetItem] {
        var items: [WidgetItem] = HomeConfig.gates.map {
            WidgetItem(id: "gate:\($0.command)", name: $0.name, symbol: "door.garage.closed", kind: .gate($0))
        }
        if !HomeConfig.lights.isEmpty { items.append(WidgetItem(id: "allOff", name: "Tout éteindre", symbol: "power", kind: .allOff)) }
        items += HomeConfig.lights.map { WidgetItem(id: "light:\($0.entity)", name: $0.name, symbol: $0.icon, kind: .light($0.entity)) }
        if !HomeConfig.allCovers.isEmpty {
            items.append(WidgetItem(id: "coversOpen", name: "Ouvrir volets", symbol: "blinds.horizontal.open", kind: .coversOpen))
            items.append(WidgetItem(id: "coversClose", name: "Fermer volets", symbol: "blinds.horizontal.closed", kind: .coversClose))
        }
        items += HomeConfig.coverGroups.flatMap(\.covers).map {
            WidgetItem(id: "cover:\($0.entity)", name: $0.name, symbol: "blinds.vertical.closed", kind: .cover($0.entity))
        }
        // the pool pump first, then the outdoor devices; a pump only read by a sensor cannot be switched
        items += ([HomeConfig.poolDevice].compactMap { $0 } + HomeConfig.outdoorDevices)
            .filter { !$0.entity.hasPrefix("sensor.") && !$0.entity.hasPrefix("binary_sensor.") }
            .map { WidgetItem(id: "device:\($0.entity)", name: $0.name, symbol: $0.icon, kind: .device($0)) }
        if !HomeConfig.cinema.isEmpty { items.append(WidgetItem(id: "cinema", name: "Cinéma", symbol: "film.fill", kind: .cinema)) }
        if !HomeConfig.defaultSpeaker.isEmpty { items.append(WidgetItem(id: "music", name: "Musique", symbol: "music.note", kind: .music)) }
        if !HomeConfig.securityAll.isEmpty {
            items.append(WidgetItem(id: "surveillance", name: "Surveillance", symbol: "video.badge.checkmark", kind: .surveillance))
            items.append(WidgetItem(id: "away", name: "Absent", symbol: "shield.fill", kind: .away))
            items.append(WidgetItem(id: "atHome", name: "Maison", symbol: "house.fill", kind: .atHome))
        }
        items.append(WidgetItem(id: "alarm", name: "Alarme", symbol: "shield.lefthalf.filled", kind: .alarm))
        return items
    }

    /// The four places of a widget: what was chosen, and for a place left alone (or whose device is gone)
    /// the first of `preferred` this home has, then the rest of the list. A home with little leaves places empty.
    static func slots(chosen: [String?], preferred: [String], count: Int = 4) -> [WidgetItem?] {
        let items = all
        let byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // a preference ending with ":" stands for the first of its kind ("gate:")
        let wanted = preferred.compactMap { p in p.hasSuffix(":") ? items.first { $0.id.hasPrefix(p) } : byId[p] }
        var taken = Set(chosen.compactMap { $0 })
        var spare = (wanted + items).filter { !$0.needsUnlock || wanted.map(\.id).contains($0.id) }
        return (0..<count).map { i in
            if i < chosen.count, let id = chosen[i], let item = byId[id] { return item }
            while let next = spare.first {
                spare.removeFirst()
                if taken.insert(next.id).inserted { return next }
            }
            return nil
        }
    }
}
