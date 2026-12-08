import Foundation

/// Automatisations Paddock : les modes (un bouton règle plusieurs appareils) et les horaires (ils agissent tout seuls).
/// Elles sont gardées et exécutées par l'intégration Paddock dans Home Assistant ; l'app les affiche et les modifie.
/// Mêmes formes et mêmes règles que sur la tablette (paddock : `packages/core/src/domain/automations.ts`).

enum AutoStatus { case loading, ready, unsupported }

enum AutoTrigger: Equatable {
    /// Un bouton dans l'app
    case manual
    /// À `at` (« 06:00 ») ; avec `end`, ce qui a été allumé s'éteint à ce moment-là
    case time(at: String, end: String?)
    /// `offset` minutes après (négatif : avant) le lever (`sunrise`) ou le coucher (`sunset`) du soleil
    case sun(event: String, offset: Int)
    /// `everyone_left` : la dernière personne s'en va ; `someone_arrived` : la première rentre
    case presence(event: String)

    var kind: String {
        switch self { case .manual: "manual"; case .time: "time"; case .sun: "sun"; case .presence: "presence" }
    }
}

struct AutoAction: Equatable {
    var entity: String
    /// on, off, open, close, position, scene
    var kind: String
    /// Position du volet en % (kind == position)
    var value: Int?
}

struct Automation: Identifiable, Equatable {
    /// Donné par Home Assistant au premier enregistrement
    var uid: String?
    var name: String
    /// Nom d'icône Material Symbols, commun avec la tablette (voir `AutoIcon`)
    var icon: String
    var enabled = true
    var trigger: AutoTrigger
    /// 0 = lundi … 6 = dimanche ; nil = tous les jours. Sans effet sur un mode.
    var days: [Int]?
    var actions: [AutoAction] = []

    var id: String { uid ?? "new" }
    var isMode: Bool { trigger == .manual }
    func action(for entity: String) -> AutoAction? { actions.first { $0.entity == entity } }

    static func new(mode: Bool) -> Automation {
        mode ? Automation(name: "", icon: "bolt", trigger: .manual) : Automation(name: "", icon: "schedule", trigger: .time(at: "07:00", end: nil))
    }

    init(uid: String? = nil, name: String, icon: String, enabled: Bool = true, trigger: AutoTrigger, days: [Int]? = nil, actions: [AutoAction] = []) {
        self.uid = uid; self.name = name; self.icon = icon; self.enabled = enabled; self.trigger = trigger; self.days = days; self.actions = actions
    }

    init?(json: [String: Any]) {
        guard let name = json["name"] as? String, let t = json["trigger"] as? [String: Any], let type = t["type"] as? String else { return nil }
        switch type {
        case "manual": trigger = .manual
        case "time":
            guard let at = t["at"] as? String else { return nil }
            trigger = .time(at: at, end: t["end"] as? String)
        case "sun": trigger = .sun(event: t["event"] as? String ?? "sunset", offset: (t["offset"] as? NSNumber)?.intValue ?? 0)
        case "presence": trigger = .presence(event: t["event"] as? String ?? "everyone_left")
        default: return nil
        }
        let chosen = (t["days"] as? [NSNumber])?.map(\.intValue) ?? []
        days = chosen.isEmpty ? nil : chosen
        uid = json["id"] as? String
        self.name = name
        icon = json["icon"] as? String ?? "bolt"
        enabled = json["enabled"] as? Bool ?? true
        actions = (json["actions"] as? [[String: Any]] ?? []).compactMap { a in
            guard let entity = a["entity"] as? String, let kind = a["do"] as? String else { return nil }
            return AutoAction(entity: entity, kind: kind, value: (a["value"] as? NSNumber)?.intValue)
        }
    }

