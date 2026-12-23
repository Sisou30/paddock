import SwiftUI

enum DeskSection: String, CaseIterable, Identifiable {
    case home, cameras, lights, covers, heating, cinema
    var id: String { rawValue }
    /// Les sections de cette maison : le chauffage seulement quand paddock.yaml le décrit.
    @MainActor static var visible: [DeskSection] { allCases.filter { $0 != .heating || HomeConfig.hasHeating } }
    var title: String {
        switch self { case .home: "Accueil"; case .cameras: "Caméras"; case .lights: "Lumières"; case .covers: "Volets"; case .heating: "Chauffage"; case .cinema: "Cinéma" }
    }
    var icon: String {
        switch self { case .home: "house.fill"; case .cameras: "video.fill"; case .lights: "lightbulb.fill"; case .covers: "blinds.horizontal.closed"; case .heating: "thermometer.medium"; case .cinema: "film.fill" }
    }
    @MainActor @ViewBuilder var screen: some View {
        switch self {
        case .home: HomeDesk()
        case .cameras: CamerasDesk()
        case .lights: LightsDesk()
        case .covers: CoversDesk()
        case .heating: HeatingDesk()
        case .cinema: CinemaDesk()
        }
    }
}

/// Défilement + marges communes
struct DeskPage<Content: View>: View {
    @Environment(\.metrics) private var m
    @Environment(\.snapshotting) private var snapshotting
    @ViewBuilder var content: Content
    var body: some View {
        let page = VStack(alignment: .leading, spacing: m.gap) { content }
            .padding(m.pad)
            .frame(maxWidth: .infinity, alignment: .leading)
        if snapshotting { page } else { ScrollView { page } }
    }
}

// MARK: - Accueil

struct HomeDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    private let actions: [HomeAction] = [.gate, .coversClose, .coversOpen, .allOff, .surveillance, .cinema, .lightSalon, .music]

    var body: some View {
        DeskPage {
            TimelineView(.everyMinute) { ctx in
                HStack(alignment: .firstTextBaseline, spacing: m.gap) {
                    Text(ctx.date.formatted(Date.FormatStyle(locale: frLocale).hour(.twoDigits(amPM: .omitted)).minute())).font(.m(m.title * 1.6, .bold)).foregroundStyle(pal.text).tnum()
                    Text(ctx.date.formatted(Date.FormatStyle(locale: frLocale).weekday(.wide).day().month(.wide)).capitalizedFirst).font(.m(m.h2, .semibold)).foregroundStyle(pal.text2)
                    Spacer()
                    ConnBanner()
                }
            }
            HStack(spacing: m.gap) {
                stat("thermometer.sun.fill", "Dehors", fmtTemp(store.number(HomeConfig.tempOut)))
                ForEach(HomeConfig.indoor, id: \.temperature) { room in stat(room.icon, room.label, fmtTemp(store.number(room.temperature))) }
                stat(gateIcon, "Portail", gateText)
            }
            SectionTitle(text: "Commandes rapides")
            TileGrid(minWidth: m.tileMin, spacing: m.gap) {
                ForEach(actions, id: \.self) { a in
                    let e = a.stateEntity.flatMap { store.e($0) }
                    Tile(icon: a.symbol, title: a.label, status: a.status(e), on: a.isActive(e)) { store.run(a) }
                }
            }
        }
    }

    private var gateWord: String? { store.e(HomeConfig.gateStateEntity).map(HomeConfig.gateWord) }
    private var gateText: String {
        guard let s = gateWord else { return "—" }
        return ["open": "Ouvert", "closed": "Fermé", "opening": "Ouverture…", "closing": "Fermeture…"][s] ?? s
    }
    private var gateIcon: String { gateWord == "open" || gateWord == "opening" ? "door.garage.open" : "door.garage.closed" }

    private func stat(_ icon: String, _ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: m.gap * 0.2) {
            Label(label, systemImage: icon).font(.m(m.small, .bold)).foregroundStyle(pal.text2)
            Text(value).font(.m(m.title, .bold)).foregroundStyle(pal.text).tnum()
        }
        .padding(m.gap * 0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: m.corner, style: .continuous))
    }
}

// MARK: - Caméras

struct CamerasDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m

    var body: some View {
        DeskPage {
            HStack {
                Text("Caméras").font(.m(m.title, .bold)).foregroundStyle(pal.text)
                Spacer()
                if let mode = store.e(HomeConfig.securityMain)?.state {
                    Pill(icon: mode == "Away" ? "shield.fill" : "shield", title: mode == "Away" ? "Surveillance activée" : "Surveillance désactivée", accent: mode == "Away") {
                        store.run(.surveillance)
                    }
                }
            }
            TileGrid(minWidth: m.camMin, spacing: m.gap) {
                ForEach(HomeConfig.cameras) { c in
                    Button { store.liveCamera = c.id } label: {
                        ZStack(alignment: .bottomLeading) {
                            LiveImage(url: store.snapshot(c.id))
                            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                            HStack(spacing: m.gap * 0.3) {
                                Text(c.name).font(.m(m.body, .bold)).foregroundStyle(.white)
                                if store.isOn(c.person) {
                                    Label("Personne", systemImage: "figure.walk").font(.m(m.small, .bold))
                                        .foregroundStyle(pal.onAccent).padding(.horizontal, 10).padding(.vertical, 4).background(pal.accent, in: Capsule())
                                }
                            }
                            .padding(m.gap * 0.5)
                        }
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: m.corner, style: .continuous))
                        .opacity(store.avail(c.id) ? 1 : 0.4)
                    }
                    .deskButton()
                }
            }
        }
    }
}

