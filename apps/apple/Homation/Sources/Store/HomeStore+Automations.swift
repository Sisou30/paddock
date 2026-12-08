import Foundation

/// Automatisations : la liste arrive en direct de l'intégration Paddock, la même sur tous les écrans de la maison.
extension HomeStore {
    /// À chaque connexion. Sans réponse de l'intégration (trop ancienne ou absente) : `unsupported`.
    func subscribeAutomations() async {
        do {
            try await client.subscribe(["type": "paddock/automations/subscribe"]) { [weak self] event in
                guard let self else { return }
                let items = (event["items"] as? [[String: Any]] ?? []).compactMap(Automation.init(json:))
                self.automations = Automation.sorted(items)
                self.autoStatus = .ready
            }
        } catch let error as HAError {
            if case .server = error { autoStatus = .unsupported }
        } catch {}
    }

    /// Enregistre ; renvoie nil, ou la raison du refus.
    func saveAutomation(_ automation: Automation) async -> String? {
        do { _ = try await client.send(["type": "paddock/automations/save", "item": automation.json]); return nil }
        catch { return error.localizedDescription }
    }

    func deleteAutomation(_ automation: Automation) {
        guard let uid = automation.uid else { return }
        automations.removeAll { $0.uid == uid }
        Task { _ = try? await client.send(["type": "paddock/automations/delete", "automation": uid]) }
    }

    /// Lance un mode tout de suite. Faux si Home Assistant a refusé.
    @discardableResult
    func runAutomation(_ automation: Automation) async -> Bool {
        guard let uid = automation.uid else { return false }
        do { _ = try await client.send(["type": "paddock/automations/run", "automation": uid]); return true } catch { return false }
    }

    /// Met en pause ou réactive, sans attendre la réponse pour l'affichage.
    func setAutomation(_ automation: Automation, enabled: Bool) {
        var next = automation
        next.enabled = enabled
        if let i = automations.firstIndex(where: { $0.uid == automation.uid }) { automations[i] = next }
        Task { if let refused = await saveAutomation(next) { lastError = refused } }
    }

    func automations(for entity: String) -> [Automation] { automations.filter { $0.action(for: entity) != nil } }
}
