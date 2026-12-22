import Foundation

enum ConnState: Equatable {
    case idle, connecting, connected, authFailed
    case failed(String)
    var label: String {
        switch self {
        case .idle: "Non configuré"
        case .connecting: "Connexion…"
        case .connected: "En direct"
        case .authFailed: "Jeton refusé"
        // a short line for the header; the reasons, one per address, are in `detail`
        case .failed(let m): m.contains("\n") || m.count > 40 ? "Home Assistant injoignable" : m
        }
    }
    var detail: String? { if case .failed(let m) = self, m != label { return m } else { return nil } }
}

enum HAError: LocalizedError {
    /// `server`: Home Assistant said no; `code` is its error code (`unknown_command`, `not_found`…)
    case notConnected, server(String, code: String = ""), badResponse, timeout
    var errorDescription: String? {
        switch self {
        case .notConnected: "Pas connecté à Home Assistant"
        case .server(let m, _): m
        case .badResponse: "Réponse inattendue"
        case .timeout: "Délai dépassé"
        }
    }
}

/// Client WebSocket minimal pour l'API Home Assistant (`/api/websocket`).
/// Essaie chaque URL dans l'ordre (locale puis externe) et se reconnecte tout seul.
@MainActor
final class HAClient {
    var onConnState: ((ConnState) -> Void)?
    var onReady: (([HAEntity]) -> Void)?
    var onStateChanged: ((String, HAEntity?) -> Void)?

    private(set) var baseURL: URL?
    private var urls: [URL] = []
    private var token = ""
    private var task: URLSessionWebSocketTask?
    private let session = URLSession(configuration: .default)
    private var nextId = 1
    private var pending: [Int: CheckedContinuation<Any?, Error>] = [:]
    private var subscriptions: [Int: ([String: Any]) -> Void] = [:]
    private var generation = 0
    private var retry = 0

    func configure(urls: [URL], token: String) {
        self.urls = urls; self.token = token
        restart()
    }

    /// The demo home answers in place of a server (see DemoHome).
    private var demo: DemoHome?

    func startDemo(_ home: DemoHome) {
        stop()
        demo = home
        home.stateChanged = { [weak self] id, e in self?.onStateChanged?(id, e) }
        home.event = { [weak self] id, ev in self?.subscriptions[id]?(ev) }
        onReady?(home.entities())
        onConnState?(.connected)
    }

    func restart() {
        generation += 1
        demo = nil
        teardown(error: HAError.notConnected)
        guard !urls.isEmpty, !token.isEmpty else { onConnState?(.idle); return }
        let g = generation
        Task { await self.run(g) }
    }

    func stop() { generation += 1; demo = nil; teardown(error: HAError.notConnected) }

    // MARK: - API