// MARK: - Lumières

struct LightsDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m

    var body: some View {
        DeskPage {
            HStack {
                Text("Lumières").font(.m(m.title, .bold)).foregroundStyle(pal.text)
                Spacer()
                Pill(icon: "power", title: "Tout éteindre") { store.allLightsOff() }
            }
            ForEach(HomeConfig.lightRooms, id: \.self) { room in
                let lamps = HomeConfig.lights.filter { $0.room == room }
                HStack {
                    SectionTitle(text: room)
                    Spacer()
                    // one lamp alone already has its own switch
                    if lamps.count > 1 { Pill(icon: "power", title: "Éteindre") { store.lightsOff(lamps.map(\.entity)) } }
                }
                TileGrid(minWidth: m.tileMin, spacing: m.gap) {
                    ForEach(lamps) { l in
                        let e = store.e(l.entity)
                        Tile(icon: l.icon, title: l.name, status: status(e), on: e?.isOn ?? false, dimmed: !(e?.available ?? false)) { store.toggleLight(l.entity) }
                    }
                }
            }
            if !HomeConfig.scenes.isEmpty {
                SectionTitle(text: "Scènes")
                TileGrid(minWidth: m.tileMin, spacing: m.gap) {
                    ForEach(HomeConfig.scenes, id: \.entity) { s in
                        Tile(icon: s.icon, title: s.name) { store.call("scene", "turn_on", ["entity_id": s.entity]) }
                    }
                }
            }
        }
    }

    private func status(_ e: HAEntity?) -> String {
        guard let e, e.available else { return "Hors ligne" }
        guard e.isOn else { return "Éteinte" }
        if let b = e.double("brightness") { return "Allumée · \(Int((b / 255 * 100).rounded())) %" }
        return "Allumée"
    }
}

// MARK: - Volets

struct CoversDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m

    var body: some View {
        DeskPage {
            Text("Volets").font(.m(m.title, .bold)).foregroundStyle(pal.text)
            row("Tous les volets", "\(HomeConfig.allCovers.count) volets", HomeConfig.allCovers.map(\.entity))
            ForEach(HomeConfig.coverGroups, id: \.name) { g in
                SectionTitle(text: g.name)
                if g.covers.count > 1 { row("Tout « \(g.name) »", nil, g.covers.map(\.entity)) }
                ForEach(g.covers) { c in row(c.name, state(c.entity), [c.entity]) }
            }
        }
    }

    private func state(_ id: String) -> String {
        guard let e = store.e(id), e.available else { return "Hors ligne" }
        if let p = e.int("current_position") { return p == 0 ? "Fermé" : p == 100 ? "Ouvert" : "Ouvert à \(p) %" }
        return ["open": "Ouvert", "closed": "Fermé", "opening": "Ouverture…", "closing": "Fermeture…"][e.state] ?? e.state
    }

    private func row(_ name: String, _ status: String?, _ ids: [String]) -> some View {
        HStack(spacing: m.gap * 0.6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.m(m.body, .bold)).foregroundStyle(pal.text)
                if let status { Text(status).font(.m(m.small, .semibold)).foregroundStyle(pal.text2) }
            }
            Spacer()
            Pill(icon: "arrow.up", title: "Ouvrir") { store.cover(ids, "up") }
            Pill(icon: "stop.fill", title: "Stop") { store.cover(ids, "stop") }
            Pill(icon: "arrow.down", title: "Fermer") { store.cover(ids, "down") }
        }
        .padding(.horizontal, m.gap * 0.7).padding(.vertical, m.gap * 0.4)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: m.corner, style: .continuous))
    }
}

// MARK: - Cinéma

struct CinemaDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    @AppStorage("cine.projector") private var projector = false
    @AppStorage("cine.screen") private var screenDown = false

    var body: some View {
        let light = HomeConfig.lights.first { $0.id == "cinema" }?.entity
        DeskPage {
            Text("Cinéma").font(.m(m.title, .bold)).foregroundStyle(pal.text)
            TileGrid(minWidth: m.tileMin, spacing: m.gap) {
                Tile(icon: "film.fill", title: "Mode cinéma", status: store.isOn(HomeConfig.cinema) ? "Activé" : "Désactivé", on: store.isOn(HomeConfig.cinema)) {
                    store.call("input_boolean", "toggle", ["entity_id": HomeConfig.cinema])
                }
                Tile(icon: "video.fill", title: "Projecteur", status: projector ? "Allumé" : "Éteint", on: projector) {
                    projector.toggle(); store.script(projector ? HomeConfig.projectorOn : HomeConfig.projectorOff)
                }
                Tile(icon: "arrow.down.to.line", title: "Descendre l'écran", status: screenDown ? "Descendu" : "", on: screenDown) {
                    screenDown = true; store.script(HomeConfig.screenDown)
                }
                Tile(icon: "arrow.up.to.line", title: "Remonter l'écran", status: screenDown ? "" : "Remonté") {
                    screenDown = false; store.script(HomeConfig.screenUp)
                }
                Tile(icon: "hifispeaker.fill", title: "Ampli", status: store.isOn(HomeConfig.amp) ? "Allumé" : "Éteint", on: store.isOn(HomeConfig.amp)) {
                    store.toggleSwitch(HomeConfig.amp)
                }
                if let light {
                    Tile(icon: "lightbulb.fill", title: "Lumière cinéma", status: store.isOn(light) ? "Allumée" : "Éteinte", on: store.isOn(light), dimmed: !store.avail(light)) {
                        store.toggleLight(light)
                    }
                }
            }
        }
    }
}
