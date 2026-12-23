import Foundation

/// Automatisations Paddock : les modes (un bouton règle plusieurs appareils) et les horaires (ils agissent tout seuls).
/// Elles sont gardées et exécutées par l'intégration Paddock dans Home Assistant ; l'app les affiche et les modifie.
/// Mêmes formes et mêmes règles que sur la tablette (paddock : `packages/core/src/domain/automations.ts`,
/// vérifiées côté Home Assistant par `custom_components/paddock/automations_model.py`) : changer les trois ensemble.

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
    /// Un capteur de paddock.yaml passe à `on` (il détecte) ou `off` ; avec `delay`, une fois resté ainsi tant de minutes
    case sensor(entity: String, event: String, delay: Int)

    var kind: String {
        switch self { case .manual: "manual"; case .time: "time"; case .sun: "sun"; case .presence: "presence"; case .sensor: "sensor" }
    }
}

/// Ce qui doit être vrai quand le déclencheur arrive, sinon rien ne se passe.
enum AutoCondition: Equatable {
    /// nobody_home · someone_home (les personnes de paddock.yaml)
    case presence(String)
    /// day · night
    case sun(String)
    /// De `after` à `before` (« 22:00 » à « 06:00 » passe par minuit)
    case time(after: String, before: String)
    /// Un appareil de paddock.yaml : on / off, open / closed
    case device(entity: String, state: String)
    /// Un capteur de paddock.yaml : on (il détecte) / off
    case sensor(entity: String, state: String)

    var kind: String {
        switch self { case .presence: "presence"; case .sun: "sun"; case .time: "time"; case .device: "device"; case .sensor: "sensor" }
    }
    var entity: String? {
        switch self { case .device(let e, _), .sensor(let e, _): e; default: nil }
    }

    static let order = ["presence", "sun", "time", "device", "sensor"]

    init?(json c: [String: Any]) {
        let state = c["state"] as? String ?? ""
        switch c["type"] as? String {
        case "presence": self = .presence(state)
        case "sun": self = .sun(state)
        case "time":
            guard let a = c["after"] as? String, let b = c["before"] as? String else { return nil }
            self = .time(after: a, before: b)
        case "device":
            guard let e = c["entity"] as? String else { return nil }
            self = .device(entity: e, state: state)
        case "sensor":
            guard let e = c["entity"] as? String else { return nil }
            self = .sensor(entity: e, state: state)
        default: return nil
        }
    }

    var json: [String: Any] {
        switch self {
        case .presence(let s), .sun(let s): ["type": kind, "state": s]
        case .time(let a, let b): ["type": kind, "after": a, "before": b]
        case .device(let e, let s), .sensor(let e, let s): ["type": kind, "entity": e, "state": s]
        }
    }
}

struct AutoAction: Equatable {
    var entity: String
    /// on, off, open, close, position, brightness, scene, heat, auto
    var kind: String
    /// Position du volet ou luminosité en % ; température demandée au chauffage en °C
    var value: Double?
    /// Réglage demandé au chauffage (heat) : « comfort », « eco »… Absent : celui qu'il a.
    var preset: String?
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
    /// Jamais sur un mode
    var conditions: [AutoCondition] = []
    /// Vrai : une seule condition vraie suffit (à partir de deux)
    var anyCondition = false
    /// Les lumières et prises allumées s'éteignent après tant de minutes
    var offAfter: Int?

    var id: String { uid ?? "new" }
    var isMode: Bool { trigger == .manual }
    func action(for entity: String) -> AutoAction? { actions.first { $0.entity == entity } }

    static func new(mode: Bool) -> Automation {
        mode ? Automation(name: "", icon: "bolt", trigger: .manual) : Automation(name: "", icon: "schedule", trigger: .time(at: "07:00", end: nil))
    }

    init(uid: String? = nil, name: String, icon: String, enabled: Bool = true, trigger: AutoTrigger, days: [Int]? = nil, actions: [AutoAction] = []) {
        self.uid = uid; self.name = name; self.icon = icon; self.enabled = enabled; self.trigger = trigger; self.days = days; self.actions = actions
    }

