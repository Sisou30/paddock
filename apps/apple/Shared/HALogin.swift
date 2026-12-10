import Foundation

/// Connexion avec un compte Home Assistant (identifiant + mot de passe saisis par l'utilisateur),
/// comme la page de connexion de HA. On garde ensuite un jeton longue durée au nom de l'appareil
/// (« Paddock TV », « Paddock iPhone »…), visible et révocable dans le profil de l'utilisateur ;
/// le mot de passe n'est jamais enregistré. Sert à l'iPhone, à l'Apple TV et au Mac.
struct HALogin {
    /// identifiant d'application (IndieAuth) : l'adresse de retour est sur le même hôte, HA ne va rien chercher en ligne
    static let clientID = "http://paddock.app/"
    static let redirect = "http://paddock.app/auth"

    enum Step {
        /// formulaire à remplir (`username`, `password`, puis `code` si double authentification)
        case form(flowID: String, fields: [String], error: String?)
        case done(code: String)
    }

    enum Failure: LocalizedError {
        case badURL, unreachable, refused(String), badResponse
        var errorDescription: String? {
            switch self {
            case .badURL: "Adresse de Home Assistant invalide"
            case .unreachable: "Home Assistant injoignable à cette adresse"
            case .refused(let m): m
            case .badResponse: "Réponse inattendue de Home Assistant"
            }
        }
    }

    let base: URL

    init(_ address: String) throws {
        guard let u = URL(string: address.trimmingCharacters(in: .whitespaces)), u.scheme?.hasPrefix("http") == true, u.host != nil else { throw Failure.badURL }
        base = u
    }

    func start() async throws -> Step {
        try await step(post("/auth/login_flow", json: ["client_id": Self.clientID, "handler": ["homeassistant", nil] as [Any?], "redirect_uri": Self.redirect]))
    }

    func submit(_ flowID: String, _ values: [String: String]) async throws -> Step {
        var body: [String: Any] = ["client_id": Self.clientID]
        values.forEach { body[$0.key] = $0.value }
        return try step(await post("/auth/login_flow/\(flowID)", json: body))
    }

    /// code d'autorisation → jeton d'accès (30 min) → jeton longue durée pour cet appareil
    func longLivedToken(code: String, name: String) async throws -> String {
        let enc = { (s: String) in s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        let form = "grant_type=authorization_code&code=\(enc(code))&client_id=\(enc(Self.clientID))"
        var r = URLRequest(url: base.appending(path: "auth/token"), timeoutInterval: 10)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data(form.utf8)
        let (d, resp) = try await data(r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let access = j["access_token"] as? String else { throw Failure.refused("Connexion refusée par Home Assistant") }
        // la connexion a servi : seul le jeton de l'appareil reste dans le profil
        defer { if let refresh = j["refresh_token"] as? String { Task { await revoke(refresh) } } }
        do { return try await createLongLived(access: access, name: name) } catch {
            // un jeton porte déjà ce nom (appareil reconnecté) : Home Assistant le refuse, on le date
            guard case Failure.refused = error else { throw error }
            return try await createLongLived(access: access, name: "\(name) · \(Self.stamp())")
        }
    }

    /// « 2026-05-16 16:41 » : distingue deux connexions du même appareil dans la liste des jetons
    static func stamp(_ date: Date = .now) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }

    // MARK: - détails

    private func createLongLived(access: String, name: String) async throws -> String {
        guard var c = URLComponents(url: base, resolvingAgainstBaseURL: false) else { throw Failure.badURL }
        c.scheme = c.scheme == "https" ? "wss" : "ws"; c.path = "/api/websocket"
        guard let ws = c.url else { throw Failure.badURL }
        let t = URLSession.shared.webSocketTask(with: ws)
        t.resume()
        defer { t.cancel(with: .goingAway, reason: nil) }
        func recv() async throws -> [String: Any] {
            switch try await t.receive() {
            case .string(let s): return (try JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any]) ?? [:]
            case .data(let d): return (try JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
            @unknown default: return [:]
            }
        }
        func send(_ m: [String: Any]) async throws {
            try await t.send(.string(String(decoding: try JSONSerialization.data(withJSONObject: m), as: UTF8.self)))
        }
        _ = try await recv()                                   // auth_required
        try await send(["type": "auth", "access_token": access])
        guard try await recv()["type"] as? String == "auth_ok" else { throw Failure.refused("Connexion refusée par Home Assistant") }
        try await send(["id": 1, "type": "auth/long_lived_access_token", "client_name": name, "lifespan": 3650])
        for _ in 0..<5 {
            let m = try await recv()
            guard m["id"] as? Int == 1 else { continue }
            if let token = m["result"] as? String { return token }
            let msg = (m["error"] as? [String: Any])?["message"] as? String
            throw Failure.refused(msg ?? "Impossible de créer le jeton de cet appareil")
        }
        throw Failure.badResponse
    }

    private func revoke(_ refresh: String) async {
        var r = URLRequest(url: base.appending(path: "auth/revoke"), timeoutInterval: 10)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data("token=\(refresh.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")".utf8)
        _ = try? await URLSession.shared.data(for: r)
    }

    private func post(_ path: String, json: [String: Any]) async throws -> [String: Any] {
        var r = URLRequest(url: base.appending(path: String(path.dropFirst())), timeoutInterval: 10)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: json.mapValues { v -> Any in
            if let a = v as? [Any?] { return a.map { $0 ?? NSNull() } }
            return v
        })
        let (d, resp) = try await data(r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
        if code == 403 || code == 429 { throw Failure.refused("Trop d'essais : Home Assistant bloque la connexion un moment") }
        guard (200..<300).contains(code) else { throw Failure.refused(obj["message"] as? String ?? "Erreur \(code)") }
        return obj
    }

    private func data(_ r: URLRequest) async throws -> (Data, URLResponse) {
        do { return try await URLSession.shared.data(for: r) } catch { throw Failure.unreachable }
    }

    private func step(_ j: [String: Any]) throws -> Step {
        switch j["type"] as? String {
        case "create_entry":
            guard let code = j["result"] as? String else { throw Failure.badResponse }
            return .done(code: code)
        case "form":
            guard let id = j["flow_id"] as? String else { throw Failure.badResponse }
            let fields = (j["data_schema"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
            let err = (j["errors"] as? [String: Any])?.values.first as? String
            return .form(flowID: id, fields: fields, error: err.map(Self.explain))
        case "abort":
            throw Failure.refused(Self.explain(j["reason"] as? String ?? "abort"))
        default:
            throw Failure.badResponse
        }
    }

    static func explain(_ key: String) -> String {
        switch key {
        case "invalid_auth": "Identifiant ou mot de passe incorrect"
        case "invalid_code": "Code incorrect"
        case "login_expired": "Connexion expirée, recommence"
        case "user_not_allowed": "Ce compte n'a pas le droit de se connecter"
        default: "Connexion impossible (\(key))"
        }
    }

    static func label(_ field: String) -> String {
        switch field {
        case "username": "Nom d'utilisateur"
        case "password": "Mot de passe"
        case "code": "Code de vérification"
        default: field
        }
    }
}
