import CryptoKit
import Foundation

/// This phone for the Paddock push relay: its address and key there, and its own encryption key.
/// All in the shared keychain: the Notification Service Extension decrypts with the same key.
enum PushPhone {
    static let ready = Notification.Name("paddock.push.ready")

    /// made once on this phone, never leaves it except to its own Home Assistant
    static var secret: String {
        if let s = Keychain.get("push.secret") { return s }
        let s = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64EncodedString()
        Keychain.set("push.secret", s)
        return s
    }

    static func save(device: String, key: String) {
        Keychain.set("push.device", device)
        Keychain.set("push.key", key)
    }

    /// what Home Assistant needs to tell this phone, once the relay has answered
    static var registration: (device: String, key: String, secret: String)? {
        guard let device = Keychain.get("push.device"), let key = Keychain.get("push.key") else { return nil }
        return (device, key, secret)
    }

    /// A notification of the integration: `p` is its text, encrypted for this phone (AES-256-GCM, nonce first).
    static func open(_ blob: String) -> [String: Any]? {
        guard let s = Keychain.get("push.secret"), let key = Data(base64Encoded: s), let raw = Data(base64Encoded: blob),
              let box = try? AES.GCM.SealedBox(combined: raw),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: key)) else { return nil }
        return try? JSONSerialization.jsonObject(with: plain) as? [String: Any]
    }
}
