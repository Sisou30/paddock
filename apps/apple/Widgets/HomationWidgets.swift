import WidgetKit
import SwiftUI
import AppIntents

@main
struct HomationWidgets: WidgetBundle {
    var body: some Widget { ButtonsWidget(); CarWidget(); DoorbellWidget() }
}

/// Choix des 4 boutons (appui long sur le widget → Modifier le widget).
struct ButtonsConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Boutons Paddock"
    static var description = IntentDescription("Quatre commandes de la maison sur l'écran d'accueil.")
    @Parameter(title: "Bouton 1", default: .gate) var b1: HomeAction
    @Parameter(title: "Bouton 2", default: .allOff) var b2: HomeAction
    @Parameter(title: "Bouton 3", default: .coversClose) var b3: HomeAction
    @Parameter(title: "Bouton 4", default: .cinema) var b4: HomeAction
    var actions: [HomeAction] { [b1, b2, b3, b4] }
}

struct ButtonsEntry: TimelineEntry {
    let date: Date
    let actions: [HomeAction]
    let states: [String: HAEntity]
    let error: String?
}

struct ButtonsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ButtonsEntry {
        ButtonsEntry(date: .now, actions: [.gate, .allOff, .coversClose, .cinema], states: [:], error: nil)
    }
    func snapshot(for configuration: ButtonsConfig, in context: Context) async -> ButtonsEntry {
        await MainActor.run { HomeConfig.restore() }
        return context.isPreview ? placeholder(in: context) : await entry(configuration)
    }
    func timeline(for configuration: ButtonsConfig, in context: Context) async -> Timeline<ButtonsEntry> {
        await MainActor.run { HomeConfig.restore() }
        return Timeline(entries: [await entry(configuration)], policy: .after(.now.addingTimeInterval(15 * 60)))
    }
    private func entry(_ c: ButtonsConfig) async -> ButtonsEntry { await buttonsEntry(c.actions) }
}

/// États des boutons lus dans Home Assistant (commun aux widgets à boutons).
func buttonsEntry(_ actions: [HomeAction]) async -> ButtonsEntry {
    let ids = actions.compactMap(\.stateEntity)
    if Keychain.get("ha.token") == nil {
        return ButtonsEntry(date: .now, actions: actions, states: [:], error: HARest.Err.notConfigured.errorDescription)
    }
    let states = await HARest.states(ids)
    return ButtonsEntry(date: .now, actions: actions, states: states, error: !ids.isEmpty && states.isEmpty ? "Hors de portée de la maison" : nil)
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
        let a = entry.actions[i]
        let e = a.stateEntity.flatMap { entry.states[$0] }
        let on = a.isActive(e)
        // what disarms the house asks for the iPhone to be unlocked (lock screen, StandBy, CarPlay)
        if a.needsUnlock {
            Button(intent: RunProtectedHomeAction(a)) { face(a, e, on) }.buttonStyle(.plain)
        } else {
            Button(intent: RunHomeAction(a)) { face(a, e, on) }.buttonStyle(.plain)
        }
    }

    private func face(_ a: HomeAction, _ e: HAEntity?, _ on: Bool) -> some View {
            VStack(alignment: family == .systemSmall ? .center : .leading, spacing: family == .systemSmall ? 3 : 6) {
                Image(systemName: a.symbol)
                    .font(.system(size: family == .systemSmall ? 17 : 15, weight: .semibold))
                    .foregroundStyle(on ? pal.onAccent : pal.text)
                    .frame(width: family == .systemSmall ? nil : 30, height: family == .systemSmall ? nil : 30)
                    .background { if family != .systemSmall { Circle().fill(on ? pal.onAccent.opacity(0.12) : pal.control) } }
                Text(a.label).font(.m(family == .systemSmall ? 10 : 12, .bold)).foregroundStyle(on ? pal.onAccent : pal.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if family != .systemSmall {
                    Text(a.status(e)).font(.m(10, .semibold)).foregroundStyle(on ? pal.onAccent.opacity(0.7) : pal.text3).lineLimit(1)
                }
            }
            .padding(family == .systemSmall ? 4 : 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: family == .systemSmall ? .center : .topLeading)
            .background(on ? pal.accent : pal.surface, in: RoundedRectangle(cornerRadius: family == .systemSmall ? 16 : 18, style: .continuous))
    }
}

// MARK: - Voiture (CarPlay)

/// Les commandes utiles en arrivant ou en partant ; s'affiche aussi dans CarPlay (iOS 26, taille petite).
struct CarConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Voiture Paddock"
    static var description = IntentDescription("Portail, volets et surveillance, pensés pour la voiture.")
    @Parameter(title: "Bouton 1", default: .gate) var b1: HomeAction
    @Parameter(title: "Bouton 2", default: .coversClose) var b2: HomeAction
    @Parameter(title: "Bouton 3", default: .officeClose) var b3: HomeAction
    @Parameter(title: "Bouton 4", default: .surveillance) var b4: HomeAction
    var actions: [HomeAction] { [b1, b2, b3, b4] }
}

struct CarProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ButtonsEntry {
        ButtonsEntry(date: .now, actions: [.gate, .coversClose, .officeClose, .surveillance], states: [:], error: nil)
    }
    func snapshot(for c: CarConfig, in context: Context) async -> ButtonsEntry {
        await MainActor.run { HomeConfig.restore() }
        return context.isPreview ? placeholder(in: context) : await buttonsEntry(c.actions)
    }
    func timeline(for c: CarConfig, in context: Context) async -> Timeline<ButtonsEntry> {
        await MainActor.run { HomeConfig.restore() }
        return Timeline(entries: [await buttonsEntry(c.actions)], policy: .after(.now.addingTimeInterval(15 * 60)))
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
