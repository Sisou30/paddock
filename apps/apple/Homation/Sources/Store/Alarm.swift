import Foundation

/// L'alarme de la maison, tenue et exécutée par l'intégration Paddock dans Home Assistant : la même sur tous les écrans.
/// Mêmes formes que sur la tablette (`packages/core/src/domain/alarm.ts`) et dans `custom_components/paddock/alarm_model.py`.
/// Le code ne quitte jamais Home Assistant : l'app sait seulement s'il y en a un.
struct PaddockAlarm: Equatable {
    /// disarmed → arming (délai de sortie) → armed → pending (délai d'entrée) → triggered → armed de nouveau
    enum Status: String { case disarmed, arming, armed, pending, triggered }

    struct Settings: Equatable {
        /// Capteurs de paddock.yaml qui la déclenchent une fois armée
        var sensors: [String] = []
        /// Secondes entre « Armer » et armée : le temps de sortir
        var exit = 60
        /// Secondes entre une détection et l'alarme : le temps de taper le code
        var entry = 30
        /// Minutes pendant lesquelles elle sonne, avant de se réarmer
        var duration = 3
        /// Armée toute seule quand la dernière personne a quitté la zone
        var autoArm = false
        var autoDisarm = false
        var zone = "zone.home"
        var ignoreUntracked = false
        /// Un essai : elle passe par ses états et tient son historique, rien d'autre
        var silent = true
        /// Téléphones de l'app Home Assistant prévenus (leurs services `notify.mobile_app_…`)
        var notify: [String] = []

        init() {}
        init(json j: [String: Any]) {
            sensors = j["sensors"] as? [String] ?? []
            exit = (j["exit"] as? NSNumber)?.intValue ?? 60
            entry = (j["entry"] as? NSNumber)?.intValue ?? 30
            duration = (j["duration"] as? NSNumber)?.intValue ?? 3
            autoArm = j["auto_arm"] as? Bool ?? false
            autoDisarm = j["auto_disarm"] as? Bool ?? false
            zone = j["zone"] as? String ?? "zone.home"
            ignoreUntracked = j["ignore_untracked"] as? Bool ?? false
            silent = j["silent"] as? Bool ?? true
            notify = j["notify"] as? [String] ?? []
        }
        var json: [String: Any] {
            ["sensors": sensors, "exit": exit, "entry": entry, "duration": duration, "auto_arm": autoArm, "auto_disarm": autoDisarm,
             "zone": zone, "ignore_untracked": ignoreUntracked, "silent": silent, "notify": notify]
        }
    }

    struct LogLine: Equatable { let at: Date; let what: String; let sensor: String? }

    var settings: Settings
    var hasCode: Bool
    var status: Status
    /// Depuis quand elle est dans cet état ; sert aussi à reconnaître une alerte déjà fermée
    var since: String
    /// Fin de l'état en cours quand il finit tout seul (arming, pending, triggered)
    var until: Date?
    /// Le capteur qui a détecté (pending, triggered)
    var sensor: String?
    var log: [LogLine]
    var lockedUntil: Date?
    /// Les téléphones qu'elle peut prévenir ; nil avec une intégration plus ancienne que 0.12.0
    var notifiers: [(service: String, name: String)]?

    static func == (a: PaddockAlarm, b: PaddockAlarm) -> Bool {
        a.settings == b.settings && a.hasCode == b.hasCode && a.status == b.status && a.since == b.since && a.until == b.until
            && a.sensor == b.sensor && a.log == b.log && a.lockedUntil == b.lockedUntil
            && a.notifiers?.map(\.service) == b.notifiers?.map(\.service)
    }

    init?(json j: [String: Any]) {
        guard let s = j["state"] as? [String: Any], let status = Status(rawValue: s["state"] as? String ?? "") else { return nil }
        settings = Settings(json: j["settings"] as? [String: Any] ?? [:])
        hasCode = j["has_code"] as? Bool ?? false
        self.status = status
        since = s["since"] as? String ?? ""
        until = (s["until"] as? String).flatMap(HADate.parse)
        sensor = s["sensor"] as? String
        log = (j["log"] as? [[String: Any]] ?? []).compactMap { l in
            guard let at = (l["at"] as? String).flatMap(HADate.parse), let what = l["what"] as? String else { return nil }
            return LogLine(at: at, what: what, sensor: l["sensor"] as? String)
        }
        lockedUntil = (j["locked_until"] as? String).flatMap(HADate.parse)
        notifiers = (j["notifiers"] as? [[String: Any]])?.compactMap { n in
            (n["service"] as? String).map { ($0, n["name"] as? String ?? $0) }
        }
    }

    /// Quelqu'un doit regarder maintenant : le délai d'entrée court, ou elle sonne.
    var asksForCode: Bool { status == .pending || status == .triggered }

