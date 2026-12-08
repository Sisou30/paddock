import Foundation

/// Petit client REST Home Assistant pour les widgets et les raccourcis (pas de WebSocket hors de l'app).
enum HARest {
    enum Err: LocalizedError { case notConfigured, unreachable, http(Int)
        var errorDescription: String? {
            switch self { case .notConfigured: "Ouvre Paddock pour connecter Home Assistant"; case .unreachable: "Home Assistant injoignable"; case .http(let c): "Erreur \(c)" }
        }
    }

    private static func request(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Data {
        guard let token = Keychain.get("ha.token") else { throw Err.notConfigured }
        let urls = Keychain.haURLs
        guard !urls.isEmpty else { throw Err.notConfigured }
        var last: Error = Err.unreachable
        for base in urls {
            guard let url = URL(string: path, relativeTo: base) else { continue }
            var r = URLRequest(url: url, timeoutInterval: 5)
            r.httpMethod = method
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            if let body {
                r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                r.httpBody = try JSONSerialization.data(withJSONObject: body)
            }
            do {
                let (d, resp) = try await URLSession.shared.data(for: r)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if (200..<300).contains(code) { return d }
                last = Err.http(code)
                if code == 401 || code == 400 { throw last }
            } catch let e as Err { throw e } catch { last = Err.unreachable }
        }
        throw last
    }

    static func state(_ id: String) async throws -> HAEntity? {
        let d = try await request("/api/states/\(id)")
        return (try JSONSerialization.jsonObject(with: d) as? [String: Any]).flatMap(HAEntity.init(json:))
    }

    static func states(_ ids: [String]) async -> [String: HAEntity] {
        await withTaskGroup(of: (String, HAEntity?).self) { g in
            for id in Set(ids) { g.addTask { (id, try? await state(id)) } }
            var out: [String: HAEntity] = [:]
            for await (id, e) in g { if let e { out[id] = e } }
            return out
        }
    }

    /// image d'une caméra (instantané Home Assistant)
    static func cameraImage(_ id: String) async throws -> Data { try await request("/api/camera_proxy/\(id)") }

    static func call(_ domain: String, _ service: String, _ data: [String: Any]) async throws {
        _ = try await request("/api/services/\(domain)/\(service)", method: "POST", body: data)
    }
}
