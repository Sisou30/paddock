import SwiftUI

/// 5 onglets : les écrans voisins sont regroupés avec un sélecteur en haut (Maison, Loisirs).
enum Tab: String, CaseIterable, Identifiable {
    case home, house, cameras, leisure, energy
    var id: String { rawValue }
    var title: String {
        switch self { case .home: "Accueil"; case .house: "Maison"; case .cameras: "Caméras"; case .leisure: "Loisirs"; case .energy: "Énergie" }
    }
    var symbol: String {
        switch self { case .home: "house.fill"; case .house: "lightbulb.fill"; case .cameras: "video.fill"; case .leisure: "film.fill"; case .energy: "bolt.fill" }
    }
}
enum HouseSection: String, CaseIterable { case lights, covers, cleaning, outdoor, autos
    var label: String { switch self { case .lights: "Éclairage"; case .covers: "Volets"; case .cleaning: "Ménage"; case .outdoor: "Extérieur"; case .autos: "Auto" } } }
enum LeisureSection: String, CaseIterable { case cinema, gaming, music
    var label: String { switch self { case .cinema: "Cinéma"; case .gaming: "Jeux"; case .music: "Musique" } } }

enum Sheet: String, Identifiable { case weather, agenda, climate, pool, settings, people; var id: String { rawValue } }

struct RootView: View {
    @Environment(HomeStore.self) private var store
    @AppStorage("tab5") private var tab: Tab = .home
    @AppStorage("house") private var house: HouseSection = .lights
    @AppStorage("leisure") private var leisure: LeisureSection = .cinema
    @AppStorage("theme") private var theme: ThemeChoice = .dark
    @State private var sheet: Sheet?

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let pal = theme.resolved(at: ctx.date)
            ZStack(alignment: .bottom) {
                pal.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    Header(tab: tab, theme: $theme, now: ctx.date, sheet: $sheet)
                    switch tab {
                    case .house:
                        Segmented(items: HouseSection.allCases.map { ($0.rawValue, $0.label, nil) }, selection: raw($house))
                            .padding(.horizontal, 16).padding(.bottom, 8)
                    case .leisure:
                        Segmented(items: LeisureSection.allCases.map { ($0.rawValue, $0.label, nil) }, selection: raw($leisure))
                            .padding(.horizontal, 16).padding(.bottom, 8)
                    default: EmptyView()
                    }
                    ScrollView {
                        Group {
                            switch tab {
                            case .home: HomeScreen(sheet: $sheet, tab: $tab)
                            case .house:
                                switch house {
                                case .lights: LightsScreen()
                                case .covers: CoversScreen()
                                case .cleaning: CleaningScreen()
                                case .outdoor: OutdoorScreen(sheet: $sheet)
                                case .autos: AutomationsScreen()
                                }
                            case .cameras: CamerasScreen()
                            case .leisure:
                                switch leisure {
                                case .cinema: CinemaScreen()
                                case .gaming: GamingScreen(sheet: $sheet)
                                case .music: MusicScreen()
                                }
                            case .energy: EnergyScreen()
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 110)
                    }
                    .scrollIndicators(.hidden)
                    .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "scrollBottom") ? .bottom : UserDefaults.standard.bool(forKey: "scrollMiddle") ? .center : .top)
                    .id("\(tab.rawValue)-\(house.rawValue)-\(leisure.rawValue)")
                }
                // fondu sous la barre d'onglets, jusqu'en bas de l'écran
                VStack(spacing: 0) {
                    Spacer()
                    LinearGradient(stops: [.init(color: pal.bg.opacity(0), location: 0), .init(color: pal.bg, location: 0.4)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 140)
                }
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
                TabBar(tab: $tab)
            }
            .environment(\.pal, pal)
            .preferredColorScheme(pal.isDark ? .dark : .light)
            .sheet(item: $sheet) { s in
                Group {
                    switch s {
                    case .weather: WeatherSheet()
                    case .agenda: AgendaSheet()
                    case .climate: ClimateSheet(initial: .inside)
                    case .pool: ClimateSheet(initial: .pool)
                    case .settings: SettingsSheet()
                    case .people: PeopleSheet()
                    }
                }
                .environment(\.pal, pal)
                .environment(store)
                .presentationDetents(s == .settings ? [.large] : [.medium, .large])
                .presentationBackground(pal.bg)
                .presentationCornerRadius(32)
            }
            // l'éditeur d'automatisation, ouvert depuis Maison › Auto ou depuis la pastille d'un appareil
            .sheet(item: Binding(get: { store.autoEditing }, set: { store.autoEditing = $0 })) { automation in
                AutomationEditor(draft: automation)
                    .environment(\.pal, pal)
                    .environment(store)
                    .presentationDetents([.large])
                    .presentationBackground(pal.bg)
                    .presentationCornerRadius(32)
            }
            .fullScreenCover(item: Binding(get: { store.liveCamera.map(LiveID.init) }, set: { store.liveCamera = $0?.id })) { live in
                CameraLiveView(camera: live.id).environment(\.pal, pal).environment(store)
            }
            .onAppear {
                if !store.isConfigured { sheet = .settings }
                #if DEBUG
                if let s = UserDefaults.standard.string(forKey: "sheet").flatMap(Sheet.init(rawValue:)) { sheet = s }
                // captures : `-autoEdit 0` ouvre la première automatisation, `-autoEdit mode` ou `schedule` une nouvelle
                if let which = UserDefaults.standard.string(forKey: "autoEdit"), !which.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        store.autoEditing = Int(which).flatMap { store.automations.indices.contains($0) ? store.automations[$0] : nil } ?? .new(mode: which == "mode")
                    }
                }
                if let c = UserDefaults.standard.string(forKey: "live"), !c.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { store.liveCamera = c } }
                #endif
            }
        }
    }

    private struct LiveID: Identifiable { let id: String }

    private func raw<T: RawRepresentable>(_ b: Binding<T>) -> Binding<String> where T.RawValue == String {
        Binding(get: { b.wrappedValue.rawValue }, set: { if let v = T(rawValue: $0) { b.wrappedValue = v } })
    }
}

