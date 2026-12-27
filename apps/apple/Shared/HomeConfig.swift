import Foundation

/// The home the apps show: what `paddock.yaml` says, as the Paddock integration serves it (`paddock/config`),
/// the same settings as the wall tablet. `apply` fills these values from a `PaddockConfig`; until the first
/// answer of Home Assistant they hold the last settings seen on this device (shared keychain, so the widgets
/// read them too), or nothing. Nothing about a real home is written in this file.
///
/// The values are plain statics, changed on the main thread only; a screen that must redraw when they change
/// watches `HomeStore.configVersion`.
enum HomeConfig {
    /// Proposed in the sign-in form; each person types their own address.
    static let defaultURL = "http://homeassistant.local:8123"
    /// The Paddock integration this app was made for (`MIN_INTEGRATION` in packages/core/src/domain/integration.ts)
    static let minIntegration = "0.12.0"

    /// "0.11.0" < "0.12.0" ; anything unreadable counts as older.
    static func olderThan(_ version: String?, _ wanted: String = minIntegration) -> Bool {
        guard let version, !version.isEmpty, version.allSatisfy({ $0.isNumber || $0 == "." }) else { return true }
        let a = version.split(separator: ".").map { Int($0) ?? 0 }, b = wanted.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0 ..< max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x < y }
        }
        return false
    }
    /// Push relay for the doorbell notification: none by default (registration is then skipped).
    /// the Paddock push relay (server/push-relay): it carries the notifications of the integration, encrypted for each phone
    static let pushRelay = "https://push.pad.how"

    /// False until settings were read (from Home Assistant or from this device).
    private(set) static var loaded = false

    struct Light: Identifiable { let id: String; let entity: String; let name: String; let room: String; let icon: String; var presence = ""; var dimmable = true }
    private(set) static var lights: [Light] = []
    private(set) static var lightRooms: [String] = []
    private(set) static var scenes: [(entity: String, name: String, icon: String)] = []

    struct Cover: Identifiable { let id: String; let entity: String; let name: String; let window: Bool }
    private(set) static var coverGroups: [(name: String, covers: [Cover])] = []
    /// What "open all" and "close all" move: every shutter but the roof windows (`window: true`), as on the tablet.
    static var allCovers: [Cover] { coverGroups.flatMap(\.covers).filter { !$0.window } }

    /// A switch of the Outdoor screen, with its two status texts.
    struct Device: Identifiable {
        let entity: String; let name: String; let icon: String; let on: String; let off: String
        var mode: String? = nil
        var boost: String? = nil
        var program: String? = nil
        var remaining: String? = nil
        var labels: [String: String] = [:]
        var id: String { entity }
        /// A sensor only says whether it runs: it cannot be switched.
        var switchable: Bool { !entity.hasPrefix("sensor.") && !entity.hasPrefix("binary_sensor.") }
    }
    private(set) static var poolDevice: Device?
    private(set) static var poolDevices: [Device] = []
    private(set) static var poolName = "Eau"
    private(set) static var poolProbe: (entity: String, name: String)?
    private(set) static var outdoorDevices: [Device] = []
    /// The pool pump (or ""), then the first two outdoor devices: what the fixed widget actions drive.
    static var pump: String { poolDevice.flatMap { $0.switchable ? $0.entity : nil } ?? "" }
    static var trees: String { outdoorDevices.first?.entity ?? "" }
    static var plug: String { outdoorDevices.dropFirst().first?.entity ?? "" }

    private(set) static var amp = ""
    private(set) static var projectorOn = "", projectorOff = ""
    private(set) static var screenDown = "", screenUp = ""
    private(set) static var cinema = ""
    /// One garage door or gate (`home.gates`, or the older `home.gate` as one garage door).
    struct GateSpec: Identifiable {
        let name: String; let type: String; let command: String; let sensor: String?; let openSeconds: Double; let travelSeconds: Double?; let alertAfter: Double
        var pedestrian: String? = nil
        var pedestrianSeconds: Double? = nil
        var pedestrianSensor: String? = nil
        var closesByItself = false
        /// switches that keep the gate, or its pedestrian opening, open while they are on
        var hold: String? = nil
        var pedestrianHold: String? = nil
        var id: String { command }
        var isCover: Bool { command.hasPrefix("cover.") }
        /// The service a press sends: `opening` only matters for a cover. A switch sends one pulse (monostable).
        func service(opening: Bool) -> (domain: String, service: String) {
            switch command.split(separator: ".").first.map(String.init) ?? "switch" {
            case "cover": return ("cover", opening ? "open_cover" : "close_cover")
            case "script": return ("script", "turn_on")
            case "button": return ("button", "press")
            default: return ("switch", "turn_on")
            }
        }
    }
    /// Every gate of the home; the home page shows the first two.
    private(set) static var gates: [GateSpec] = []
    /// The first gate: what the gate button of the widgets, the Mac and the Apple TV drives.
    static var firstGate: GateSpec? { gates.first }
    /// The entity that tells whether the first gate is open: its sensor, else its cover ("" without a gate).
    static var gateStateEntity: String { gates.first.map { $0.sensor ?? $0.command } ?? "" }
    /// "open", "closed", "opening" or "closing", whatever tells it: a cover gives its state, a sensor on/off.
    /// Other entities (a switch, a script) tell nothing, so they read as closed.
    static func gateWord(_ e: HAEntity) -> String {
        if e.id.hasPrefix("cover.") { return e.state }
        if e.id.hasPrefix("binary_sensor.") { return e.state == "on" ? "open" : "closed" }
        return "closed"
    }
    /// The first gate that is a cover, for the older screens and widgets that open a cover ("" when none).
    private(set) static var gate = "", gateName = ""
    /// Minutes ouvert avant l'alerte « portail ouvert » sur l'Accueil
    private(set) static var gateAlertAfter = 10.0
    /// The shutter the "office" widget action closes: none until widgets are set from the settings.
    static let office = ""
    private(set) static var climate = "", climateName = ""
    /// `automations.sensors` of paddock.yaml (the other sensors automations may use come from the lights and cameras)
    private(set) static var listedSensors: [(entity: String, name: String, symbol: String, on: String?, off: String?)] = []

    /// The rooms whose temperature the home page shows (`sidebar.indoor`, two at most).
    struct Indoor { let label: String; let icon: String; let temperature: String; let humidity: String }
    private(set) static var indoor: [Indoor] = []
    static var tempIn: String { indoor.first?.temperature ?? "" }
    static var humIn: String { indoor.first?.humidity ?? "" }
    static var tempBureau: String { indoor.dropFirst().first?.temperature ?? "" }
    static var humBureau: String { indoor.dropFirst().first?.humidity ?? "" }
    private(set) static var tempOut = "", humOut = "", tempPool = ""
    private(set) static var weather = ""
    private(set) static var vigilance = ""
    private(set) static var nextRain = ""
    private(set) static var summary = ""

    private(set) static var energyAuto = "", energySelf = "", battery = ""
    /// A sensor whose state is `charging`, `discharging` or `idle` (`energy.batteryState`): without it the direction is worked out from the level.
    private(set) static var batteryState = ""
    /// Tarif à couleur du jour (Tempo…) : couleur d'aujourd'hui, de demain, jours restants
    private(set) static var rate: PaddockConfig.Energy.Rate?
    /// Puissance du compteur en direct (W, kW, VA, kVA) ; compteur de gaz (statistiques journalières)
    private(set) static var energyPower = "", gas = ""
    private(set) static var batteryCapKwh: Double?
    private(set) static var batteryScaleKwh: Double?
    private(set) static var solar = "", grid = "", green = ""
    private(set) static var discharge = "", charge = ""
    /// The consumers of `energy.consumers`, drawn as their own lines on the day chart (at most three, in order).
    private(set) static var consumers: [(entity: String, name: String)] = []

    /// A second robot, driven simply (start, pause, dock): the first of `cleaning.robots` that is not the house's.
    private(set) static var vacuum = ""
    private(set) static var vacuumBattery = ""
    /// The robot of the house: the first of `cleaning.robots` with rooms or modes, otherwise the first.
    private(set) static var vacuumHouse = ""
    private(set) static var vacuumName = ""
    private(set) static var vacuumHouseName = ""
    /// The house's robot as `paddock.yaml` describes it (its kinds, readings and alerts).
    private(set) static var vacuumHouseRobot: PaddockConfig.Cleaning.Robot?
    private(set) static var vacuumHouseMode = ""
    private(set) static var vacuumHouseError = ""
    private(set) static var vacuumRooms: [(area: String, name: String)] = []
    private(set) static var vacuumKinds: [(id: String, label: String, symbol: String)] = []
    private(set) static var vacuumLevels: [(id: String, label: String, symbol: String)] = []
    private(set) static var vacuumOptions: [String: [String: String]] = [:]
    private(set) static var vacuumDefault = (kind: "", level: "")
    private(set) static var vacuumZones: [(id: String, name: String, symbol: String, rooms: [String])] = []
    private(set) static var vacuumModes: [String: String] = [:]

    private(set) static var media = "", remote = ""

    /// speakers: [player, name, players grouped with it, symbol]
    private(set) static var speakers: [(entity: String, name: String, members: [String], symbol: String)] = []
    private(set) static var defaultSpeaker = ""
    private(set) static var playlistName = ""

    private(set) static var people: [(name: String, entity: String, photo: Bool)] = []
    private(set) static var calendars: [String] = []
    private(set) static var batteries: [String] = []
    private(set) static var batteryLow = 10.0
    private(set) static var openings: [(entity: String, name: String)] = []

    // MARK: cameras
    struct Camera: Identifiable { let id: String; let name: String; let person: String; var actions: [PaddockConfig.Cameras.Action] = []; var group = "" }

    /// What a camera button does, same rules as the tablet (`cameraActionCall`): a cover opens when closed and closes when open,
    /// nothing while it moves; script, scene and button start; the rest is switched on and off.
    enum CameraButton {
        static func moving(_ entity: String, state: String?) -> Bool { entity.hasPrefix("cover.") && (state == "opening" || state == "closing") }
        static func active(_ entity: String, state: String?) -> Bool { entity.hasPrefix("cover.") ? (state == "open" || moving(entity, state: state)) : state == "on" }
        static func press(_ entity: String, state: String?) -> (domain: String, service: String)? {
            let domain = String(entity.prefix { $0 != "." })
            if moving(entity, state: state) { return nil }
            if domain == "cover" { return (domain, active(entity, state: state) ? "close_cover" : "open_cover") }
            if domain == "button" || domain == "input_button" { return (domain, "press") }
            if domain == "script" || domain == "scene" { return (domain, "turn_on") }
            return ("homeassistant", active(entity, state: state) ? "turn_off" : "turn_on")
        }
    }
    private(set) static var cameras: [Camera] = []
    private(set) static var defaultCameraGroup = ""
    private(set) static var doorbellEvent = ""
    private(set) static var doorbellCamera = ""
    private(set) static var securityMain = ""
    private(set) static var securityAll: [String] = []
    private(set) static var eventsRoot = ""

    // MARK: gaming
    enum PS5 {
        fileprivate(set) static var name = ""
        fileprivate(set) static var console = ""
        fileprivate(set) static var power = ""
        fileprivate(set) static var status = "", lastOnline = "", nowPlaying = "", trophyLevel = "", onlineId = "", avatar = ""
        fileprivate(set) static var plus = "", nextLevel = "", platinum = "", gold = "", silver = "", bronze = ""
        /// RAWG id of the PS5 platform
        static let rawgPlatform = 187
    }
    /// Apple TVs that can open a trailer in their YouTube app
    private(set) static var appleTVs: [(media: String, name: String)] = []

    // MARK: - what this home has (a screen without settings is not shown, as on the tablet)

    private(set) static var automationsEnabled = true
    /// The phone's four tabs (navigation.phone), the order behind Plus (navigation.more), screens never shown
    /// the quick actions of `home.actions`
    private(set) static var homeActions: [PaddockConfig.Home.Action] = []
    private(set) static var navPhone: [String] = []
    private(set) static var navMore: [String] = []
    private(set) static var navHidden: Set<String> = []
    /// La page Chauffage : pièces, mode de la maison, boutons, relevés
    private(set) static var heating: PaddockConfig.Heating?
    static var hasHeating: Bool { !(heating?.zones.isEmpty ?? true) }
    private(set) static var hasEnergy = false
    static var hasLights: Bool { !lights.isEmpty || !scenes.isEmpty }
    static var hasCovers: Bool { !coverGroups.isEmpty }
    static var hasCleaning: Bool { !vacuumHouse.isEmpty || !vacuum.isEmpty }
    static var hasOutdoor: Bool { !tempPool.isEmpty || poolDevice != nil || !poolDevices.isEmpty || !outdoorDevices.isEmpty }
    static var hasCameras: Bool { !cameras.isEmpty }
    static var hasCinema: Bool { !cinema.isEmpty }
    static var hasGaming: Bool { !PS5.console.isEmpty }
    static var hasMusic: Bool { !speakers.isEmpty }

    // MARK: - filling

    /// Takes the settings of a home. Call on the main thread.
    static func apply(_ c: PaddockConfig) {
        loaded = true
        lights = c.lighting.lights.map { Light(id: $0.id, entity: $0.entity, name: $0.name, room: $0.room, icon: Symbols.sf($0.icon, "lightbulb.fill"),
                                              presence: $0.presence ?? "", dimmable: $0.dimmable != false) }
        listedSensors = (c.automations?.sensors ?? []).map { ($0.entity, $0.name, Symbols.sf($0.icon, "sensor.fill"), $0.on, $0.off) }
        let rowRooms = c.lighting.rows.compactMap { $0.type == "room" ? $0.room : nil }
        lightRooms = unique(rowRooms.isEmpty ? lights.map(\.room) : rowRooms)
        scenes = c.lighting.scenes.map { ($0.entity, $0.name, Symbols.sf($0.icon, "sparkles")) }

        coverGroups = unique(c.covers.map(\.group)).map { group in
            (group, c.covers.filter { $0.group == group }.map { Cover(id: $0.id, entity: $0.entity, name: $0.name, window: $0.window ?? false) })
        }

        func device(_ d: PaddockConfig.Device, _ fallback: String) -> Device {
            Device(entity: d.entity, name: d.name, icon: Symbols.sf(d.icon, fallback), on: d.on ?? "", off: d.off ?? "",
                   mode: d.mode, boost: d.boost, program: d.program, remaining: d.remaining, labels: d.labels ?? [:])
        }
        poolDevice = c.outdoor?.poolDevice.map { device($0, "drop.circle.fill") }
        poolDevices = (c.outdoor?.poolDevices ?? []).map { device($0, "power") }
        outdoorDevices = (c.outdoor?.devices ?? []).map { device($0, "power") }
        poolName = c.outdoor?.poolName ?? "Eau"
        poolProbe = c.outdoor?.poolProbe.map { ($0.entity, $0.name) }

        let cine = c.home.cinema
        amp = cine?.amplifier ?? ""
        projectorOn = cine?.projector?.on ?? ""; projectorOff = cine?.projector?.off ?? ""
        screenDown = cine?.screen?.down ?? ""; screenUp = cine?.screen?.up ?? ""
        cinema = cine?.toggle ?? ""
        media = cine?.player?.media ?? ""; remote = cine?.player?.remote ?? ""
        if let entries = c.home.gates, !entries.isEmpty {
            gates = entries.map { GateSpec(name: $0.name, type: $0.type, command: $0.command, sensor: $0.sensor, openSeconds: $0.openSeconds ?? 60, travelSeconds: $0.travelSeconds, alertAfter: $0.alertAfterMinutes, pedestrian: $0.pedestrian, pedestrianSeconds: $0.pedestrianSeconds, pedestrianSensor: $0.pedestrianSensor, closesByItself: $0.closesByItself ?? false, hold: $0.hold, pedestrianHold: $0.pedestrianHold) }
        } else if let g = c.home.gate {
            gates = [GateSpec(name: g.name, type: "garage", command: g.entity, sensor: nil, openSeconds: 60, travelSeconds: nil, alertAfter: g.alertAfterMinutes ?? 10)]
        } else {
            gates = []
        }
        let cover = gates.first { $0.isCover }
        gate = cover?.command ?? ""; gateName = cover?.name ?? ""
        gateAlertAfter = cover?.alertAfter ?? 10
        climate = c.home.climate?.entity ?? ""; climateName = c.home.climate?.name ?? ""

        indoor = c.sidebar.indoor.map { Indoor(label: $0.label, icon: Symbols.sf($0.icon, "house.fill"), temperature: $0.temperature, humidity: $0.humidity ?? "") }
        tempOut = c.sidebar.outdoorTemperature ?? ""; humOut = c.sidebar.outdoorHumidity ?? ""
        tempPool = c.sidebar.pool ?? c.outdoor?.pool ?? ""
        weather = c.sidebar.weather ?? ""
        vigilance = c.home.alerts?.vigilance ?? ""; nextRain = c.home.alerts?.nextRain ?? ""
        summary = c.home.summary ?? ""
        batteries = c.home.alerts?.batteries ?? []; batteryLow = c.home.alerts?.batteryLow ?? 10
        openings = c.home.openings.map { ($0.entity, $0.name) }

        automationsEnabled = c.automations?.enabled != false
        homeActions = c.home.actions
        navPhone = c.navigation?.phone ?? []
        navMore = c.navigation?.more ?? []
        navHidden = Set(c.navigation?.hidden ?? [])
        heating = c.heating
        hasEnergy = c.energy != nil
        let e = c.energy
        rate = e?.rate
        energyPower = e?.power ?? ""; gas = e?.gas ?? ""
        energyAuto = e?.autonomy ?? ""; energySelf = e?.selfConsumption ?? ""; battery = e?.battery ?? ""
        batteryCapKwh = e?.batteryCapacityKwh
        batteryScaleKwh = e?.batteryScaleKwh
        batteryState = e?.batteryState ?? ""
        solar = e?.solar ?? ""; grid = e?.grid ?? ""; green = e?.green ?? ""
        discharge = e?.discharge ?? ""; charge = e?.charge ?? ""
        consumers = (e?.consumers ?? []).prefix(3).map { ($0.entity, $0.name) }

        let robots = c.cleaning?.robots ?? []
        let house = robots.first { !$0.rooms.isEmpty || $0.modes != nil } ?? robots.first
        let other = robots.first { $0.entity != house?.entity }
        vacuum = other?.entity ?? ""; vacuumBattery = other?.battery ?? ""
        vacuumName = other?.name ?? ""; vacuumHouseName = house?.name ?? ""; vacuumHouseRobot = house
        vacuumHouse = house?.entity ?? ""; vacuumHouseMode = house?.mode ?? ""; vacuumHouseError = house?.error ?? ""
        vacuumRooms = (house?.rooms ?? []).map { ($0.area, $0.name) }
        vacuumKinds = (house?.modes?.kinds ?? []).map { ($0.id, $0.label, Symbols.sf($0.icon, "sparkles")) }
        vacuumLevels = (house?.modes?.levels ?? []).map { ($0.id, $0.label, Symbols.sf($0.icon, "smallcircle.filled.circle")) }
        vacuumOptions = house?.modes?.options ?? [:]
        vacuumDefault = (house?.modes?.default?.kind ?? vacuumKinds.first?.id ?? "", house?.modes?.default?.level ?? vacuumLevels.first?.id ?? "")
        vacuumZones = (house?.zones ?? []).map { ($0.id, $0.name, Symbols.sf($0.icon, "square.split.2x2.fill"), $0.rooms) }
        vacuumModes = house?.modeLabels ?? [:]

        speakers = (c.music?.speakers ?? []).map { s in
            (s.entity, s.name, s.members, Symbols.sf(s.icon, s.members.isEmpty ? "hifispeaker.fill" : "hifispeaker.2.fill"))
        }
        defaultSpeaker = c.music?.player ?? speakers.first?.entity ?? ""
        playlistName = c.music?.playlist ?? ""

        people = c.people.map { ($0.name, $0.entity, $0.avatar == "photo") }
        calendars = c.calendars.map(\.entity)

        let cams = c.cameras
        cameras = (cams?.list ?? []).map { Camera(id: $0.entity, name: $0.name, person: $0.person ?? "", actions: $0.actions, group: $0.group ?? "") }
        defaultCameraGroup = cams?.defaultGroup ?? ""
        doorbellEvent = cams?.doorbell?.event ?? ""; doorbellCamera = cams?.doorbell?.camera ?? ""
        securityAll = cams?.security ?? []; securityMain = securityAll.first ?? ""
        eventsRoot = cams?.eventsRoot ?? ""

        let g = c.gaming, a = g?.account
        PS5.name = g?.name ?? ""; PS5.console = g?.console ?? ""; PS5.power = g?.power ?? ""
        PS5.status = a?.status ?? ""; PS5.lastOnline = a?.lastOnline ?? ""; PS5.nowPlaying = a?.nowPlaying ?? ""
        PS5.trophyLevel = a?.trophyLevel ?? ""; PS5.onlineId = a?.onlineId ?? ""; PS5.avatar = a?.avatar ?? ""
        PS5.plus = a?.plus ?? ""; PS5.nextLevel = a?.nextLevel ?? ""
        PS5.platinum = a?.platinum ?? ""; PS5.gold = a?.gold ?? ""; PS5.silver = a?.silver ?? ""; PS5.bronze = a?.bronze ?? ""

        let tvs = (c.movies?.tvs ?? []).map { (media: $0.media, name: $0.remoteTitle) }
        appleTVs = !tvs.isEmpty ? tvs : (cine?.player).map { [(media: $0.media, name: $0.name)] } ?? []
    }

    private static func unique(_ list: [String]) -> [String] { list.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } } }

    // MARK: - kept on the device

    private static let cacheKey = "paddock.config"
    /// The kept text the settings in use were read from, and whether they were applied without being kept (the demo home).
    private static var applied: String?
    private static var unkept = false

    /// What Home Assistant answered to `paddock/config`: applied when it can be read, and kept for the next start and for the widgets.
    /// False when the settings cannot be read (then nothing changes).
    @discardableResult
    static func receive(json: Data) -> Bool { (try? take(json: json)) != nil }

    /// Same as `receive`, but says why the settings cannot be read. `keep: false` applies them without keeping them
    /// (the demo home: the widgets and the next start never see it).
    static func take(json: Data, keep: Bool = true) throws {
        let config: PaddockConfig
        do { config = try PaddockConfig.decode(json) } catch { throw SettingsError(explaining: error) }
        apply(config)
        unkept = !keep
        if keep {
            applied = String(data: json, encoding: .utf8)
            Keychain.set(cacheKey, applied)
        }
    }

    /// The screens stop showing a home (signed out, or the demo is left); what is kept on the device stays.
    static func unload() { loaded = false }

    /// Signed out: the home is not kept on this device any more.
    static func forget() { loaded = false; Keychain.set(cacheKey, nil) }

    /// Why paddock.yaml cannot be read, in words: where in the file, and what is wrong there.
    struct SettingsError: LocalizedError {
        let errorDescription: String?
        init(explaining error: Error) {
            func path(_ keys: [CodingKey]) -> String {
                let p = keys.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
                return p.hasPrefix(".") ? String(p.dropFirst()) : p
            }
            func at(_ keys: [CodingKey], _ text: String) -> String { keys.isEmpty ? text : "\(path(keys)) : \(text)" }
            switch error as? DecodingError {
            case .keyNotFound(let key, let c)?: errorDescription = at(c.codingPath + [key], "réglage obligatoire absent")
            case .typeMismatch(let type, let c)?: errorDescription = at(c.codingPath, "valeur du mauvais type, il faut \(Self.kind(type))")
            case .valueNotFound(let type, let c)?: errorDescription = at(c.codingPath, "valeur vide, il faut \(Self.kind(type))")
            case .dataCorrupted(let c)?: errorDescription = at(c.codingPath, c.debugDescription)
            default: errorDescription = error.localizedDescription
            }
        }
        private static func kind(_ type: Any.Type) -> String {
            switch type {
            case is String.Type: "un texte"
            case is Int.Type, is Double.Type: "un nombre"
            case is Bool.Type: "true ou false"
            default: String(describing: type).hasPrefix("Array") ? "une liste" : "un bloc"
            }
        }
    }

    /// The settings last seen on this device. Call at the start of the app, and of every run of a widget or an intent:
    /// they run in a process of their own, which iOS may keep for days while the app keeps newer settings.
    static func restore() {
        guard let text = Keychain.get(cacheKey), isStale(loaded: loaded, unkept: unkept, applied: applied, kept: text),
              let config = try? PaddockConfig.decode(Data(text.utf8)) else { return }
        apply(config)
        applied = text
        unkept = false
    }

    /// Nothing loaded, or the app has kept something else since. The demo home, never kept, stays until it is left.
    static func isStale(loaded: Bool, unkept: Bool, applied: String?, kept: String) -> Bool {
        !loaded || (!unkept && applied != kept)
    }
}

/// Groups of cameras, same rules as the tablet (`cameraGroups`, `shownGroup`).
enum CameraGroups {
    /// Each group once, in the order it first appears.
    static func names(_ groups: [String]) -> [String] {
        groups.reduce(into: [String]()) { if !$1.isEmpty && !$0.contains($1) { $0.append($1) } }
    }

    /// The group on screen ("" = every camera): what was touched, else the default when a camera carries it.
    static func shown(_ names: [String], picked: String?, fallback: String) -> String {
        let wanted = picked ?? fallback
        return names.contains(wanted) ? wanted : ""
    }
}