    /// Ce qu'envoie l'intégration. Un déclencheur inconnu (une intégration plus récente que l'app) donne nil.
    init?(json: [String: Any]) {
        guard let name = json["name"] as? String, let t = json["trigger"] as? [String: Any], let type = t["type"] as? String else { return nil }
        switch type {
        case "manual": trigger = .manual
        case "time":
            guard let at = t["at"] as? String else { return nil }
            trigger = .time(at: at, end: t["end"] as? String)
        case "sun": trigger = .sun(event: t["event"] as? String ?? "sunset", offset: (t["offset"] as? NSNumber)?.intValue ?? 0)
        case "presence": trigger = .presence(event: t["event"] as? String ?? "everyone_left")
        case "sensor":
            guard let entity = t["entity"] as? String else { return nil }
            trigger = .sensor(entity: entity, event: t["event"] as? String ?? "on", delay: (t["for"] as? NSNumber)?.intValue ?? 0)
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
            return AutoAction(entity: entity, kind: kind, value: (a["value"] as? NSNumber)?.doubleValue, preset: a["preset"] as? String)
        }
        conditions = (json["conditions"] as? [[String: Any]] ?? []).compactMap(AutoCondition.init(json:))
        anyCondition = json["match"] as? String == "any"
        offAfter = (json["offAfter"] as? NSNumber)?.intValue
    }

