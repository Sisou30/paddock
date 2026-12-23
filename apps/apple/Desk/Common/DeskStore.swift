import Foundation
import Observation
import SwiftUI

/// État de la maison pour les grands écrans (Apple TV, Mac) : même connexion WebSocket que l'app iPhone,
/// sans les parties propres au téléphone (widgets, notifications, jeux, films).
@MainActor
@Observable
final class DeskStore {
    var conn: ConnState = .idle
    var entities: [String: HAEntity] = [:]
    var serverURL: String { didSet { UserDefaults.standard.set(serverURL, forKey: "ha.local") } }
    var hasToken: Bool
    var lastError: String?

    /// caméra en plein écran (sonnette ouverte toute seule quand on sonne)
    var liveCamera: String?
    var ringAt: Date?
    /// change toutes les 10 s : nouvelles images des caméras
    var snapshotTick = 0

    @ObservationIgnored let client = HAClient()
    @ObservationIgnored private var lastRing: String?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    init() {
        HomeConfig.restore()
        #if DEBUG
        // essais avec le faux Home Assistant : `-debugToken T -ha.local http://127.0.0.1:8765` (jamais en Release)
        if let t = UserDefaults.standard.string(forKey: "debugToken") { Keychain.set("ha.token", t) }
        #endif
        serverURL = UserDefaults.standard.string(forKey: "ha.local") ?? HomeConfig.defaultURL
        hasToken = Keychain.get("ha.token") != nil
        client.onConnState = { [weak self] s in self?.conn = s }
        client.onReady = { [weak self] list in
            guard let self else { return }
            var d: [String: HAEntity] = [:]
            for e in list { d[e.id] = e }
            self.entities = d
            self.lastRing = d[HomeConfig.doorbellEvent]?.state
            Task { await self.loadHome() }
        }
        client.onStateChanged = { [weak self] id, e in
            guard let self else { return }
            self.entities[id] = e
            if id == HomeConfig.doorbellEvent { self.doorbellChanged(e) }
        }
    }

    /// Grows when the settings of the home (paddock.yaml) change.
    var configVersion = 0

    /// The home comes from paddock.yaml, served by the Paddock integration (same as the iPhone and the tablet).
    private func loadHome() async {
        guard let answer = try? await client.send(["type": "paddock/config"]) as? [String: Any],
              let json = try? JSONSerialization.data(withJSONObject: answer, options: [.sortedKeys]) else { return }
        if HomeConfig.loaded, String(data: json, encoding: .utf8) == Keychain.get("paddock.config") { return }
        if HomeConfig.receive(json: json) { lastRing = entities[HomeConfig.doorbellEvent]?.state; configVersion += 1 }
    }

    var isConfigured: Bool { hasToken && URL(string: serverURL) != nil }

    func start() {
        guard let url = URL(string: serverURL.trimmingCharacters(in: .whitespaces)) else { return }
        Keychain.haURLs = [url]          // pour les actions rapides (HomeAction, API REST)
        client.configure(urls: [url], token: Keychain.get("ha.token") ?? "")
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                self?.snapshotTick += 1
            }
        }
    }

    /// après la connexion (jeton créé par l'écran de connexion)
    func signedIn(url: String, token: String) {
        serverURL = url
        Keychain.set("ha.token", token)
        hasToken = true
        start()
    }

    func signOut() {
        client.stop()
        Keychain.set("ha.token", nil)
        hasToken = false
        entities = [:]
        conn = .idle
    }

    // MARK: - lecture

    func e(_ id: String) -> HAEntity? { entities[id] }
    func isOn(_ id: String) -> Bool { entities[id]?.isOn ?? false }
    func avail(_ id: String) -> Bool { entities[id]?.available ?? false }
    func number(_ id: String) -> Double? { entities[id]?.number }

    /// image fixe d'une caméra (l'URL porte son propre jeton d'accès, fourni par HA)
    func snapshot(_ camera: String) -> URL? {
        guard let pic = entities[camera]?.string("entity_picture"), let u = client.absolute(pic),
              var c = URLComponents(url: u, resolvingAgainstBaseURL: false) else { return nil }
        c.queryItems = (c.queryItems ?? []) + [URLQueryItem(name: "t", value: String(snapshotTick))]
        return c.url
    }

    /// direct HLS de la caméra (`camera/stream`)
    func hlsURL(_ camera: String) async -> URL? {
        guard let r = try? await client.send(["type": "camera/stream", "entity_id": camera, "format": "hls"]) as? [String: Any],
              let u = r["url"] as? String else { return nil }
        return client.absolute(u)
    }

    // MARK: - commandes

    func call(_ domain: String, _ service: String, _ data: [String: Any] = [:]) {
        Task {
            do { _ = try await client.callService(domain, service, data) }
            catch { lastError = error.localizedDescription }
        }
    }

    func optimistic(_ id: String, state: String, attrs: [String: Any] = [:]) {
        guard var e = entities[id] else { return }
        e.state = state
        for (k, v) in attrs { e.attributes[k] = v }
        entities[id] = e
    }

    func toggleLight(_ id: String) {
        let on = isOn(id)
        optimistic(id, state: on ? "off" : "on")
        // "homeassistant": a lamp on a plain relay is a switch or an input_boolean
        call("homeassistant", on ? "turn_off" : "turn_on", ["entity_id": id])
    }

    func toggleSwitch(_ id: String) {
        let on = isOn(id)
        optimistic(id, state: on ? "off" : "on")
        call("homeassistant", on ? "turn_off" : "turn_on", ["entity_id": id])
    }

    func allLightsOff() { lightsOff(HomeConfig.lights.map(\.entity)) }
    func lightsOff(_ entities: [String]) { call("homeassistant", "turn_off", ["entity_id": entities]) }

    func cover(_ ids: [String], _ cmd: String) {
        let svc = ["up": "open_cover", "down": "close_cover", "stop": "stop_cover"][cmd] ?? "stop_cover"
        call("cover", svc, ["entity_id": ids])
    }

    func script(_ id: String) { call("script", "turn_on", ["entity_id": id]) }

    func run(_ a: HomeAction) {
        Task {
            do { try await a.run() } catch { lastError = error.localizedDescription }
        }
    }

    // MARK: - sonnette

    private func doorbellChanged(_ e: HAEntity?) {
        guard let e, e.available, e.state != lastRing else { return }
        lastRing = e.state
        if let t = HADate.parse(e.state), Date().timeIntervalSince(t) > 60 { return }
        if let type = e.string("event_type"), type != "ring" { return }
        ringAt = .now
        liveCamera = HomeConfig.doorbellCamera
    }

    var ringing: Bool { ringAt.map { Date().timeIntervalSince($0) < 120 } ?? false }
}