    /// Ce qu'on envoie à Home Assistant.
    var json: [String: Any] {
        var t: [String: Any] = ["type": trigger.kind]
        switch trigger {
        case .manual: break
        case .time(let at, let end): t["at"] = at; if let end { t["end"] = end }
        case .sun(let event, let offset): t["event"] = event; t["offset"] = offset
        case .presence(let event): t["event"] = event
        }
        if !isMode, let days { t["days"] = days }
        var out: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespaces), "icon": icon, "enabled": enabled, "trigger": t,
            "actions": actions.map { a -> [String: Any] in
                var x: [String: Any] = ["entity": a.entity, "do": a.kind]
                if let v = a.value { x["value"] = v }
                return x
            },
        ]
        if let uid { out["id"] = uid }
        return out
    }

    /// Règle, change ou retire (nil) ce que l'automatisation fait d'un appareil.
    mutating func set(_ entity: String, _ action: (kind: String, value: Int?)?) {
        actions.removeAll { $0.entity == entity }
        if let action { actions.append(AutoAction(entity: entity, kind: action.kind, value: action.value)) }
    }

    /// Toute la semaine quand aucun jour n'est choisi.
    var activeDays: [Int] { isMode ? [] : (days?.isEmpty == false ? days! : Array(0 ... 6)) }

    mutating func toggle(day: Int) {
        var next = days ?? Array(0 ... 6)
        if let i = next.firstIndex(of: day) { next.remove(at: i) } else { next.append(day) }
        next.sort()
        // les sept jours = tous les jours = aucune restriction
        days = next.count == 7 || next.isEmpty ? nil : next
    }

    /// Ce qui empêche d'enregistrer (Home Assistant vérifie de nouveau).
    var problem: String? {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Donnez-lui un nom." }
        if actions.isEmpty { return "Choisissez au moins un appareil." }
        if case .time(let at, let end) = trigger, let end, end == at { return "L'heure de fin doit être différente de l'heure de début." }
        return nil
    }

    /// Les modes d'abord, puis par heure, puis les autres : le même ordre que sur la tablette.
    static func sorted(_ list: [Automation]) -> [Automation] {
        func rank(_ a: Automation) -> String {
            switch a.trigger { case .manual: "0"; case .time(let at, _): "1" + at; case .sun(let event, _): "2" + event; case .presence: "3" }
        }
        return list.sorted { (rank($0), $0.name) < (rank($1), $1.name) }
    }
}

// MARK: - Textes

extension Automation {
    private static let dayNames = ["lun", "mar", "mer", "jeu", "ven", "sam", "dim"]

    /// « En semaine », « Le week-end », « Tous les jours », ou les jours un par un.
    var daysText: String {
        let d = activeDays
        if d.count == 7 { return "Tous les jours" }
        if d == [0, 1, 2, 3, 4] { return "En semaine" }
        if d == [5, 6] { return "Le week-end" }
        return d.map { Self.dayNames[$0] }.joined(separator: " ")
    }

    /// Le moment seul : « 06:00 → 08:00 », « Coucher du soleil +15 min », « Tout le monde est parti » ; rien pour un mode.
    var momentText: String {
        switch trigger {
        case .manual: return ""
        case .time(let at, let end): return end.map { "\(at) → \($0)" } ?? at
        case .presence(let event): return event == "everyone_left" ? "Tout le monde est parti" : "Quelqu'un rentre"
        case .sun(let event, let offset):
            let base = event == "sunrise" ? "Lever du soleil" : "Coucher du soleil"
            return offset == 0 ? base : "\(base) \(offset > 0 ? "+" : "−")\(abs(offset)) min"
        }
    }

    var whenText: String { isMode ? "" : "\(daysText) · \(momentText)" }

