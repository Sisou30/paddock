import UIKit

/// L'alarme : elle arrive en direct de l'intégration Paddock, la même que sur la tablette.
extension HomeStore {
    /// À chaque connexion. L'alarme fait partie des automatisations : coupée avec elles dans paddock.yaml.
    func subscribeAlarm() async {
        guard HomeConfig.automationsEnabled else { alarmStatus = .unsupported; return }
        do {
            try await client.subscribe(["type": "paddock/alarm/subscribe"]) { [weak self] event in
                guard let self, let next = PaddockAlarm(json: event) else { return }
                let before = self.alarm
                self.alarm = next
                self.alarmStatus = .ready
                if next.status == .disarmed { self.alarmDisarming = false }
                // une détection se fait sentir, même si l'app regardait ailleurs
                if next.asksForCode, before?.since != next.since { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
            }
        } catch let error as HAError {
            if case .server = error { alarmStatus = .unsupported }
        } catch {}
    }

    /// Envoie une commande ; nil, ou la raison du refus de Home Assistant (code, locked, sensors, armed…).
    private func alarmAsk(_ message: [String: Any]) async -> String? {
        do { _ = try await client.send(message); return nil } catch { return error.localizedDescription }
    }

    func armAlarm() async -> String? { await alarmAsk(["type": "paddock/alarm/arm"]) }
    func disarmAlarm(code: String? = nil) async -> String? {
        await alarmAsk(["type": "paddock/alarm/disarm", "code": code.map { $0 as Any } ?? NSNull()])
    }
    func saveAlarm(_ settings: PaddockAlarm.Settings) async -> String? { await alarmAsk(["type": "paddock/alarm/save", "settings": settings.json]) }
    /// Un message d'essai aux téléphones choisis, avant de les enregistrer.
    func testAlarmNotify(_ services: [String]) async -> String? { await alarmAsk(["type": "paddock/alarm/test_notify", "notify": services]) }
    /// Pose le code (`code` vide : plus de code) ; celui en place est demandé d'abord.
    func setAlarmCode(_ code: String, current: String?) async -> String? {
        await alarmAsk(["type": "paddock/alarm/set_code", "code": code, "current": current.map { $0 as Any } ?? NSNull()])
    }
}
