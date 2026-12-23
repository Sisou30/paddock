import WidgetKit
import SwiftUI
import AppIntents

@main
struct HomationWidgets: WidgetBundle {
    var body: some Widget { ButtonsWidget(); CarWidget(); DoorbellWidget() }
}

/// Choix des 4 boutons (appui long sur le widget → Modifier le widget), parmi ce que `paddock.yaml` nomme.
struct ButtonsConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Boutons Paddock"
    static var description = IntentDescription("Quatre commandes de la maison sur l'écran d'accueil.")
    @Parameter(title: "Bouton 1") var slot1: WidgetChoice?
    @Parameter(title: "Bouton 2") var slot2: WidgetChoice?
    @Parameter(title: "Bouton 3") var slot3: WidgetChoice?
    @Parameter(title: "Bouton 4") var slot4: WidgetChoice?
    var chosen: [String?] { [slot1?.id, slot2?.id, slot3?.id, slot4?.id] }
    /// What a place left alone shows, when the home has it.
    static let preferred = ["gate:", "allOff", "coversClose", "cinema"]
}

struct ButtonsEntry: TimelineEntry {
    let date: Date
    let items: [WidgetItem?]
    let states: [String: HAEntity]
    let error: String?
}

struct ButtonsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ButtonsEntry { sampleEntry() }
    func snapshot(for c: ButtonsConfig, in context: Context) async -> ButtonsEntry {
        await buttonsEntry(c.chosen, ButtonsConfig.preferred, live: !context.isPreview)
    }
    func timeline(for c: ButtonsConfig, in context: Context) async -> Timeline<ButtonsEntry> {
        Timeline(entries: [await buttonsEntry(c.chosen, ButtonsConfig.preferred)], policy: .after(.now.addingTimeInterval(15 * 60)))
    }
}

/// Before the home is read, and in the gallery of a phone that never signed in.
func sampleEntry() -> ButtonsEntry {
    let samples: [(String, String, WidgetItem.Kind)] = [("Portail", "door.garage.closed", .allOff), ("Tout éteindre", "power", .allOff),
                                                         ("Fermer volets", "blinds.horizontal.closed", .coversClose), ("Cinéma", "film.fill", .cinema)]
    return ButtonsEntry(date: .now, items: samples.enumerated().map { WidgetItem(id: "sample\($0.offset)", name: $0.element.0, symbol: $0.element.1, kind: $0.element.2) },
                        states: [:], error: nil)
}

/// États des boutons lus dans Home Assistant (commun aux widgets à boutons).
func buttonsEntry(_ chosen: [String?], _ preferred: [String], live: Bool = true) async -> ButtonsEntry {
    let items = await MainActor.run { HomeConfig.restore(); return WidgetItem.slots(chosen: chosen, preferred: preferred) }
    // no home read yet: the sample buttons, which press nothing, and why
    if items.allSatisfy({ $0 == nil }) {
        return ButtonsEntry(date: .now, items: sampleEntry().items, states: [:], error: Keychain.get("ha.token") == nil ? HARest.Err.notConfigured.errorDescription : nil)
    }
    if Keychain.get("ha.token") == nil {
        return ButtonsEntry(date: .now, items: items, states: [:], error: HARest.Err.notConfigured.errorDescription)
    }
    let ids = items.compactMap { $0?.stateEntity }
    let states = live ? await HARest.states(ids) : [:]
    return ButtonsEntry(date: .now, items: items, states: states, error: live && !ids.isEmpty && states.isEmpty ? "Hors de portée de la maison" : nil)
}

