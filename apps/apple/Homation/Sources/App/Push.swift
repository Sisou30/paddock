import UIKit
import UserNotifications

/// Notifications push (sonnette…) : enregistrement auprès du relais (HomeConfig.pushRelay, aucun par défaut) et ouverture du direct au toucher.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// caméra à ouvrir quand on touche une notification (lue par RootView)
    static var openCamera: ((String) -> Void)?
    private static var pendingCamera: String?
    /// the same for a detection: the camera and when the notification said it
    static var openEvent: ((String, Date) -> Void)?
    private static var pendingEvent: (String, Date)?
    /// Orientations allowed right now: upright everywhere, except in the live camera and a recorded event, which widen it.
    /// An iPad turns freely.
    static var orientations: UIInterfaceOrientationMask = UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait

    func application(_ app: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { Self.orientations }

    /// Allows (or forbids) turning the phone, and turns the screen to a fitting orientation now.
    @MainActor static func allowRotation(_ on: Bool) {
        guard UIDevice.current.userInterfaceIdiom != .pad else { return }
        orientations = on ? .allButUpsideDown : .portrait
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        // leaving the live view while the phone lies on its side: back to upright at once
        if !on { scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in } }
    }

    func application(_ app: UIApplication, didFinishLaunchingWithOptions opts: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        // mode test (faux Home Assistant, captures du simulateur) : pas de notifications ni d'inscription au relais
        if UserDefaults.standard.string(forKey: "debugToken") != nil { return true }
        // no relay, no notification can come: do not ask for the permission for nothing (lot 7 decides how they arrive)
        guard !HomeConfig.pushRelay.isEmpty else { return true }
        c.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            if ok { DispatchQueue.main.async { app.registerForRemoteNotifications() } }
        }
        return true
    }

    func application(_ app: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(hex, forKey: "push.token")
        Task { await Self.register(hex) }
    }

    func application(_ app: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("push: enregistrement impossible", error)
    }

    /// The relay gives this phone its address (`device`) and the key to push to it; Home Assistant gets both,
    /// with the phone's own encryption key, so that only this phone can read what the integration sends it.
    /// Again at each launch: the token can change, and the relay can be out of reach for a while.
    static func register(_ token: String) async {
        guard !HomeConfig.pushRelay.isEmpty, let url = URL(string: HomeConfig.pushRelay + "/v1/register") else { return }
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        #if DEBUG
        let env = "sandbox"
        #else
        let env = "production"
        #endif
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["token": token, "env": env])
        guard let (data, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let device = json["device"], let key = json["key"] else { return }
        PushPhone.save(device: device, key: key)
        await MainActor.run { NotificationCenter.default.post(name: PushPhone.ready, object: nil) }
    }

    static func flushPending() {
        if let c = pendingCamera { pendingCamera = nil; openCamera?(c) }
        if let e = pendingEvent { pendingEvent = nil; openEvent?(e.0, e.1) }
    }

    // notification reçue app ouverte : on l'affiche quand même
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    // toucher la notification : une détection ouvre son événement, le reste (sonnette…) le direct de la caméra
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let content = r.notification.request.content
        guard let cam = content.userInfo["camera"] as? String else { return }
        // the integration's tag, which the Notification Service Extension makes the thread
        let detection = content.threadIdentifier == "paddock-person"
        let sent = r.notification.date
        await MainActor.run {
            if detection {
                if let open = Self.openEvent { open(cam, sent) } else { Self.pendingEvent = (cam, sent) }
            } else if let open = Self.openCamera { open(cam) } else { Self.pendingCamera = cam }
        }
    }
}
