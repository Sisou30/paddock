import Foundation
import Observation
import SwiftUI
import WidgetKit

@MainActor
@Observable
final class HomeStore {
    // connexion
    var conn: ConnState = .idle
    var entities: [String: HAEntity] = [:]
    var localURL: String { didSet { UserDefaults.standard.set(localURL, forKey: "ha.local") } }
    var externalURL: String { didSet { UserDefaults.standard.set(externalURL, forKey: "ha.external") } }
    var hasToken: Bool
    var lastError: String?
    /// Grows each time the settings of the home (paddock.yaml) change: the screens are drawn again.
    var configVersion = 0
    /// Signed in, but Home Assistant has no settings for Paddock that the app can read.
    var configProblem: ConfigProblem?
    enum ConfigProblem: Equatable {
        case noIntegration          // the integration is not installed, or not added in Home Assistant
        case noFile                 // no paddock.yaml next to configuration.yaml
        case invalid(String)        // paddock.yaml cannot be read: what is wrong, in words
    }
    /// The example home, without a server (DemoHome). Kept from one start to the next.
    private(set) var demo = UserDefaults.standard.bool(forKey: "demo") { didSet { UserDefaults.standard.set(demo, forKey: "demo") } }
    /// The settings of the demo as last applied (never kept on the device).
    @ObservationIgnored var demoApplied: String?

    /// Home Assistant failed to answer since the last good connection (reconnection attempts included).
    var offline = false

    /// A home is shown, but it is the last one seen: Home Assistant is out of reach or refuses the app,
    /// or paddock.yaml can no longer be read. Said in a banner above the screens until it is over.
    enum Warning: Equatable { case unreachable, refused, settings(ConfigProblem), outdated }
    var warning: Warning? {
        _ = configVersion
        guard !demo, isConfigured, HomeConfig.loaded else { return nil }
        if conn == .authFailed { return .refused }
        if offline && conn != .connected { return .unreachable }
        if let configProblem { return .settings(configProblem) }
        if integrationOutdated { return .outdated }
        return nil
    }
    /// L'intégration Paddock est plus ancienne que celle que l'app attend (ou trop ancienne pour le dire)
    var integrationOutdated = false
    /// Why the last attempt failed, address by address (kept while it tries again)
    var lastFailure: String?
    var integrationVersion: String?

    /// What stands between the app and a home to show, until there is one. Nil: the screens.
    enum Blocker: Equatable { case welcome, connecting, unreachable(String), refused, settings(ConfigProblem) }
    var blocker: Blocker? {
        _ = configVersion   // the home applied: read again
        if demo { return nil }
        if !isConfigured { return .welcome }
        if HomeConfig.loaded { return nil }   // the home last seen on this device, even offline
        if let configProblem { return .settings(configProblem) }
        switch conn {
        case .authFailed: return .refused
        case .failed(let m): return .unreachable(m)
        default: return .connecting
        }
    }

    // données chargées
    var forecast: [DailyForecast] = []
    var events: [CalEvent] = []
    var energy: EnergyDay?
    var playlist: Playlist?
    var playlists: [PlaylistRef] = []
    var playlistChoice: String = ""
    var pendingTrack: PendingTrack?
    var speaker: String = ""
    var climSeries: [String: [SeriesPoint]] = [:]

    // états locaux (commandes dont HA ne renvoie pas l'état)
    var projectorOn = false
    var screenDown = false

    // caméras
    var camEvents: [CamEvent] = []
    var camEventsLoading = false
    var camEventsLoadedAt: Date?
    var liveCamera: String? {        // caméra ouverte en plein écran
        didSet { if oldValue != nil && liveCamera == nil { camRefresh += 1 } }   // retour à la grille : nouvelles images
    }
    var camRefresh = 0
    /// a detection a notification asked to see
    var eventRequest: EventRequest?
    var ringAt: Date?                // dernière sonnerie reçue pendant que l'app est ouverte
    var securityHeld: (mode: String, until: Date)?
    @ObservationIgnored var mediaURLs: [String: (url: URL, exp: Date)] = [:]
    @ObservationIgnored var lastRing: String?

    // films (Plex, via le serveur de la maison ; réglages dans paddock.yaml)
    var moviesCfg: MoviesCfg?
    var movieSections: [String] = ["Films", "Animation", "Séries TV"]
    var movieSection = "Films"
    var movieView: MoviesView = .recent
    var movies: [Movie] = []
    var moviesLoading = false
    var moviesError = false
    @ObservationIgnored var moviesLoadedAt: Date?

