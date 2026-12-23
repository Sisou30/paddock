import AppIntents
import Foundation

/// Actions rapides de la maison : boutons des widgets, et aussi disponibles dans Raccourcis / Siri.
enum HomeAction: String, AppEnum, CaseIterable {
    case gate, allOff, coversClose, coversOpen, officeClose, cinema, lightSalon, lightDesk, hueScreens, pump, trees, music, surveillance, alarmAway, alarmHome

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Action maison"
    static var caseDisplayRepresentations: [HomeAction: DisplayRepresentation] = [
        .gate: "Portail (ouvrir / fermer)", .allOff: "Tout éteindre", .coversClose: "Fermer les volets", .coversOpen: "Ouvrir les volets", .officeClose: "Fermer le volet du bureau",
        .cinema: "Mode cinéma", .lightSalon: "Lumière salon", .lightDesk: "Lampe de bureau", .hueScreens: "Étagère",
        .pump: "Pompe piscine", .trees: "Lumière des arbres", .music: "Musique salon (lecture / pause)",
        .surveillance: "Surveillance des caméras (activer / désactiver)", .alarmAway: "Surveillance : Absent", .alarmHome: "Surveillance : Maison"
    ]

    /// Disarms the house: only with the iPhone unlocked (RunProtectedHomeAction). Arming, the gate and the rest stay one tap away.
    var needsUnlock: Bool { self == .surveillance || self == .alarmHome }

    /// libellé court pour le bouton
    var label: String {
        switch self {
        case .gate: "Portail"; case .allOff: "Tout éteindre"; case .coversClose: "Fermer volets"; case .coversOpen: "Ouvrir volets"; case .officeClose: "Volet bureau"
        case .cinema: "Cinéma"; case .lightSalon: "Salon"; case .lightDesk: "Bureau"; case .hueScreens: "Étagère"
        case .pump: "Pompe"; case .trees: "Arbres"; case .music: "Musique"; case .surveillance: "Surveillance"; case .alarmAway: "Absent"; case .alarmHome: "Maison"
        }
    }

    var symbol: String {
        switch self {
        case .gate: "door.garage.closed"; case .allOff: "power"; case .coversClose: "blinds.horizontal.closed"; case .coversOpen: "blinds.horizontal.open"
        case .officeClose: "arrow.down.to.line"
        case .cinema: "film.fill"; case .lightSalon: "lamp.ceiling.fill"; case .lightDesk: "lamp.desk.fill"; case .hueScreens: "display"
        case .pump: "drop.circle.fill"; case .trees: "tree.fill"; case .music: "music.note"; case .surveillance: "video.badge.checkmark"; case .alarmAway: "shield.fill"; case .alarmHome: "house.fill"
        }
    }

    /// entité dont l'état allume le bouton (nil = bouton d'action ponctuelle)
    var stateEntity: String? {
        switch self {
        case .gate: HomeConfig.gateStateEntity.isEmpty ? nil : HomeConfig.gateStateEntity; case .cinema: HomeConfig.cinema
        case .lightSalon: HomeConfig.lights.first { $0.id == "living" }?.entity; case .lightDesk: HomeConfig.lights.first { $0.id == "desk" }?.entity; case .hueScreens: HomeConfig.lights.first { $0.id == "shelf" }?.entity
        case .pump: HomeConfig.pump; case .trees: HomeConfig.trees; case .music: HomeConfig.defaultSpeaker
        case .surveillance, .alarmAway, .alarmHome: HomeConfig.securityMain
        default: nil
        }
    }

    func isActive(_ e: HAEntity?) -> Bool {
        guard let e else { return false }
        switch self {
        case .gate: return HomeConfig.gateWord(e) == "open" || HomeConfig.gateWord(e) == "opening"
        case .music: return e.state == "playing"
        case .surveillance, .alarmAway: return e.state == "Away"
        case .alarmHome: return e.state == "Home"
        default: return e.state == "on"
        }
    }