struct Header: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let tab: Tab
    @Binding var theme: ThemeChoice
    let now: Date
    @Binding var sheet: Sheet?

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Circle().fill(dotColor).frame(width: 8, height: 8)
                    Text(store.conn == .connected ? Fmt.dayLong(now) : store.conn.label)
                        .font(.m(13, .semibold)).foregroundStyle(pal.text2)
                }
                Text(tab.title).font(.m(30, .bold)).foregroundStyle(pal.text).contentTransition(.opacity)
            }
            Spacer()
            Button { sheet = .people } label: {
                HStack(spacing: -9) {
                    ForEach(HomeConfig.people, id: \.entity) { p in
                        let st = store.e(p.entity)
                        Avatar(initial: String(p.name.prefix(1)), home: st?.state == "home")
                            .opacity(st == nil || st?.available == false ? 0.45 : 1)
                    }
                }
                .padding(.vertical, 6).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.94))
            .padding(.trailing, 8)
            Menu {
                Picker("Thème", selection: $theme) { ForEach(ThemeChoice.allCases) { Text($0.label).tag($0) } }
                Button { sheet = .settings } label: { Label("Réglages Home Assistant", systemImage: "gearshape") }
            } label: {
                Image(systemName: "circle.lefthalf.filled").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(pal.text).frame(width: 42, height: 42).background(pal.surface, in: Circle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private var dotColor: Color {
        switch store.conn { case .connected: pal.green; case .connecting: pal.accent; default: pal.coral }
    }
}

/// Barre d'onglets : l'onglet actif s'élargit en pastille jaune avec son nom.
struct TabBar: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Binding var tab: Tab
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases) { t in
                let a = t == tab
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = t }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: t.symbol).font(.system(size: 16, weight: .semibold))
                        if a { Text(t.title).font(.m(14, .bold)).lineLimit(1).fixedSize() }
                    }
                    .foregroundStyle(a ? pal.onAccent : pal.text2)
                    .padding(.horizontal, a ? 16 : 0)
                    .frame(maxWidth: a ? nil : .infinity, minHeight: 46)
                    .background { if a { Capsule().fill(pal.accent).matchedGeometryEffect(id: "pill", in: ns) } }
                    .overlay(alignment: .topTrailing) {
                        if t == .cameras && !store.personAlerts.isEmpty && !a { Circle().fill(pal.coral).frame(width: 8, height: 8).offset(x: -18, y: 8) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(scale: 0.92))
                .accessibilityLabel(t.title)
            }
        }
        .padding(6)
        .background(pal.surface, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }
}