    // jeux (PS5, fiches RAWG / Wikipédia, listes)
    var gameHistory: [(Date, String)] = []
    var gameInfos: [String: GameInfo] = [:]
    var gamePages: [Int: GamePage] = [:]
    var gamePageFailed: Set<Int> = []
    var shelves: GameShelves?
    var shelvesError = false
    var gameCovers: [String: URL] = [:]
    var hasRawgKey = Keychain.get("rawg.key") != nil
    var ps5Held: (power: ConsolePower, until: Date)?
    @ObservationIgnored var gameLoading: Set<String> = []
    @ObservationIgnored var gameMissed: [String: Date] = [:]
    @ObservationIgnored var lastNowPlaying: String?

    // automatisations : modes et horaires, tenus par l'intégration Paddock
    var automations: [Automation] = []
    var autoStatus: AutoStatus = .loading
    var autoEditing: Automation?     // ouverte dans l'éditeur
    var autoFilter: AutoDevice?      // Maison › Auto ne montre que celles de cet appareil

    /// Le dernier jour de gaz consommé : kWh et date
    var gasDay: (Double, Date)?

    // l'alarme de la maison, tenue par l'intégration Paddock
    var alarm: PaddockAlarm?
    var alarmStatus: AutoStatus = .loading
    var plusOpen = false             // Plus : les autres écrans, et le choix des onglets
    /// the phone's tabs chosen on a phone of the home (nil: paddock.yaml); `navEditable`: the integration keeps them (0.14.0)
    var navPhone: [String]?
    var navEditable = false
    var noticesOpen = false          // les autres notifications de la maison (sonnette, portail…)
    var alarmSettingsOpen = false    // ses réglages, par-dessus l'app
    var alarmDisarming = false       // le clavier pour désarmer, ouvert depuis sa carte
    var alarmDismissed: String?      // `since` de l'alerte fermée : elle reste fermée jusqu'au prochain état

