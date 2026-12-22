import UserNotifications
import WidgetKit

/// Déchiffre les notifications de l'intégration (relais Paddock), puis ajoute l'image de la caméra (ex. sonnette) à la notification avant son affichage.
/// Le jeton Home Assistant est lu dans le trousseau partagé ; l'image est demandée directement à HA.
final class NotificationService: UNNotificationServiceExtension {
    private var handler: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler handler: @escaping (UNNotificationContent) -> Void) {
        self.handler = handler
        let c = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        content = c
        // from the Paddock integration, through the relay: the texts are encrypted for this phone only
        if let blob = c.userInfo["p"] as? String {
            var info = c.userInfo
            info["p"] = nil
            if let m = PushPhone.open(blob) {
                if let t = m["t"] as? String { c.title = t }
                c.body = (m["b"] as? String) ?? ""
                if let tag = m["tag"] as? String {
                    c.threadIdentifier = tag
                    // someone at the door: the app's own ding-dong (Homation/Resources/Sounds), not the phone's alert sound
                    if tag == "paddock-doorbell" { c.sound = UNNotificationSound(named: UNNotificationSoundName("doorbell.caf")) }
                }
                if let cam = m["camera"] as? String { info["camera"] = cam }
            }
            c.userInfo = info
        }
        // nouvelle image pour le widget Sonnette (écran d'accueil, CarPlay)
        if c.userInfo["camera"] != nil { WidgetCenter.shared.reloadTimelines(ofKind: "how.pad.paddock.doorbell") }
        guard let camera = c.userInfo["camera"] as? String, Keychain.isCameraID(camera), let token = Keychain.get("ha.token") else { handler(c); return }
        Task {
            for base in Keychain.haURLs {
                guard let url = URL(string: "/api/camera_proxy/\(camera)", relativeTo: base) else { continue }
                var r = URLRequest(url: url, timeoutInterval: 8)
                r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                guard let (data, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200 else { continue }
                let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
                if (try? data.write(to: file)) != nil, let att = try? UNNotificationAttachment(identifier: "camera", url: file) {
                    c.attachments = [att]
                }
                break
            }
            handler(c)
        }
    }

    override func serviceExtensionTimeWillExpire() {
        if let handler, let content { handler(content) }
    }
}