    /// texte d'état sous le libellé
    func status(_ e: HAEntity?) -> String {
        guard let e, e.available else { return stateEntity == nil ? "" : "—" }
        switch self {
        case .gate: let w = HomeConfig.gateWord(e); return ["open": "Ouvert", "closed": "Fermé", "opening": "Ouverture…", "closing": "Fermeture…"][w] ?? w
        case .music: return e.state == "playing" ? (e.string("media_title") ?? "Lecture") : "En pause"
        case .surveillance: return isActive(e) ? "Activée" : "Désactivée"
        case .alarmAway, .alarmHome: return isActive(e) ? "Actif" : "—"
        default: return e.isOn ? "Allumé" : "Éteint"
        }
    }

    func run() async throws {
        switch self {
        case .gate:
            guard let g = HomeConfig.firstGate else { return }
            let entity = try await HARest.state(HomeConfig.gateStateEntity)
            let word = entity.map(HomeConfig.gateWord) ?? "closed"
            let call = g.service(opening: word == "closed" || word == "closing")
            try await HARest.call(call.domain, call.service, ["entity_id": g.command])
        case .allOff:
            try await HARest.call("homeassistant", "turn_off", ["entity_id": HomeConfig.lights.map(\.entity)])
            try? await HARest.call("switch", "turn_off", ["entity_id": HomeConfig.amp])
        case .coversClose: try await HARest.call("cover", "close_cover", ["entity_id": HomeConfig.allCovers.map(\.entity)])
        case .coversOpen: try await HARest.call("cover", "open_cover", ["entity_id": HomeConfig.allCovers.map(\.entity)])
        case .officeClose: try await HARest.call("cover", "close_cover", ["entity_id": HomeConfig.office])
        case .cinema: try await HARest.call("input_boolean", "toggle", ["entity_id": HomeConfig.cinema])
        case .lightSalon, .lightDesk, .hueScreens: try await HARest.call("homeassistant", "toggle", ["entity_id": stateEntity!])
        case .pump, .trees: try await HARest.call("switch", "toggle", ["entity_id": stateEntity!])
        case .music: try await HARest.call("media_player", "media_play_pause", ["entity_id": HomeConfig.defaultSpeaker])
        case .surveillance:
            // Absent (caméras en alerte) ↔ Maison
            let on = try await HARest.state(HomeConfig.securityMain)?.state == "Away"
            for id in HomeConfig.securityAll { try? await HARest.call("select", "select_option", ["entity_id": id, "option": on ? "Home" : "Away"]) }
        case .alarmAway, .alarmHome:
            for id in HomeConfig.securityAll { try? await HARest.call("select", "select_option", ["entity_id": id, "option": self == .alarmAway ? "Away" : "Home"]) }
        }
    }
}

/// Exécute une action (bouton de widget interactif, Raccourcis, Siri).
struct RunHomeAction: AppIntent {
    static var title: LocalizedStringResource = "Action Paddock"
    static var description = IntentDescription("Pilote la maison via Home Assistant.")
    static var openAppWhenRun = false

    @Parameter(title: "Action") var action: HomeAction

    init() {}
    init(_ action: HomeAction) { self.action = action }

    func perform() async throws -> some IntentResult {
        // what disarms the house never runs from here, where a locked iPhone is enough (Siri, Shortcuts, a widget)
        guard !action.needsUnlock else { throw HomeActionError.needsUnlock }
        await MainActor.run { HomeConfig.restore() }
        try await action.run()
        try? await Task.sleep(for: .milliseconds(800))   // laisse HA mettre à jour l'état avant le rafraîchissement du widget
        return .result()
    }
}

/// The same actions, for what disarms the house: iOS asks for Face ID / the code first when the iPhone is locked.
struct RunProtectedHomeAction: AppIntent {
    static var title: LocalizedStringResource = "Action Paddock protégée"
    static var description = IntentDescription("Désarme la surveillance : demande de déverrouiller l'appareil.")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Action") var action: HomeAction

    init() {}
    init(_ action: HomeAction) { self.action = action }

    func perform() async throws -> some IntentResult {
        await MainActor.run { HomeConfig.restore() }
        try await action.run()
        try? await Task.sleep(for: .milliseconds(800))
        return .result()
    }
}

enum HomeActionError: Error, CustomLocalizedStringResourceConvertible {
    case needsUnlock
    var localizedStringResource: LocalizedStringResource { "Cette action demande de déverrouiller l'appareil : utilise « Action Paddock protégée »." }
}