struct ButtonsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "how.pad.paddock.buttons", intent: ButtonsConfig.self, provider: ButtonsProvider()) { e in
            ButtonsView(entry: e)
        }
        .configurationDisplayName("Commandes maison")
        .description("Quatre boutons pour piloter la maison sans ouvrir l'app.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

struct ButtonsView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: ButtonsEntry
    private var pal: Palette { scheme == .dark ? .dark : .light }

    var body: some View {
        Group {
            if family == .systemSmall {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow { cell(0); cell(1) }
                    GridRow { cell(2); cell(3) }
                }
                .padding(8)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle().fill(entry.error == nil ? pal.green : pal.coral).frame(width: 7, height: 7)
                        Text(entry.error ?? "Paddock").font(.m(12, .bold)).foregroundStyle(pal.text2).lineLimit(1)
                        Spacer()
                        Text(entry.date, style: .time).font(.m(11, .semibold)).foregroundStyle(pal.text3)
                    }
                    HStack(spacing: 6) { ForEach(0..<4, id: \.self) { cell($0) } }
                }
                .padding(12)
            }
        }
        .containerBackground(pal.bg, for: .widget)
    }

    @ViewBuilder private func cell(_ i: Int) -> some View {
        if i < entry.items.count, let a = entry.items[i] {
            let e = a.stateEntity.flatMap { entry.states[$0] }
            let on = a.isActive(e)
            // what disarms the house asks for the iPhone to be unlocked (lock screen, StandBy, CarPlay)
            if case .alarm = a.kind {
                // no button: a press on it opens the app, where the alarm is armed and disarmed
                face(a, e, on)
            } else if a.needsUnlock {
                pressable(a, e, on, RunProtectedWidgetItem(a.id))
            } else {
                pressable(a, e, on, RunWidgetItem(a.id))
            }
        } else {
            // a home with fewer than four things to press
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// A toggle, not a button: iOS shows its other side as soon as it is touched, without waiting for the home.
    /// That side says the action is on its way; the timeline that follows brings the real state back.
    private func pressable(_ a: WidgetItem, _ e: HAEntity?, _ on: Bool, _ intent: some AppIntent) -> some View {
        Toggle(isOn: false, intent: intent) { EmptyView() }
            .toggleStyle(PressedFace { working in face(a, e, on, working: working) })
            .accessibilityLabel(a.name)
    }

    private func face(_ a: WidgetItem, _ e: HAEntity?, _ on: Bool, working: Bool = false) -> some View {
            let ink = working ? pal.text : on ? pal.onAccent : pal.text
            return VStack(alignment: family == .systemSmall ? .center : .leading, spacing: family == .systemSmall ? 3 : 6) {
                Image(systemName: working ? "hourglass" : a.symbol)
                    .font(.system(size: family == .systemSmall ? 17 : 15, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(width: family == .systemSmall ? nil : 30, height: family == .systemSmall ? nil : 30)
                    .background { if family != .systemSmall { Circle().fill(on && !working ? pal.onAccent.opacity(0.12) : pal.control) } }
                // the small widget has no second line: the alarm says its state instead of its name
                Text(family == .systemSmall && a.id == "alarm" ? a.status(e) : a.name).font(.m(family == .systemSmall ? 10 : 12, .bold)).foregroundStyle(ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if family != .systemSmall {
                    Text(working ? "En cours…" : a.status(e)).font(.m(10, .semibold)).foregroundStyle(working ? pal.accentText : on ? pal.onAccent.opacity(0.7) : pal.text3).lineLimit(1)
                }
            }
            .padding(family == .systemSmall ? 4 : 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: family == .systemSmall ? .center : .topLeading)
            .background(working ? pal.onFill : on ? pal.accent : pal.surface, in: RoundedRectangle(cornerRadius: family == .systemSmall ? 16 : 18, style: .continuous))
            .overlay { if working { RoundedRectangle(cornerRadius: family == .systemSmall ? 16 : 18, style: .continuous).strokeBorder(pal.accent, lineWidth: 2) } }
    }
}

/// Draws the whole button from the toggle's side: `true` from the touch until the widget is drawn again.
private struct PressedFace<Face: View>: ToggleStyle {
    let face: (Bool) -> Face
    func makeBody(configuration: Configuration) -> some View { face(configuration.isOn) }
}

// MARK: - Voiture (CarPlay)

/// Les commandes utiles en arrivant ou en partant ; s'affiche aussi dans CarPlay (iOS 26, taille petite).
struct CarConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Voiture Paddock"
    static var description = IntentDescription("Portail, volets et surveillance, pensés pour la voiture.")
    @Parameter(title: "Bouton 1") var slot1: WidgetChoice?
    @Parameter(title: "Bouton 2") var slot2: WidgetChoice?
    @Parameter(title: "Bouton 3") var slot3: WidgetChoice?
    @Parameter(title: "Bouton 4") var slot4: WidgetChoice?
    var chosen: [String?] { [slot1?.id, slot2?.id, slot3?.id, slot4?.id] }
    static let preferred = ["gate:", "coversClose", "coversOpen", "surveillance"]
}

struct CarProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ButtonsEntry { sampleEntry() }
    func snapshot(for c: CarConfig, in context: Context) async -> ButtonsEntry {
        await buttonsEntry(c.chosen, CarConfig.preferred, live: !context.isPreview)
    }
    func timeline(for c: CarConfig, in context: Context) async -> Timeline<ButtonsEntry> {
        Timeline(entries: [await buttonsEntry(c.chosen, CarConfig.preferred)], policy: .after(.now.addingTimeInterval(15 * 60)))
    }
}

struct CarWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "how.pad.paddock.car", intent: CarConfig.self, provider: CarProvider()) { e in
            ButtonsView(entry: e)
        }
        .configurationDisplayName("Voiture")
        .description("Portail, volets et surveillance — aussi dans CarPlay.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

// MARK: - Sonnette

struct DoorbellEntry: TimelineEntry {
    let date: Date
    let image: UIImage?
    let lastRing: Date?
    let error: String?
}

/// Dernière image de la sonnette et heure du dernier coup de sonnette.
/// Rechargé à chaque notification de sonnette (extension de notification) et au plus tard toutes les 15 min.
struct DoorbellProvider: TimelineProvider {
    func placeholder(in context: Context) -> DoorbellEntry { DoorbellEntry(date: .now, image: nil, lastRing: nil, error: nil) }
    func getSnapshot(in context: Context, completion: @escaping (DoorbellEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        Task { completion(await load()) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DoorbellEntry>) -> Void) {
        Task { completion(Timeline(entries: [await load()], policy: .after(.now.addingTimeInterval(15 * 60)))) }
    }
    private func load() async -> DoorbellEntry {
        await MainActor.run { HomeConfig.restore() }
        guard Keychain.get("ha.token") != nil else { return DoorbellEntry(date: .now, image: nil, lastRing: nil, error: HARest.Err.notConfigured.errorDescription) }
        async let ring = try? HARest.state(HomeConfig.doorbellEvent)
        let data = try? await HARest.cameraImage(HomeConfig.doorbellCamera)
        // vignette réduite : les widgets ont peu de mémoire
        let image = data.flatMap(UIImage.init(data:))?.preparingThumbnail(of: CGSize(width: 640, height: 360))
        let last = await ring.flatMap { HADate.parse($0.state) }
        return DoorbellEntry(date: .now, image: image, lastRing: last, error: image == nil ? "Hors de portée de la maison" : nil)
    }
}

struct DoorbellWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "how.pad.paddock.doorbell", provider: DoorbellProvider()) { e in DoorbellView(entry: e) }
            .configurationDisplayName("Sonnette")
            .description("La dernière image de la sonnette. Touchez pour voir le direct.")
            .supportedFamilies([.systemSmall, .systemMedium])
            .contentMarginsDisabled()
    }
}

struct DoorbellView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DoorbellEntry
    private var pal: Palette { scheme == .dark ? .dark : .light }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let img = entry.image {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                pal.surface.overlay { Image(systemName: "video.slash.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(pal.text3) }
            }
            LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                Label("Sonnette", systemImage: "bell.fill").font(.m(13, .bold)).foregroundStyle(.white)
                Text(caption).font(.m(11, .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
            }
            .padding(10)
        }
        .containerBackground(.black, for: .widget)
        .widgetURL(URL(string: "paddock://camera/\(HomeConfig.doorbellCamera)"))
    }

    private var caption: String {
        if let e = entry.error { return e }
        guard let d = entry.lastRing else { return "Aucun passage" }
        let f = Calendar.current.isDateInToday(d) ? d.formatted(date: .omitted, time: .shortened) : d.formatted(.dateTime.day().month(.abbreviated).hour().minute())
        return "Sonné à " + f
    }
}
