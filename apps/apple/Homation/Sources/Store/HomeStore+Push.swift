import UIKit

/// Notifications of the integration (alarm…): Home Assistant learns how to reach this phone through the relay.
extension HomeStore {
    /// At each connection, and when the relay has just answered. An older integration does not know it: nothing happens.
    func registerPhone() async {
        guard !demo, let reg = PushPhone.registration else { return }
        var msg: [String: Any] = ["type": "paddock/push/register", "name": UIDevice.current.name,
                                  "device": reg.device, "key": reg.key, "secret": reg.secret]
        if let id = UserDefaults.standard.string(forKey: "push.phone") { msg["phone"] = id }
        guard let result = try? await client.send(msg) as? [String: Any], let id = result["id"] as? String else { return }
        UserDefaults.standard.set(id, forKey: "push.phone")
    }
}