    @ObservationIgnored let client = HAClient()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    init() {
        #if DEBUG
        // screenshots of another home: `-forgetHome YES` starts without the settings kept on the device
        if UserDefaults.standard.bool(forKey: "forgetHome") { Keychain.set("paddock.config", nil) }
        #endif
        // the settings last seen on this device, until Home Assistant answers
        HomeConfig.restore()
        playlistChoice = HomeConfig.playlistName
        speaker = HomeConfig.defaultSpeaker
        #if DEBUG
        // tests simulateur : `-debugToken T -ha.local http://127.0.0.1:8765` (jamais compilé en Release)
        if let t = UserDefaults.standard.string(forKey: "debugToken") { Keychain.set("ha.token", t) }
        if let k = UserDefaults.standard.string(forKey: "debugRawgKey"), !k.isEmpty { Keychain.set("rawg.key", k) }
        #endif
        localURL = UserDefaults.standard.string(forKey: "ha.local") ?? HomeConfig.defaultURL
        externalURL = UserDefaults.standard.string(forKey: "ha.external") ?? ""
        hasToken = Keychain.get("ha.token") != nil
        projectorOn = UserDefaults.standard.bool(forKey: "cine.projector")
        screenDown = UserDefaults.standard.bool(forKey: "cine.screen")
        client.onConnState = { [weak self] s in
            guard let self else { return }
            self.conn = s
            if s == .connected { self.offline = false; self.lastFailure = nil } else if case .failed = s { self.offline = true; self.lastFailure = s.detail ?? self.lastFailure }
        }
        client.onReady = { [weak self] list in
            guard let self else { return }
            var d: [String: HAEntity] = [:]
            for e in list { d[e.id] = e }
            self.entities = d
            self.lastRing = d[HomeConfig.doorbellEvent]?.state
            self.reloadAll()
            Task { await self.subscribeAutomations() }
            Task { await self.subscribeAlarm() }
            Task { await self.registerPhone() }
            Task { await self.subscribeNavigation() }
        }
        // the relay answered after the connection: Home Assistant learns about this phone now
        NotificationCenter.default.addObserver(forName: PushPhone.ready, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.registerPhone() }
        }
        client.onStateChanged = { [weak self] id, e in
            guard let self else { return }
            self.entities[id] = e
            if id == HomeConfig.doorbellEvent { self.doorbellChanged(e) }
            if id == HomeConfig.PS5.nowPlaying || id == HomeConfig.PS5.console { self.gameEntityChanged(id) }
        }
        hasRawgKey = Keychain.get("rawg.key") != nil
        loadGameCaches()
    }

    var isConfigured: Bool { hasToken && !localURL.isEmpty }

    /// At the start of the app: the demo if it was on, else Home Assistant if the app is set up.
    func launch() {
        guard conn == .idle else { return }   // once
        if demo { startDemo() } else if isConfigured { start() }
    }

    /// The example home, without a server. Nothing of it is kept for the widgets or the next start.
    func startDemo() {
        guard let home = DemoHome.load() else { lastError = "La maison d'exemple est introuvable"; return }
        demo = true; configProblem = nil
        refreshTask?.cancel()
        client.startDemo(home)
    }

    /// Back to no home, or to the one of this device's Home Assistant.
    func leaveDemo() {
        guard demo else { return }
        demo = false
        client.stop(); conn = .idle; entities = [:]; automations = []; alarm = nil
        HomeConfig.unload(); HomeConfig.restore()
        configVersion += 1
        if isConfigured { start() }
    }

    func start() {
        let urls = [localURL, externalURL].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.compactMap(URL.init(string:))
        // partage avec les widgets (trousseau commun)
        Keychain.migrateToShared("ha.token")
        if Keychain.haURLs != urls { Keychain.haURLs = urls; WidgetCenter.shared.reloadAllTimelines() }
        client.configure(urls: urls, token: Keychain.get("ha.token") ?? "")
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard let self, self.conn == .connected else { continue }
                await self.loadEnergy(); await self.loadEvents()
            }
        }
    }

    func saveSettings(local: String, external: String, token: String?) {
        // only scheme, host and port: an address pasted from a browser keeps its page otherwise
        localURL = HALogin.clean(local) ?? local; externalURL = HALogin.clean(external) ?? ""

        if let token, !token.isEmpty { Keychain.set("ha.token", token); hasToken = true }
        if demo { demo = false; automations = []; HomeConfig.unload(); HomeConfig.restore(); configVersion += 1 }
        configProblem = nil
        start()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Signed out: the token and the home kept on this device go (another account may be next).
    func signOut() {
        Keychain.set("ha.token", nil); hasToken = false; client.stop(); conn = .idle; entities = [:]; automations = []; alarm = nil
        HomeConfig.forget(); configProblem = nil; configVersion += 1
        WidgetCenter.shared.reloadAllTimelines()
    }

    func resume() {
        camRefresh += 1
        if demo { if conn == .connected { reloadAll() }; return }
        if conn != .connected && conn != .connecting && isConfigured { client.restart() } else if conn == .connected { reloadAll() }
    }

    private func reloadAll() {
        Task { await loadForecast() }
        Task { await loadEvents() }
        Task { await loadEnergy() }
        Task { await loadPlaylist() }
        Task { await loadGameHistory() }
        Task { await loadPaddockConfig() }
    }

    // MARK: - lecture

    func e(_ id: String) -> HAEntity? { entities[id] }
    /// When each gate was last pressed, for a gate with neither a cover nor a sensor.
    private(set) var gatePressed: [String: Date] = [:]
    private(set) var gateWalked: [String: Date] = [:]
    func isOn(_ id: String) -> Bool { entities[id]?.isOn ?? false }
    func num(_ id: String) -> Double? { entities[id]?.number }
    func avail(_ id: String) -> Bool { entities[id]?.available ?? false }
    func imageURL(_ path: String?) -> URL? { client.absolute(path) }

    // MARK: - actions

    func call(_ domain: String, _ service: String, _ data: [String: Any] = [:]) {
        Task {
            do { _ = try await client.callService(domain, service, data); scheduleWidgetReload() }
            catch { lastError = error.localizedDescription }
        }
    }

    @ObservationIgnored private var widgetReload: Task<Void, Never>?
    /// les widgets suivent les changements faits dans l'app (regroupés sur 3 s)
    private func scheduleWidgetReload() {
        widgetReload?.cancel()
        widgetReload = Task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { WidgetCenter.shared.reloadAllTimelines() } }
    }

    /// couleur / température / intensité d'une lampe (Hue…)
    func setLight(_ id: String, rgb: [Int]? = nil, kelvin: Int? = nil, pct: Double? = nil) {
        var d: [String: Any] = ["entity_id": id]
        var attrs: [String: Any] = [:]
        if let rgb { d["rgb_color"] = rgb; attrs["rgb_color"] = rgb; attrs["color_mode"] = "rgb" }
        if let kelvin { d["color_temp_kelvin"] = kelvin; attrs["color_temp_kelvin"] = kelvin; attrs["color_mode"] = "color_temp" }
        if let pct { let p = Int(max(1, min(100, pct)).rounded()); d["brightness_pct"] = p; attrs["brightness"] = Double(p) * 2.55 }
        optimistic(id, state: "on", attrs: attrs)
        call("light", "turn_on", d)
    }

    /// change l'état affiché tout de suite, HA confirmera
    func optimistic(_ id: String, state: String, attrs: [String: Any] = [:]) {
        guard var x = entities[id] else { return }
        x.state = state
        for (k, v) in attrs { x.attributes[k] = v }
        entities[id] = x
    }

    func toggleLight(_ id: String) {
        let on = isOn(id)
        optimistic(id, state: on ? "off" : "on")
        // "homeassistant": a lamp on a plain relay is a switch or an input_boolean
        call("homeassistant", on ? "turn_off" : "turn_on", ["entity_id": id])
    }

    func setBrightness(_ id: String, pct: Double) {
        let p = Int(max(1, min(100, pct)).rounded())
        optimistic(id, state: "on", attrs: ["brightness": Double(p) * 2.55])
        call("light", "turn_on", ["entity_id": id, "brightness_pct": p])
    }

    func toggleSwitch(_ id: String) {
        let on = isOn(id)
        optimistic(id, state: on ? "off" : "on")
        call("homeassistant", on ? "turn_off" : "turn_on", ["entity_id": id])
    }

    func allLightsOff() { lightsOff(HomeConfig.lights.map(\.entity)) }

    /// Turns off those of these lamps that are on.
    func lightsOff(_ entities: [String]) {
        let ids = entities.filter { isOn($0) }
        ids.forEach { optimistic($0, state: "off") }
        if !ids.isEmpty { call("homeassistant", "turn_off", ["entity_id": ids]) }
    }

    func cover(_ ids: [String], _ cmd: String) {
        let svc = ["up": "open_cover", "down": "close_cover", "stop": "stop_cover"][cmd] ?? "stop_cover"
        call("cover", svc, ["entity_id": ids])
    }
    func coverPosition(_ id: String, _ pos: Int) {
        optimistic(id, state: pos > 0 ? "open" : "closed", attrs: ["current_position": pos])
        call("cover", "set_cover_position", ["entity_id": id, "position": pos])
    }

    func setProjector(_ on: Bool) {
        projectorOn = on; UserDefaults.standard.set(on, forKey: "cine.projector")
        call("script", "turn_on", ["entity_id": on ? HomeConfig.projectorOn : HomeConfig.projectorOff])
    }
    func screen(_ cmd: String) {
        switch cmd {
        case "down": screenDown = true; call("script", "turn_on", ["entity_id": HomeConfig.screenDown])
        case "up": screenDown = false; call("script", "turn_on", ["entity_id": HomeConfig.screenUp])
        default: call("script", "turn_off", ["entity_id": [HomeConfig.screenDown, HomeConfig.screenUp]])
        }
        UserDefaults.standard.set(screenDown, forKey: "cine.screen")
    }
    func toggleCinema() {
        let on = isOn(HomeConfig.cinema)
        optimistic(HomeConfig.cinema, state: on ? "off" : "on")
        call("input_boolean", "toggle", ["entity_id": HomeConfig.cinema])
        if !on { projectorOn = true; screenDown = true } else { projectorOn = false; screenDown = false }
    }

    func everythingOff() {
        allLightsOff()
        if isOn(HomeConfig.cinema) { toggleCinema() }
        else {
            if isOn(HomeConfig.amp) { toggleSwitch(HomeConfig.amp) }
            if projectorOn { setProjector(false) }
        }
        if e(HomeConfig.media)?.state == "playing" { call("media_player", "media_pause", ["entity_id": HomeConfig.media]) }
        if e(speaker)?.state == "playing" { call("media_player", "media_pause", ["entity_id": speaker]) }
    }

    func climate(hvac mode: String) { optimistic(HomeConfig.climate, state: mode); call("climate", "set_hvac_mode", ["entity_id": HomeConfig.climate, "hvac_mode": mode]) }
    func climate(target t: Double) {
        optimistic(HomeConfig.climate, state: e(HomeConfig.climate)?.state ?? "heat", attrs: ["temperature": t])
        call("climate", "set_temperature", ["entity_id": HomeConfig.climate, "temperature": t])
    }
    func climate(preset p: String) {
        optimistic(HomeConfig.climate, state: e(HomeConfig.climate)?.state ?? "heat", attrs: ["preset_mode": p])
        call("climate", "set_preset_mode", ["entity_id": HomeConfig.climate, "preset_mode": p])
    }

    /// What a gate shows, from what it has: its cover's state, else its open/closed sensor, else the time since a press.
    struct GateState { let state: String; let since: Date?; let available: Bool; var stoppable = false; var held: String? = nil }
    func gateState(_ g: HomeConfig.GateSpec, now: Date = .now) -> GateState {
        // a switch that holds it open says more than anything else
        for id in [g.hold, g.pedestrianHold].compactMap({ $0 }) {
            // a press pulses the same relay: on for two seconds, it is a hold
            if let s = e(id), s.state == "on", let since = s.lastChanged, now.timeIntervalSince(since) >= 2 { return GateState(state: "open", since: s.lastChanged, available: true, held: id) }
        }
        if g.isCover {
            let c = e(g.command)
            let s = c?.state ?? "unavailable"
            let known = ["open", "closed", "opening", "closing"].contains(s)
            return GateState(state: known ? s : "closed", since: s == "open" ? c?.lastChanged : nil, available: known)
        }
        if let sensor = g.sensor {
            let s = e(sensor)
            let open = s?.state == "on"
            // one button and a travel time: for that long after a press the door moves, and a press stops it
            if let travel = g.travelSeconds, let pressed = gatePressed[g.id], now.timeIntervalSince(pressed) < travel {
                return GateState(state: open ? "closing" : "opening", since: nil, available: s != nil && s?.state != "unavailable", stoppable: true)
            }
            return GateState(state: open ? "open" : "closed", since: open ? s?.lastChanged : nil, available: s != nil && s?.state != "unavailable")
        }
        let pressed = gatePressed[g.id]
        let open = pressed.map { now.timeIntervalSince($0) < g.openSeconds } ?? false
        return GateState(state: open ? "open" : "closed", since: open ? pressed : nil, available: e(g.command) != nil)
    }
    /// Sends the press that opens or closes a gate, by the kind of entity it is. A monostable switch sends one pulse.
    func gatePress(_ g: HomeConfig.GateSpec) {
        let st = gateState(g)
        // a press on a held gate would lift the hold without saying so
        if st.held != nil || gateResting(g) { return }
        // moving: a press stops it (a one-button door), otherwise nothing to do
        if st.state == "opening" || st.state == "closing" {
            guard st.stoppable else { return }
            gatePressed[g.id] = nil
            call("switch", "turn_on", ["entity_id": g.command])
            return
        }
        if !g.isCover && g.sensor == nil && st.state == "open" { return }
        gatePressed[g.id] = .now
        switch g.command.split(separator: ".").first.map(String.init) ?? "switch" {
        case "cover": call("cover", st.state == "closed" || st.state == "closing" ? "open_cover" : "close_cover", ["entity_id": g.command])
        case "script": call("script", "turn_on", ["entity_id": g.command])
        case "button": call("button", "press", ["entity_id": g.command])
        default: call("switch", "turn_on", ["entity_id": g.command])
        }
    }

    /// The pedestrian sensor when it answers; else open for a while after the last time Home Assistant saw the
    /// command used (from any device). Same rules as `gate.ts`.
    func pedestrianOpen(_ g: HomeConfig.GateSpec, now: Date = .now) -> Bool {
        guard let id = g.pedestrian else { return false }
        if let sensor = g.pedestrianSensor.flatMap({ e($0) }), sensor.available { return sensor.state == "on" }
        var seen: Date?
        if let c = e(id), c.available {
            if id.hasPrefix("script.") { seen = HADate.parse(c.string("last_triggered")) }
            else if id.hasPrefix("button.") { seen = HADate.parse(c.state) }
            else { seen = c.lastChanged }
        }
        guard let last = [gateWalked[g.id], seen].compactMap({ $0 }).max() else { return false }
        return now.timeIntervalSince(last) < (g.pedestrianSeconds ?? g.openSeconds)
    }

    /// Nothing to do with the gate now: open on foot, or open and closing by itself. Same rule as `gate.ts`.
    func gateResting(_ g: HomeConfig.GateSpec, now: Date = .now) -> Bool {
        pedestrianOpen(g, now: now) || (g.closesByItself && gateState(g, now: now).state != "closed")
    }

    /// Switches a hold on or off (`switch` or `input_boolean`).
    func gateHold(_ id: String, on: Bool) {
        call(id.hasPrefix("input_boolean.") ? "input_boolean" : "switch", on ? "turn_on" : "turn_off", ["entity_id": id])
    }

    /// The opening for someone on foot: one press of its own command.
    func gatePedestrian(_ g: HomeConfig.GateSpec) {
        guard let id = g.pedestrian, gateState(g).held == nil, gateState(g).state == "closed" else { return }
        guard !pedestrianOpen(g) else { return }
        gateWalked[g.id] = .now
        switch id.split(separator: ".").first.map(String.init) ?? "switch" {
        case "script": call("script", "turn_on", ["entity_id": id])
        case "button": call("button", "press", ["entity_id": id])
        default: call("switch", "turn_on", ["entity_id": id])
        }
    }

    func vacuum(_ cmd: String, _ id: String = HomeConfig.vacuum) { call("vacuum", cmd, ["entity_id": id]) }
    /// ROMO S : règle d'abord le mode s'il change, puis lance (toute la maison ou les pièces)
    func startHouseVacuum(mode option: String?, rooms: [String]) {
        Task {
            if let option, option != e(HomeConfig.vacuumHouseMode)?.state {
                optimistic(HomeConfig.vacuumHouseMode, state: option)
                do { _ = try await client.callService("select", "select_option", ["entity_id": HomeConfig.vacuumHouseMode, "option": option]) }
                catch { lastError = error.localizedDescription; return }
            }
            if rooms.isEmpty { vacuum("start", HomeConfig.vacuumHouse) } else { cleanRooms(rooms) }
        }
    }
    /// A robot without a grid: the prepared kind and fan speed first, when they differ, then the start.
    func startGenericVacuum(kind: String?, level: String?, rooms: [String]) {
        let id = HomeConfig.vacuumHouse, kinds = HomeConfig.vacuumHouseRobot?.kinds
        Task {
            do {
                if let kinds, let kind, kind != e(kinds)?.state {
                    _ = try await client.callService("select", "select_option", ["entity_id": kinds, "option": kind])
                }
                if let level, level != e(id)?.string("fan_speed") {
                    _ = try await client.callService("vacuum", "set_fan_speed", ["entity_id": id, "fan_speed": level])
                }
            } catch { lastError = error.localizedDescription; return }
            if rooms.isEmpty { vacuum("start", id) } else { cleanRooms(rooms) }
        }
    }
    /// nettoyage pièce par pièce (zones HA reliées aux pièces du robot)
    func cleanRooms(_ areas: [String], _ id: String = HomeConfig.vacuumHouse) {
        guard !areas.isEmpty else { return }
        call("vacuum", "clean_area", ["entity_id": id, "cleaning_area_id": areas])
    }

    func remote(_ key: String) {
        switch key {
        case "power": call("remote", "toggle", ["entity_id": HomeConfig.remote])
        case "mute": call("media_player", "volume_mute", ["entity_id": HomeConfig.media, "is_volume_muted": !(e(HomeConfig.media)?.bool("is_volume_muted") ?? false)])
        default:
            let k = ["ok": "select", "back": "menu", "vdown": "volume_down", "vup": "volume_up"][key] ?? key
            call("remote", "send_command", ["entity_id": HomeConfig.remote, "command": k])
        }
    }

    func media(_ id: String, _ svc: String, _ extra: [String: Any] = [:]) {
        var d = extra; d["entity_id"] = id
        call("media_player", svc, d)
    }
    func volume(_ id: String, _ v: Double) {
        let x = max(0, min(1, v))
        optimistic(id, state: e(id)?.state ?? "on", attrs: ["volume_level": x])
        call("media_player", "volume_set", ["entity_id": id, "volume_level": x])
    }

    // MARK: - musique (Music Assistant)

    func ensureGroup(_ id: String) async {
        guard let sp = HomeConfig.speakers.first(where: { $0.entity == id }), !sp.members.isEmpty else { return }
        let grp = e(id)?.strings("group_members") ?? []
        if sp.members.allSatisfy(grp.contains) { return }
        _ = try? await client.callService("media_player", "join", ["entity_id": id, "group_members": sp.members])
    }

    func play(from item: PlaylistItem) {
        let items = playlist?.items ?? [item]
        let i = items.firstIndex(of: item) ?? 0
        let target = speaker
        let p = PendingTrack(id: item.id, title: item.title, at: .now)
        pendingTrack = p
        Task { [weak self] in   // le retour « Lancement… » s'efface au plus tard après 25 s
            try? await Task.sleep(for: .seconds(25))
            if self?.pendingTrack == p { self?.pendingTrack = nil }
        }
        Task {
            await ensureGroup(target)
            do { _ = try await client.callService("music_assistant", "play_media", ["entity_id": target, "media_id": items[i...].map(\.id), "enqueue": "replace"]) }
            catch { call("media_player", "play_media", ["entity_id": target, "media_content_id": item.id, "media_content_type": item.type]) }
        }
    }

    func musicPlayPause() {
        let s = e(speaker)?.state ?? "off"
        // rien en cours : ▶ lance le 1er titre de la playlist affichée (même enceinte éteinte)
        let off = ["off", "unavailable", "unknown", "standby"].contains(s)
        if off || e(speaker)?.mediaTitle == nil, let first = playlist?.items.first { play(from: first); return }
        if off { call("media_player", "turn_on", ["entity_id": speaker]); return }
        if !["playing", "paused"].contains(s), let first = playlist?.items.first { play(from: first); return }
        media(speaker, "media_play_pause")
    }

    func pickSpeaker(_ id: String) {
        guard id != speaker else { return }
        let from = speaker, wasPlaying = e(from)?.state == "playing"
        speaker = id
        Task {
            await ensureGroup(id)
            if wasPlaying { _ = try? await client.callService("music_assistant", "transfer_queue", ["entity_id": id, "source_player": from, "auto_play": true]) }
        }
    }

    // MARK: - chargements

    func loadForecast() async {
        do {
            let r = try await client.send(["type": "call_service", "domain": "weather", "service": "get_forecasts",
                                           "target": ["entity_id": HomeConfig.weather], "service_data": ["type": "daily"], "return_response": true]) as? [String: Any]
            let resp = (r?["response"] as? [String: Any])?[HomeConfig.weather] as? [String: Any]
            let list = resp?["forecast"] as? [[String: Any]] ?? []
            forecast = list.compactMap { f in
                guard let d = HADate.parse(f["datetime"] as? String) else { return nil }
                return DailyForecast(id: d, condition: f["condition"] as? String ?? "", high: (f["temperature"] as? NSNumber)?.doubleValue,
                                     low: (f["templow"] as? NSNumber)?.doubleValue, precip: (f["precipitation"] as? NSNumber)?.doubleValue,
                                     precipProb: (f["precipitation_probability"] as? NSNumber)?.doubleValue)
            }
        } catch { }
    }

    func loadEvents() async {
        let d0 = Calendar.current.startOfDay(for: .now), d1 = d0.addingTimeInterval(15 * 86400)
        var out: [CalEvent] = []
        for cal in HomeConfig.calendars {
            guard let r = try? await client.send(["type": "call_service", "domain": "calendar", "service": "get_events", "target": ["entity_id": cal],
                                                  "service_data": ["start_date_time": HADate.iso(d0), "end_date_time": HADate.iso(d1)], "return_response": true]) as? [String: Any]
            else { continue }
            let list = (((r["response"] as? [String: Any])?[cal] as? [String: Any])?["events"] as? [[String: Any]]) ?? []
            for x in list {
                let s = x["start"] as? String ?? "", en = x["end"] as? String ?? ""
                guard let ds = HADate.parse(s), let de = HADate.parse(en) else { continue }
                out.append(CalEvent(summary: x["summary"] as? String ?? "", start: ds, end: de, allDay: s.count <= 10,
                                    location: x["location"] as? String, description: x["description"] as? String))
            }
        }
        events = out.sorted { $0.start < $1.start }
    }

    func loadEnergy() async {
        if !HomeConfig.gas.isEmpty { await loadGas() }
        let consumerIds = HomeConfig.consumers.map(\.entity)
        guard !(HomeConfig.solar + HomeConfig.grid + HomeConfig.green + HomeConfig.discharge + HomeConfig.charge).isEmpty || !consumerIds.isEmpty else { return }
        let d0 = Calendar.current.startOfDay(for: .now)
        let ids = [HomeConfig.solar, HomeConfig.grid, HomeConfig.green, HomeConfig.discharge, HomeConfig.charge] + consumerIds
        guard let r = try? await client.send(["type": "recorder/statistics_during_period", "start_time": HADate.iso(d0), "statistic_ids": ids,
                                              "period": "5minute", "types": ["change"], "units": ["energy": "kWh"]]) as? [String: Any] else { return }
        var upTo = 0.0
        func bins(_ id: String) -> [Double] {
            var a = Array(repeating: 0.0, count: 48)
            for p in (r[id] as? [[String: Any]]) ?? [] {
                let t: Double
                if let n = p["start"] as? NSNumber { t = n.doubleValue / 1000 } else if let d = HADate.parse(p["start"] as? String) { t = d.timeIntervalSince1970 } else { continue }
                let i = Int((t - d0.timeIntervalSince1970) / 1800)
                if (0..<48).contains(i), let c = (p["change"] as? NSNumber)?.doubleValue {
                    a[i] += max(0, c)
                    upTo = max(upTo, t + 300 - d0.timeIntervalSince1970)
                }
            }
            return a
        }
        let sol = bins(HomeConfig.solar), grid = bins(HomeConfig.grid), green = bins(HomeConfig.green), dis = bins(HomeConfig.discharge), chg = bins(HomeConfig.charge)
        let S: ([Double]) -> Double = { $0.reduce(0, +) }
        let used = S(green) + S(dis) + S(grid)
        // the curves stop at the last measure of the house: a consumer reporting later must not stretch them
        let houseUpTo = upTo
        let consumed = Dictionary(consumerIds.map { ($0, bins($0)) }, uniquingKeysWith: { first, _ in first })
        energy = EnergyDay(solar: sol, cons: (0..<48).map { grid[$0] + green[$0] + dis[$0] }, gridTotal: S(grid),
                           autonomy: used > 0.05 ? (S(green) + S(dis)) / used * 100 : nil,
                           selfUse: S(sol) > 0.05 ? min(100, (S(green) + S(chg)) / S(sol) * 100) : nil,
                           upTo: houseUpTo > 0 ? houseUpTo : upTo,
                           consumers: consumed,
                           sources: EnergySources.bands(green: HomeConfig.green.isEmpty ? nil : green, discharge: HomeConfig.discharge.isEmpty ? nil : dis,
                                                        charge: HomeConfig.charge.isEmpty ? nil : chg, grid: grid))
    }

    /// Gaz : statistiques journalières de la semaine ; le dernier jour consommé (un compteur de gaz remonte souvent en retard).
    func loadGas() async {
        let since = Calendar.current.date(byAdding: .day, value: -7, to: Calendar.current.startOfDay(for: .now)) ?? .now
        guard let r = try? await client.send(["type": "recorder/statistics_during_period", "start_time": HADate.iso(since), "statistic_ids": [HomeConfig.gas],
                                              "period": "day", "types": ["change"], "units": ["energy": "kWh"]]) as? [String: Any] else { return }
        let days = ((r[HomeConfig.gas] as? [[String: Any]]) ?? []).compactMap { p -> (Double, Date)? in
            guard let c = (p["change"] as? NSNumber)?.doubleValue, c > 0 else { return nil }
            let d = (p["start"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) } ?? HADate.parse(p["start"] as? String)
            return d.map { (c, $0) }
        }
        gasDay = days.max { $0.1 < $1.1 }
    }

    /// playlists automatiques de Music Assistant, masquées dans le sélecteur
    static let autoPlaylists = ["500 random tracks", "all favorited tracks", "infinite mix", "random album", "random artist", "recently added tracks", "recently played tracks"]

    func selectPlaylist(_ title: String) {
        playlistChoice = title
        Task { await loadPlaylist() }
    }

    func loadPlaylist() async {
        let name = playlistChoice.lowercased()
        do {
            let all = try await client.send(["type": "media_player/browse_media", "entity_id": HomeConfig.defaultSpeaker,
                                             "media_content_id": "playlists", "media_content_type": "playlists"]) as? [String: Any]
            let kids = (all?["children"] as? [[String: Any]]) ?? []
            playlists = kids.compactMap { c in
                guard let t = c["title"] as? String, let id = c["media_content_id"] as? String,
                      !Self.autoPlaylists.contains(where: { t.lowercased().hasPrefix($0) }) else { return nil }
                return PlaylistRef(id: id, title: t, type: c["media_content_type"] as? String ?? "playlist")
            }
            guard let pl = kids.first(where: { ($0["title"] as? String ?? "").trimmingCharacters(in: .whitespaces).lowercased() == name }),
                  let uri = pl["media_content_id"] as? String else { playlist = nil; return }
            let r = try await client.send(["type": "media_player/browse_media", "entity_id": HomeConfig.defaultSpeaker,
                                           "media_content_id": uri, "media_content_type": pl["media_content_type"] as? String ?? "playlist"]) as? [String: Any]
            let items = ((r?["children"] as? [[String: Any]]) ?? []).filter { $0["can_play"] as? Bool != false }.prefix(80).compactMap { c -> PlaylistItem? in
                guard let id = c["media_content_id"] as? String else { return nil }
                return PlaylistItem(id: id, title: c["title"] as? String ?? "", type: c["media_content_type"] as? String ?? "music", thumb: c["thumbnail"] as? String)
            }
            playlist = Playlist(title: r?["title"] as? String ?? "Playlist", uri: uri, items: Array(items))
        } catch { }
    }

    /// False when Home Assistant did not answer: the caller asks again.
    func loadClimate(_ ids: [String], range: ClimRange) async -> Bool {
        let start = Date().addingTimeInterval(-range.hours * 3600)
        if range == .day {
            guard let r = try? await client.send(["type": "history/history_during_period", "start_time": HADate.iso(start), "entity_ids": ids,
                                                  "minimal_response": true, "no_attributes": true, "significant_changes_only": false]) as? [String: Any] else { return false }
            for id in ids {
                climSeries[id + range.rawValue] = ((r[id] as? [[String: Any]]) ?? []).compactMap { p in
                    let t = (p["lu"] as? NSNumber)?.doubleValue ?? (p["lc"] as? NSNumber)?.doubleValue ?? 0
                    guard let v = Double(p["s"] as? String ?? ""), t > 0 else { return nil }
                    return SeriesPoint(date: Date(timeIntervalSince1970: t), value: v)
                }
            }
        } else {
            guard let r = try? await client.send(["type": "recorder/statistics_during_period", "start_time": HADate.iso(start), "statistic_ids": ids,
                                                  "period": range == .week ? "hour" : "day", "types": ["mean"]]) as? [String: Any] else { return false }
            for id in ids {
                climSeries[id + range.rawValue] = ((r[id] as? [[String: Any]]) ?? []).compactMap { p in
                    guard let s = (p["start"] as? NSNumber)?.doubleValue, let v = (p["mean"] as? NSNumber)?.doubleValue else { return nil }
                    return SeriesPoint(date: Date(timeIntervalSince1970: s / 1000), value: v)
                }
            }
        }
        return true
    }
}