    @discardableResult
    func send(_ msg: [String: Any], timeout: TimeInterval = 20) async throws -> Any? {
        if let demo { let id = nextId; nextId += 1; return try demo.answer(msg, id: id) }
        guard let task else { throw HAError.notConnected }
        let id = nextId; nextId += 1
        var m = msg; m["id"] = id
        let data = try JSONSerialization.data(withJSONObject: m)
        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<Any?, Error>) in
            pending[id] = c
            task.send(.string(String(decoding: data, as: UTF8.self))) { [weak self] err in
                guard let err else { return }
                Task { @MainActor in self?.pending.removeValue(forKey: id)?.resume(throwing: err) }
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                self?.pending.removeValue(forKey: id)?.resume(throwing: HAError.timeout)
            }
        }
    }

    /// Returns the subscription's number, for `unsubscribe`.
    @discardableResult
    func subscribe(_ msg: [String: Any], handler: @escaping ([String: Any]) -> Void) async throws -> Int {
        guard task != nil || demo != nil else { throw HAError.notConnected }
        let id = nextId
        subscriptions[id] = handler
        do { try await send(msg) } catch { subscriptions.removeValue(forKey: id); throw error }
        return id
    }

    func unsubscribe(_ id: Int) async {
        guard subscriptions.removeValue(forKey: id) != nil else { return }
        _ = try? await send(["type": "unsubscribe_events", "subscription": id])
    }

    func callService(_ domain: String, _ service: String, _ data: [String: Any] = [:], returnResponse: Bool = false) async throws -> Any? {
        var m: [String: Any] = ["type": "call_service", "domain": domain, "service": service, "service_data": data]
        if returnResponse { m["return_response"] = true }
        return try await send(m)
    }

    // MARK: - connexion

    private func run(_ g: Int) async {
        onConnState?(.connecting)
        var why: [String] = []
        for url in urls {
            guard g == generation else { return }
            switch await attempt(url, g) {
            case .ok: retry = 0; return
            case .auth: onConnState?(.authFailed); return
            case .fail(let error):
                // what went wrong at each address, in words: the banner shows it
                let text = error.map { e in (try? HALogin(url.absoluteString)).map { $0.explain(e) } ?? e.localizedDescription } ?? "\(url.host ?? "") ne répond pas comme Home Assistant."
                why.append(urls.count > 1 ? "\(url == urls.first ? "Maison" : "Externe") : \(text)" : text)
            }
        }
        guard g == generation else { return }
        onConnState?(.failed(why.isEmpty ? "Home Assistant injoignable" : why.joined(separator: "\n")))
        scheduleReconnect(g)
    }

    private enum Outcome { case ok, auth, fail(Error?) }

    private func attempt(_ base: URL, _ g: Int) async -> Outcome {
        guard var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return .fail(nil) }
        comps.scheme = comps.scheme == "https" ? "wss" : "ws"
        comps.path = "/api/websocket"
        guard let wsURL = comps.url else { return .fail(nil) }
        let t = session.webSocketTask(with: wsURL)
        t.maximumMessageSize = 64 * 1024 * 1024
        t.resume()
        do {
            let first = try await receiveJSON(t, timeout: 6)
            guard first["type"] as? String == "auth_required" else { t.cancel(); return .fail(nil) }
            let auth = try JSONSerialization.data(withJSONObject: ["type": "auth", "access_token": token])
            try await t.send(.string(String(decoding: auth, as: UTF8.self)))
            let res = try await receiveJSON(t, timeout: 6)
            guard g == generation else { t.cancel(); return .fail(nil) }
            if res["type"] as? String == "auth_invalid" { t.cancel(); return .auth }
            guard res["type"] as? String == "auth_ok" else { t.cancel(); return .fail(nil) }
        } catch {
            t.cancel(with: .goingAway, reason: nil); return .fail(error)
        }
        task = t; baseURL = base; nextId = 1
        Task { await self.receiveLoop(t, g) }
        do {
            try await subscribe(["type": "subscribe_events", "event_type": "state_changed"]) { [weak self] ev in
                guard let data = ev["data"] as? [String: Any], let id = data["entity_id"] as? String else { return }
                let new = (data["new_state"] as? [String: Any]).flatMap(HAEntity.init(json:))
                self?.onStateChanged?(id, new)
            }
            let states = try await send(["type": "get_states"], timeout: 30) as? [[String: Any]] ?? []
            onReady?(states.compactMap(HAEntity.init(json:)))
            onConnState?(.connected)
            return .ok
        } catch {
            teardown(error: error); return .fail(error)
        }
    }

    private func receiveJSON(_ t: URLSessionWebSocketTask, timeout: TimeInterval) async throws -> [String: Any] {
        let timer = Task { try await Task.sleep(for: .seconds(timeout)); t.cancel(with: .goingAway, reason: nil) }
        defer { timer.cancel() }
        let msg = try await t.receive()
        return try Self.decode(msg) as? [String: Any] ?? [:]
    }

    private static func decode(_ msg: URLSessionWebSocketTask.Message) throws -> Any {
        switch msg {
        case .string(let s): return try JSONSerialization.jsonObject(with: Data(s.utf8))
        case .data(let d): return try JSONSerialization.jsonObject(with: d)
        @unknown default: throw HAError.badResponse
        }
    }

    private func receiveLoop(_ t: URLSessionWebSocketTask, _ g: Int) async {
        while g == generation, task === t {
            do {
                let msg = try await t.receive()
                let obj = try Self.decode(msg)
                // HA peut regrouper plusieurs messages dans un tableau (coalesce)
                let list = (obj as? [[String: Any]]) ?? [(obj as? [String: Any]) ?? [:]]
                for m in list { handle(m) }
            } catch {
                guard g == generation, task === t else { return }
                teardown(error: error)
                onConnState?(.failed("Connexion perdue"))
                scheduleReconnect(g)
                return
            }
        }
    }

    private func handle(_ m: [String: Any]) {
        guard let id = m["id"] as? Int else { return }
        switch m["type"] as? String {
        case "result":
            guard let c = pending.removeValue(forKey: id) else { return }
            if m["success"] as? Bool == true { c.resume(returning: m["result"]) }
            else {
                let e = m["error"] as? [String: Any]
                c.resume(throwing: HAError.server(e?["message"] as? String ?? "Erreur Home Assistant", code: e?["code"] as? String ?? ""))
            }
        case "event":
            if let ev = m["event"] as? [String: Any] { subscriptions[id]?(ev) }
        case "pong": pending.removeValue(forKey: id)?.resume(returning: nil)
        default: break
        }
    }

    private func teardown(error: Error) {
        task?.cancel(with: .goingAway, reason: nil); task = nil
        let p = pending; pending = [:]; subscriptions = [:]
        p.values.forEach { $0.resume(throwing: error) }
    }

    private func scheduleReconnect(_ g: Int) {
        retry += 1
        let delay = min(30.0, 2.0 * Double(retry))
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, g == self.generation, self.task == nil else { return }
            await self.run(g)
        }
    }

    /// URL absolue pour une image servie par HA (ex. `entity_picture`).
    func absolute(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("http") { return URL(string: path) }
        guard let baseURL else { return nil }
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }
}
