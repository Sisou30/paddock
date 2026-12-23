import AppIntents

/// A thing of the home, as "Edit widget" lists it: read from the settings kept on the iPhone.
struct WidgetChoice: AppEntity {
    let id: String
    let name: String
    let symbol: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Bouton de la maison"
    static var defaultQuery = WidgetChoiceQuery()
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbol))
    }
}

struct WidgetChoiceQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetChoice] {
        let all = try await suggestedEntities()
        return identifiers.compactMap { id in all.first { $0.id == id } }
    }
    func suggestedEntities() async throws -> [WidgetChoice] {
        await MainActor.run {
            HomeConfig.restore()
            return WidgetItem.all.map { WidgetChoice(id: $0.id, name: $0.name, symbol: $0.symbol) }
        }
    }
}

enum WidgetPress {
    /// Reads the settings and the state again: the widget may be old, the home is not.
    static func run(_ id: String, unlocked: Bool) async throws {
        let item = await MainActor.run { HomeConfig.restore(); return WidgetItem.all.first { $0.id == id } }
        guard let item else { return }
        guard unlocked || !item.needsUnlock else { throw HomeActionError.needsUnlock }
        var state: HAEntity?
        if let entity = item.stateEntity { state = try await HARest.state(entity) }
        for call in item.calls(state: state) {
            var data: [String: Any] = ["entity_id": call.entities]
            if let option = call.option { data["option"] = option }
            try await HARest.call(call.domain, call.service, data)
        }
        try? await Task.sleep(for: .milliseconds(800))   // lets Home Assistant update the state before the widget reloads
    }
}

/// A press on a widget button. It never disarms: that goes through `RunProtectedWidgetItem`.
struct RunWidgetItem: AppIntent {
    static var title: LocalizedStringResource = "Bouton de widget Paddock"
    static var isDiscoverable = false

    @Parameter(title: "Bouton") var item: String

    init() {}
    init(_ item: String) { self.item = item }

    func perform() async throws -> some IntentResult {
        try await WidgetPress.run(item, unlocked: false)
        return .result()
    }
}

/// The same for what disarms the house: iOS asks for Face ID / the code first when the iPhone is locked.
struct RunProtectedWidgetItem: AppIntent {
    static var title: LocalizedStringResource = "Bouton de widget Paddock protégé"
    static var isDiscoverable = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Bouton") var item: String

    init() {}
    init(_ item: String) { self.item = item }

    func perform() async throws -> some IntentResult {
        try await WidgetPress.run(item, unlocked: true)
        return .result()
    }
}
