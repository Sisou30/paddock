import Foundation

/// Les règles de la machine qui chauffe la maison et des réglages d'une pièce, comme la tablette les applique
/// (`packages/core/src/domain/machine.ts`). Sans interface : les trois apps s'en servent.
struct MachineState: Equatable {
    let available: Bool
    let mode: String?
    /// Ses modes : toutes les options sauf celle qui l'arrête.
    let modes: [String]
    let off: Bool
    let cooling: Bool
    /// Un bouton marche / arrêt est proposé : il y a une option d'arrêt.
    let switchable: Bool
    private let stop: String?

    init(mode: String?, options: [String], available: Bool, stop: String?, cooling: String?) {
        self.available = available
        self.mode = available ? mode : nil
        self.stop = stop
        modes = options.filter { $0 != stop }
        off = stop != nil && self.mode == stop
        self.cooling = cooling != nil && self.mode == cooling
        switchable = stop.map(options.contains) ?? false
    }

    /// L'option à envoyer par le bouton marche / arrêt : l'arrêt, ou le dernier mode utilisé.
    func powerOption(last: String?) -> String? {
        guard available, switchable else { return nil }
        if !off { return stop }
        if let last, modes.contains(last) { return last }
        return modes.first
    }
}

struct NumberSetting {
    let available: Bool
    let value: Double?
    let min: Double, max: Double, step: Double

    init(_ e: HAEntity?) {
        available = e?.available ?? false
        value = available ? e?.number : nil
        min = e?.double("min") ?? 5
        max = e?.double("max") ?? 35
        let s = e?.double("step") ?? 0
        step = s > 0 ? s : 0.5
    }

    /// Un cran de plus ou de moins, dans les limites ; nil quand il ne peut pas bouger.
    func stepped(_ direction: Double, from: Double? = nil) -> Double? {
        guard available, let v = from ?? value else { return nil }
        let next = Swift.max(min, Swift.min(max, ((v + direction * step) * 100).rounded() / 100))
        return next == v ? nil : next
    }
}

enum HeatingRules {
    private static let noFault: Set<String> = ["", "0", "none", "no error", "ok"]

    /// Le code d'erreur d'un capteur, nil quand tout va bien (ou qu'on ne sait rien).
    static func fault(_ e: HAEntity?) -> String? {
        guard let e, e.available else { return nil }
        return noFault.contains(e.state.trimmingCharacters(in: .whitespaces).lowercased()) ? nil : e.state
    }

    private static let localFormat: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f
    }()

    static func local(_ d: Date) -> String { localFormat.string(from: d) }

    /// La date d'une entité `datetime` (instant) ou `input_datetime` (heure locale).
    static func date(_ e: HAEntity?) -> Date? {
        guard let e, e.available else { return nil }
        return e.domain == "input_datetime" ? localFormat.date(from: e.state) : HADate.parse(e.state)
    }

    /// Le service qui écrit une date, selon le domaine de l'entité.
    static func dateCall(_ entity: String, _ d: Date) -> (domain: String, service: String, data: [String: Any]) {
        if entity.hasPrefix("input_datetime.") { return ("input_datetime", "set_datetime", ["entity_id": entity, "datetime": local(d)]) }
        return ("datetime", "set_value", ["entity_id": entity, "datetime": HADate.iso(d)])
    }

    /// Les boutons de la tuile d'accueil : les modes qu'a le thermostat (les usuels tant qu'il n'a rien dit).
    static func thermostatModes(_ own: [String]) -> [String] {
        let shown = ["heat", "cool", "heat_cool", "off", "auto"].filter(own.contains)
        return shown.isEmpty ? ["heat", "off", "auto"] : shown
    }

    /// Ce que dit le thermostat (`hvac_action`) ; s'il n'en dit rien, sous la consigne c'est qu'il chauffe, comme sur la tablette.
    static func isHeating(mode: String, action: String?, current: Double?, target: Double?) -> Bool {
        if mode == "off" || mode == "unavailable" || mode == "unknown" { return false }
        if let action { return action == "heating" }
        guard mode != "cool", let current, let target else { return false }
        return current < target - 0.05
    }

    /// La seule ligne sous le thermostat de l'accueil : l'absence de la maison passe avant une dérogation.
    enum HomeNotice: Equatable { case absence, override }
    static func homeNotice(absent: Bool, forced: Bool) -> HomeNotice? { absent ? .absence : forced ? .override : nil }

    static func numberDomain(_ entity: String) -> String { entity.hasPrefix("input_number.") ? "input_number" : "number" }

    /// La ligne sous le grand chiffre de la machine : la panne d'abord, puis l'absence, sinon ce qu'est le chiffre et les relevés.
    static func status(available: Bool, fault: String?, absent: Bool, back: Date?, caption: String?, values: [String], off: Bool) -> String {
        if !available { return "Hors ligne" }
        if let fault { return "Erreur \(fault)" }
        if absent {
            guard let back else { return "Absence" }
            return "Absence jusqu’au \(back.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))"
        }
        return ((off ? ["Arrêté"] : []) + [caption].compactMap { $0 } + values).joined(separator: " · ")
    }

    private static let currencies = ["€": "€", "EUR": "€", "$": "$", "USD": "$", "£": "£", "GBP": "£", "CHF": "CHF"]

    /// Un relevé tel qu'on l'écrit : l'argent garde ses centimes, un nombre rond sans décimale (sauf une température).
    static func reading(_ e: HAEntity?) -> String {
        guard let e, e.available else { return "—" }
        guard let n = e.number else { return e.state }
        var unit = e.string("unit_of_measurement")
        let money = unit.flatMap { currencies[$0] }
        if let money { unit = money }
        let digits = money != nil ? 2 : (n.rounded() == n && unit?.hasPrefix("°") != true ? 0 : 1)
        let text = String(format: "%.\(digits)f", n).replacingOccurrences(of: ".", with: ",")
        return unit.map { "\(text) \($0)" } ?? text
    }
}
