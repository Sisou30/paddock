import Foundation
import Security

/// Jeton et adresses Home Assistant dans le trousseau, partagés entre l'app et les widgets
/// (groupe `<TeamID>.how.pad.paddock.shared`). Jamais dans UserDefaults ni dans le code.
enum Keychain {
    private static let service = "how.pad.paddock"

    /// groupe partagé : le préfixe d'équipe est injecté dans l'Info.plist (`AppIdentifierPrefix`)
    static var sharedGroup: String? {
        guard let p = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String, !p.isEmpty, !p.hasPrefix("$") else { return nil }
        return p + "how.pad.paddock.shared"
    }

    static func get(_ key: String) -> String? {
        // sans groupe précisé, la recherche couvre tous les groupes accessibles (app : privé + partagé ; widget : partagé)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func set(_ key: String, _ value: String?) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        // readable by the widgets once the iPhone has been unlocked after a restart; never copied to a backup or another device
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        if let g = sharedGroup {
            var shared = add; shared[kSecAttrAccessGroup as String] = g
            if SecItemAdd(shared as CFDictionary, nil) == errSecSuccess { return }
        }
        SecItemAdd(add as CFDictionary, nil)   // repli : trousseau privé de l'app
    }

    /// recopie un ancien élément privé dans le groupe partagé (installations antérieures aux widgets)
    /// A camera entity id and nothing else: what a notification or a link may name before it reaches an address.
    static func isCameraID(_ s: String) -> Bool { s.range(of: #"^camera\.[a-z0-9_]+$"#, options: .regularExpression) != nil }

    static func migrateToShared(_ key: String) {
        if let v = get(key) { set(key, v) }
    }

    // MARK: adresses Home Assistant (locale puis externe), lisibles par les widgets
    static var haURLs: [URL] {
        get { (get("ha.urls") ?? "").split(separator: "\n").compactMap { URL(string: String($0)) } }
        set { set("ha.urls", newValue.map(\.absoluteString).joined(separator: "\n")) }
    }
}