    /// Ce qu'on envoie à Home Assistant : tout ce que l'automatisation a, pour que rien ne se perde.
    var json: [String: Any] {
        var t: [String: Any] = ["type": trigger.kind]
        switch trigger {
        case .manual: break
        case .time(let at, let end): t["at"] = at; if let end { t["end"] = end }
        case .sun(let event, let offset): t["event"] = event; t["offset"] = offset
        case .presence(let event): t["event"] = event
        case .sensor(let entity, let event, let delay): t["entity"] = entity; t["event"] = event; if delay > 0 { t["for"] = delay }
        }
        if !isMode, let days { t["days"] = days }
        var out: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespaces), "icon": icon, "enabled": enabled, "trigger": t,
            "actions": actions.map { a -> [String: Any] in
                var x: [String: Any] = ["entity": a.entity, "do": a.kind]
                if let v = a.value {
                    // la position et la luminosité sont des nombres entiers ; la température va au demi-degré
                    x["value"] = a.kind == "heat" ? v as Any : Int(v.rounded()) as Any
                }
                if let p = a.preset, a.kind == "heat" { x["preset"] = p }
                return x
            },
        ]
        if !isMode, !conditions.isEmpty { out["conditions"] = conditions.map(\.json) }
        if !isMode, anyCondition, conditions.count >= 2 { out["match"] = "any" }
        if let offAfter, offAfter > 0 { out["offAfter"] = offAfter }
        if let uid { out["id"] = uid }
        return out
    }

    /// Règle, change ou retire (nil) ce que l'automatisation fait d'un appareil.
    mutating func set(_ entity: String, _ action: (kind: String, value: Double?)?, preset: String? = nil) {
        actions.removeAll { $0.entity == entity }
        if let action { actions.append(AutoAction(entity: entity, kind: action.kind, value: action.value, preset: preset)) }
    }

    /// Change le déclencheur ; les conditions qui n'ont plus de sens avec lui s'en vont.
    mutating func setTrigger(_ next: AutoTrigger) {
        trigger = next
        let kinds = Self.conditionKinds(next)
        conditions.removeAll { !kinds.contains($0.kind) }
    }

    /// Aucune pour un bouton, et jamais celle du déclencheur lui-même ; appareils et capteurs toujours.
    static func conditionKinds(_ trigger: AutoTrigger) -> [String] {
        trigger == .manual ? [] : AutoCondition.order.filter { ["device", "sensor"].contains($0) || $0 != trigger.kind }
    }

    /// La condition d'un genre (présence, soleil, heure), s'il y en a une.
    func condition(_ kind: String) -> AutoCondition? { conditions.first { $0.kind == kind && $0.entity == nil } }
    func condition(entity: String) -> AutoCondition? { conditions.first { $0.entity == entity } }

    /// Pose, change ou retire (nil) une condition ; elles gardent le même ordre quel que soit celui des appuis.
    mutating func setCondition(kind: String, entity: String? = nil, _ next: AutoCondition?) {
        if let i = conditions.firstIndex(where: { $0.kind == kind && $0.entity == entity }) {
            if let next { conditions[i] = next } else { conditions.remove(at: i) }
        } else if let next {
            conditions.append(next)
        }
        conditions = conditions.enumerated().sorted {
            let a = AutoCondition.order.firstIndex(of: $0.element.kind) ?? 9, b = AutoCondition.order.firstIndex(of: $1.element.kind) ?? 9
            return a != b ? a < b : $0.offset < $1.offset
        }.map(\.element)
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

    static let maxDeviceConditions = 8, maxSensorConditions = 8

    /// Ce qui empêche d'enregistrer (Home Assistant vérifie de nouveau).
    var problem: String? {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Donne-lui un nom." }
        if actions.isEmpty { return "Choisis au moins un appareil." }
        if case .time(let at, let end) = trigger, let end, end == at { return "L'heure de fin doit être différente de l'heure de début." }
        if case .sensor(let entity, _, _) = trigger, entity.isEmpty { return "Choisis un capteur." }
        if case .time(let a, let b)? = condition("time"), a == b { return "Les deux heures de la condition doivent être différentes." }
        if conditions.filter({ $0.kind == "device" }).count > Self.maxDeviceConditions || conditions.filter({ $0.kind == "sensor" }).count > Self.maxSensorConditions {
            return "Huit appareils et huit capteurs au plus dans les conditions."
        }
        return nil
    }

    /// Les modes d'abord, puis par heure, puis les autres : le même ordre que sur la tablette.
    static func sorted(_ list: [Automation]) -> [Automation] {
        func rank(_ a: Automation) -> String {
            switch a.trigger { case .manual: "0"; case .time(let at, _): "1" + at; case .sun(let event, _): "2" + event; case .presence: "3"; case .sensor: "4" }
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

    /// Le moment seul : « 06:00 → 08:00 », « Coucher du soleil +15 min », « Présence Bureau : détecté » ; rien pour un mode.
    var momentText: String {
        switch trigger {
        case .manual: return ""
        case .time(let at, let end): return end.map { "\(at) → \($0)" } ?? at
        case .presence(let event): return event == "everyone_left" ? "Tout le monde est parti" : "Quelqu'un rentre"
        case .sun(let event, let offset):
            let base = event == "sunrise" ? "Lever du soleil" : "Coucher du soleil"
            return offset == 0 ? base : "\(base) \(offset > 0 ? "+" : "−")\(abs(offset)) min"
        case .sensor(let entity, let event, let delay):
            let text = AutoSensor.text(entity, event)
            return delay > 0 ? "\(text) depuis \(delay) min" : text
        }
    }

    var whenText: String {
        if isMode { return "" }
        // un capteur fait déjà une longue ligne, et « tous les jours » n'apprend pas grand-chose
        if case .sensor = trigger, activeDays.count == 7 { return momentText }
        return "\(daysText) · \(momentText)"
    }

    /// « si personne à la maison, de nuit, Portail : fermé » ; « … ou … » quand une seule suffit.
    var conditionsText: String {
        let devices = AutoDevice.all
        let parts = conditions.map { c -> String in
            switch c {
            case .presence(let s): s == "nobody_home" ? "si personne à la maison" : "si quelqu'un à la maison"
            case .sun(let s): s == "day" ? "de jour" : "de nuit"
            case .time(let a, let b): "entre \(a) et \(b)"
            case .device(let e, let s): "\(devices.first { $0.entity == e }?.name ?? "Appareil retiré") : \(AutoDevice.stateLabel(s).lowercased())"
            case .sensor(let e, let s): AutoSensor.text(e, s)
            }
        }
        return parts.joined(separator: anyCondition && conditions.count >= 2 ? " ou " : ", ")
    }

    var offAfterText: String? { offAfter.map { "éteindre après \($0) min" } }

    /// Un appareil : « Pompe · Allumer », « Chauffage · Confort » ; plusieurs : « 3 volets · 2 lumières ».
    var whatText: String {
        let known = actions.compactMap { a in AutoDevice.all.first { $0.entity == a.entity }.map { (action: a, device: $0) } }
        if known.isEmpty { return "Aucun appareil" }
        if known.count == 1, let one = known.first { return "\(one.device.long) · \(AutoDevice.actionLabel(one.action))" }
        func count(_ kinds: [AutoDevice.Kind]) -> Int { known.filter { kinds.contains($0.device.kind) }.count }
        var parts: [String] = []
        if count([.cover, .gate]) > 0 { parts.append(Fmt.plural(count([.cover, .gate]), "volet", "volets")) }
        if count([.light]) > 0 { parts.append(Fmt.plural(count([.light]), "lumière", "lumières")) }
        if count([.device, .scene, .climate]) > 0 { parts.append(Fmt.plural(count([.device, .scene, .climate]), "appareil", "appareils")) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Capteurs

/// Un capteur que les automatisations (et l'alarme) peuvent écouter : seulement ceux que nomme paddock.yaml.
struct AutoSensor: Identifiable, Equatable {
    let entity: String
    let name: String
    let symbol: String
    /// Ses deux états en mots (« Ouverte » / « Fermée » pour une porte) ; sinon « Détecté » / « Rien »
    var on: String?
    var off: String?
    var id: String { entity }

    func label(_ state: String) -> String { (state == "on" ? on : off) ?? (state == "on" ? "Détecté" : "Rien") }

    /// `automations.sensors`, les détecteurs de présence des lumières, les capteurs « personne » des caméras.
    static var all: [AutoSensor] {
        var out = HomeConfig.listedSensors.map { AutoSensor(entity: $0.entity, name: $0.name, symbol: $0.symbol, on: $0.on, off: $0.off) }
        for light in HomeConfig.lights where !light.presence.isEmpty {
            // au nom de la lumière, ou de la pièce quand plusieurs lumières le partagent
            let shared = HomeConfig.lights.filter { $0.presence == light.presence }.count > 1
            out.append(AutoSensor(entity: light.presence, name: "Présence \(shared ? light.room : light.name)", symbol: "figure.stand"))
        }
        for cam in HomeConfig.cameras where !cam.person.isEmpty {
            out.append(AutoSensor(entity: cam.person, name: "Personne \(cam.name)", symbol: "figure.walk"))
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0.entity).inserted }
    }

    static func name(_ entity: String) -> String { all.first { $0.entity == entity }?.name ?? "Capteur retiré" }
    static func label(_ entity: String, _ state: String) -> String {
        all.first { $0.entity == entity }?.label(state) ?? (state == "on" ? "Détecté" : "Rien")
    }
    /// « Présence Bureau : rien »
    static func text(_ entity: String, _ state: String) -> String { "\(name(entity)) : \(label(entity, state).lowercased())" }

    static let delays = [0, 1, 5, 15, 30]
}

// MARK: - Appareils

/// Un appareil qu'une automatisation peut régler, avec les choix proposés.
/// La liste vient de `HomeConfig` ; Home Assistant refuse ceux qui ne sont pas dans `paddock.yaml`.
struct AutoDevice: Identifiable, Equatable {
    enum Kind { case light, device, cover, scene, gate, climate }
    struct Choice: Identifiable, Equatable {
        let kind: String
        var value: Double?
        let label: String
        var id: String { kind + (value.map { String(Int($0)) } ?? "") }
    }

    let entity: String
    /// Nom dans l'éditeur (sous le titre de sa pièce) et nom complet, pour les résumés
    let name: String
    let long: String
    /// Pièce ou famille
    let group: String
    let symbol: String
    let kind: Kind
    /// Une lumière qui peut varier
    var dims = false
    var id: String { entity }

    var choices: [Choice] {
        switch kind {
        case .light where dims:
            [.init(kind: "on", label: "Allumer"), .init(kind: "brightness", label: "Luminosité"), .init(kind: "brightness", value: 50, label: "50 %"), .init(kind: "off", label: "Éteindre")]
        case .light, .device: [.init(kind: "on", label: "Allumer"), .init(kind: "off", label: "Éteindre")]
        case .cover: [.init(kind: "open", label: "Ouvrir"), .init(kind: "position", value: 20, label: "Entrouvert"), .init(kind: "position", value: 50, label: "50 %"), .init(kind: "close", label: "Fermer")]
        case .scene: [.init(kind: "scene", label: "Activer")]
        // rien n'ouvre la maison tout seul
        case .gate: [.init(kind: "close", label: "Fermer")]
        case .climate: [.init(kind: "heat", label: "Chauffer"), .init(kind: "auto", label: "Auto"), .init(kind: "off", label: "Éteindre")]
        }
    }

    /// États qu'une condition peut demander ; aucun pour une scène.
    var states: [String] {
        switch kind { case .scene: []; case .cover, .gate: ["open", "closed"]; default: ["on", "off"] }
    }

    static func stateLabel(_ state: String) -> String {
        ["on": "Allumé", "off": "Éteint", "open": "Ouvert", "closed": "Fermé"][state] ?? state
    }

    static let presets = ["away": "Hors-gel", "eco": "Éco", "comfort": "Confort", "boost": "Boost",
                          "home": "Maison", "prog": "Programme", "sleep": "Nuit", "activity": "Activité", "none": "Aucun"]
    static let presetOrder = ["away", "eco", "comfort", "boost"]
    static func presetLabel(_ p: String) -> String { presets[p] ?? (p.prefix(1).uppercased() + p.dropFirst()) }

    /// « Allumer », « 50 % », « Entrouvert », « Confort », « 20,5° ».
    static func actionLabel(_ a: AutoAction) -> String {
        switch a.kind {
        case "on": "Allumer"
        case "off": "Éteindre"
        case "open": "Ouvrir"
        case "close": "Fermer"
        case "scene": "Activer"
        case "auto": "Auto"
        case "position": (a.value ?? 0) <= 20 ? "Entrouvert" : "\(Int(a.value ?? 0)) %"
        case "brightness": "\(Int(a.value ?? 0)) %"
        case "heat": a.preset.map(presetLabel) ?? a.value.map { degrees($0) } ?? "Chauffer"
        default: a.kind
        }
    }
    static func degrees(_ v: Double) -> String {
        (v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")) + "°"
    }

    /// Built from the settings of the home each time: they can change while the app runs.
    static var all: [AutoDevice] {
        var out: [AutoDevice] = []
        if HomeConfig.climate.hasPrefix("climate.") {
            let name = HomeConfig.climateName.isEmpty ? "Chauffage" : HomeConfig.climateName
            out.append(.init(entity: HomeConfig.climate, name: name, long: name, group: "Chauffage", symbol: "thermometer.medium", kind: .climate))
        }
        out += HomeConfig.lights.map {
            AutoDevice(entity: $0.entity, name: $0.name, long: $0.name, group: $0.room, symbol: $0.icon, kind: .light,
                       dims: $0.dimmable && $0.entity.hasPrefix("light."))
        }
        for group in HomeConfig.coverGroups {
            for cover in group.covers {
                let alone = cover.name == group.name
                out.append(.init(entity: cover.entity, name: "Volet \(cover.name)", long: alone ? "Volet \(cover.name)" : "Volet \(cover.name) · \(group.name)",
                                 group: group.name, symbol: "blinds.horizontal.closed", kind: .cover))
            }
        }
        out += HomeConfig.scenes.map { AutoDevice(entity: $0.entity, name: $0.name, long: $0.name, group: "Scènes", symbol: $0.icon, kind: .scene) }
        for d in ([HomeConfig.poolDevice].compactMap({ $0 }) + HomeConfig.poolDevices + HomeConfig.outdoorDevices).filter(\.switchable) {
            out.append(.init(entity: d.entity, name: d.name, long: d.name, group: "Extérieur", symbol: d.icon, kind: .device))
        }
        if !HomeConfig.amp.isEmpty { out.append(.init(entity: HomeConfig.amp, name: "Ampli", long: "Ampli", group: "Cinéma", symbol: "hifispeaker.fill", kind: .device)) }
        var seen = Set<String>()
        // each gate command leaves the other families; only a cover can be closed by an automation (as in the integration)
        let gates = HomeConfig.gates.filter(\.isCover)
        let gateCommands = Set(HomeConfig.gates.map(\.command))
        out = out.filter { !gateCommands.contains($0.entity) && seen.insert($0.entity).inserted }
        for gate in gates where seen.insert(gate.command).inserted {
            let name = gate.name.isEmpty ? "Portail" : gate.name
            out.append(.init(entity: gate.command, name: name, long: name, group: "Entrée", symbol: "door.garage.closed", kind: .gate))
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
        ("lightbulb", "lightbulb.fill"), ("local_fire_department", "flame.fill"), ("valve", "spigot.fill"), ("park", "tree.fill"), ("movie", "film.fill"),
        ("flight_takeoff", "airplane.departure"), ("home", "house.fill"),
    ]
    static func symbol(_ name: String) -> String { all.first { $0.name == name }?.symbol ?? "bolt.fill" }
}