    func secondsLeft(_ now: Date) -> Int? { until.map { max(0, Int(ceil($0.timeIntervalSince(now)))) } }
    func lockedFor(_ now: Date) -> Int { lockedUntil.map { max(0, Int(ceil($0.timeIntervalSince(now)))) } ?? 0 }

    static let exitDelays = [0, 30, 60, 120, 300, 600]
    static let entryDelays = [0, 15, 30, 60]
    static let durations = [1, 3, 5, 10]

    /// « 1:05 », « 0:09 »
    static func countdown(_ s: Int) -> String { "\(s / 60):" + String(format: "%02d", s % 60) }
    static func delayText(_ s: Int) -> String { s == 0 ? "Aucun" : s < 60 ? "\(s) s" : "\(s / 60) min" }
    static func isCode(_ code: String) -> Bool { (4 ... 8).contains(code.count) && code.allSatisfy(\.isASCII) && code.allSatisfy(\.isNumber) }

    /// Ce que Home Assistant a refusé, en mots.
    func refusal(_ reason: String, now: Date = Date()) -> String {
        switch reason {
        case "code": "Code incorrect"
        case "locked": "Trop d'essais : réessaie dans \(max(1, lockedFor(now))) s"
        case "sensors": "Choisis d'abord un capteur dans les réglages."
        case "armed": "Désarme l'alarme pour changer ses réglages."
        case "notify": "Ces téléphones ne peuvent pas être prévenus."
        default: "Refusé par Home Assistant (\(reason))."
        }
    }

    static func stateText(_ s: Status, time: String) -> String {
        switch s { case .disarmed: "Désarmée"; case .arming: "Active dans \(time)"; case .armed: "Armée"; case .pending: "Détection"; case .triggered: "Déclenchée" }
    }
    static func logText(_ what: String) -> String {
        ["arming": "Armement lancé", "armed": "Armée", "disarmed": "Désarmée", "pending": "Détection", "triggered": "Déclenchée",
         "ended": "Fin de l'alarme, réarmée", "wrong_code": "Code incorrect", "auto": "Tout le monde est parti",
         "auto_blocked": "Pas armée : personne non localisée", "auto_disarm": "Désarmée : quelqu'un est rentré"][what] ?? what
    }
    static func logSymbol(_ what: String) -> String {
        ["arming": "timer", "armed": "lock.shield.fill", "disarmed": "shield", "pending": "sensor.fill", "triggered": "bell.badge.fill",
         "ended": "arrow.counterclockwise", "wrong_code": "circle.grid.3x3.fill", "auto": "figure.walk.departure", "auto_blocked": "person.fill.questionmark", "auto_disarm": "figure.walk.arrival"][what] ?? "circle"
    }
}

// MARK: - Où sont les personnes, par rapport à la zone (mêmes règles que alarm.ts / alarm_model.whereabouts)

enum Whereabouts { case inside, outside, unknown }

extension PaddockAlarm {
    private static func circle(_ zone: HAEntity?) -> (lat: Double, lon: Double, radius: Double)? {
        guard let z = zone, let lat = z.double("latitude"), let lon = z.double("longitude"), let r = z.double("radius") else { return nil }
        return (lat, lon, r)
    }

    static func distance(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let rad = { (d: Double) in d * .pi / 180 }
        let a = pow(sin(rad(lat2 - lat1) / 2), 2) + cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(rad(lon2 - lon1) / 2), 2)
        return 2 * 6_371_000 * asin(sqrt(a))
    }

    static func whereabouts(_ person: HAEntity?, zone zoneID: String, entities: [String: HAEntity]) -> Whereabouts {
        guard let person, person.available, person.state != "unknown", !person.state.isEmpty, let zone = circle(entities[zoneID]) else { return .unknown }
        if let plat = person.double("latitude"), let plon = person.double("longitude") {
            let accuracy = min(person.double("gps_accuracy") ?? 0, zone.radius)
            return distance(zone.lat, zone.lon, plat, plon) - accuracy <= zone.radius ? .inside : .outside
        }
        if person.state == "not_home" { return .outside }
        let named = entities.values.first {
            $0.id.hasPrefix("zone.") && ((person.state == "home" && $0.id == "zone.home") || ($0.string("friendly_name") ?? "").lowercased() == person.state.lowercased())
        }
        guard let named else { return .outside }
        if named.id == zoneID { return .inside }
        if let small = circle(named), distance(zone.lat, zone.lon, small.lat, small.lon) <= zone.radius { return .inside }
        return .outside
    }

    /// Peut-elle s'armer toute seule ? nil quand oui ; sinon pourquoi pas : inside, unknown, nobody.
    static func mayArm(_ places: [Whereabouts], ignoreUntracked: Bool) -> String? {
        if places.contains(.inside) { return "inside" }
        if places.contains(.unknown), !ignoreUntracked { return "unknown" }
        if !places.contains(.outside) { return "nobody" }
        return nil
    }
}