    /// Un appareil : « Pompe · Allumer » ; plusieurs : « 3 volets · 2 lumières ».
    var whatText: String {
        let known = actions.compactMap { a in AutoDevice.all.first { $0.entity == a.entity }.map { (action: a, device: $0) } }
        if known.isEmpty { return "Aucun appareil" }
        if known.count == 1, let one = known.first {
            let choice = one.device.choices.first { $0.kind == one.action.kind && ($0.kind != "position" || $0.value == one.action.value) }
            return "\(one.device.long) · \(choice?.label ?? one.action.kind)"
        }
        func count(_ kinds: [AutoDevice.Kind]) -> Int { known.filter { kinds.contains($0.device.kind) }.count }
        var parts: [String] = []
        if count([.cover, .gate]) > 0 { parts.append(Fmt.plural(count([.cover, .gate]), "volet", "volets")) }
        if count([.light]) > 0 { parts.append(Fmt.plural(count([.light]), "lumière", "lumières")) }
        if count([.device, .scene]) > 0 { parts.append(Fmt.plural(count([.device, .scene]), "appareil", "appareils")) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Appareils

/// Un appareil qu'une automatisation peut régler, avec les choix proposés.
/// La liste vient de `HomeConfig` ; Home Assistant refuse ceux qui ne sont pas dans `paddock.yaml`.
struct AutoDevice: Identifiable, Equatable {
    enum Kind { case light, device, cover, scene, gate }
    struct Choice: Identifiable, Equatable {
        let kind: String
        var value: Int?
        let label: String
        var id: String { kind + (value.map { String($0) } ?? "") }
    }

    let entity: String
    /// Nom dans l'éditeur (sous le titre de sa pièce) et nom complet, pour les résumés
    let name: String
    let long: String
    /// Pièce ou famille
    let group: String
    let symbol: String
    let kind: Kind
    var id: String { entity }

    var choices: [Choice] {
        switch kind {
        case .light, .device: [.init(kind: "on", label: "Allumer"), .init(kind: "off", label: "Éteindre")]
        case .cover: [.init(kind: "open", label: "Ouvrir"), .init(kind: "position", value: 20, label: "Entrouvert"), .init(kind: "position", value: 50, label: "50 %"), .init(kind: "close", label: "Fermer")]
        case .scene: [.init(kind: "scene", label: "Activer")]
        // rien n'ouvre la maison tout seul
        case .gate: [.init(kind: "close", label: "Fermer")]
        }
    }

    /// Built from the settings of the home each time: they can change while the app runs.
    static var all: [AutoDevice] {
        var out: [AutoDevice] = HomeConfig.lights.map { AutoDevice(entity: $0.entity, name: $0.name, long: $0.name, group: $0.room, symbol: $0.icon, kind: .light) }
        for group in HomeConfig.coverGroups {
            for cover in group.covers {
                let alone = cover.name == group.name
                out.append(.init(entity: cover.entity, name: "Volet \(cover.name)", long: alone ? "Volet \(cover.name)" : "Volet \(cover.name) · \(group.name)",
                                 group: group.name, symbol: "blinds.horizontal.closed", kind: .cover))
            }
        }
        out += HomeConfig.scenes.map { AutoDevice(entity: $0.entity, name: $0.name, long: $0.name, group: "Scènes", symbol: $0.icon, kind: .scene) }
        for d in [HomeConfig.poolDevice].compactMap({ $0 }) + HomeConfig.outdoorDevices {
            out.append(.init(entity: d.entity, name: d.name, long: d.name, group: "Extérieur", symbol: d.icon, kind: .device))
        }
        if !HomeConfig.amp.isEmpty { out.append(.init(entity: HomeConfig.amp, name: "Ampli", long: "Ampli", group: "Cinéma", symbol: "hifispeaker.fill", kind: .device)) }
        if !HomeConfig.gate.isEmpty {
            let name = HomeConfig.gateName.isEmpty ? "Portail" : HomeConfig.gateName
            out.append(.init(entity: HomeConfig.gate, name: name, long: name, group: "Entrée", symbol: "door.garage.closed", kind: .gate))
        }
        return out
    }

    /// Les pièces et familles, dans l'ordre de la liste.
    static var groups: [String] { all.reduce(into: [String]()) { if !$0.contains($1.group) { $0.append($1.group) } } }
}

/// Icônes d'automatisation : le nom gardé par Home Assistant est celui de la tablette (Material Symbols),
/// le téléphone l'affiche avec le symbole SF qui lui correspond.
enum AutoIcon {
    static let all: [(name: String, symbol: String)] = [
        ("bolt", "bolt.fill"), ("logout", "figure.walk.departure"), ("login", "figure.walk.arrival"), ("bedtime", "moon.fill"),
        ("wb_sunny", "sun.max.fill"), ("wb_twilight", "sunset.fill"), ("schedule", "clock.fill"), ("blinds", "blinds.horizontal.closed"),
        ("lightbulb", "lightbulb.fill"), ("valve", "spigot.fill"), ("park", "tree.fill"), ("movie", "film.fill"),
        ("flight_takeoff", "airplane.departure"), ("home", "house.fill"),
    ]
    static func symbol(_ name: String) -> String { all.first { $0.name == name }?.symbol ?? "bolt.fill" }
}
