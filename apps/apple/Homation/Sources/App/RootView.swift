import SwiftUI

enum Sheet: String, Identifiable { case weather, agenda, climate, pool, settings, people, openings; var id: String { rawValue } }

struct RootView: View {
    @Environment(HomeStore.self) private var store
    /// the screen shown: one of the four tabs, or one opened from Plus
    @AppStorage("screen") private var screen: Screen = .home
    @AppStorage("theme") private var theme: ThemeChoice = .dark
    @AppStorage(LiquidGlass.key) private var glass = LiquidGlass.standard
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var sheet: Sheet?

    // what is shown: the choice kept on the device, or Home when this home has no such screen
    private var shown: Screen { Screen.available.contains(screen) ? screen : .home }

    var body: some View {
        GeometryReader { window in page(WindowSize(width: window.size.width)) }
    }

    private func page(_ size: WindowSize) -> some View {
        TimelineView(.everyMinute) { ctx in
            let plain = theme.resolved(at: ctx.date)
            let pal = glass && LiquidGlass.available && !opaque ? plain.liquid : plain
            let screen = shown
            ZStack(alignment: .bottom) {
                if pal.glass { Backdrop(pal: pal).ignoresSafeArea() } else { pal.bg.ignoresSafeArea() }
                HStack(spacing: 0) {
                    if size.wide && store.blocker == nil {
                        SideBar(screen: Binding(get: { screen }, set: { self.screen = $0 }), rail: size == .rail)
                    }
                    ScrollView {
                        Group {
                            if let blocker = store.blocker { FirstRun(blocker: blocker, sheet: $sheet).frame(maxWidth: 560).frame(maxWidth: .infinity) } else {
                            if store.demo { DemoBanner() } else if let warning = store.warning { StatusBanner(warning: warning, sheet: $sheet) }
                            switch screen {
                            case .home: HomeScreen(sheet: $sheet, screen: $screen)
                            case .lights: LightsScreen()
                            case .covers: CoversScreen()
                            case .cleaning: CleaningScreen()
                            case .outdoor: OutdoorScreen(sheet: $sheet)
                            case .automations: AutomationsScreen()
                            case .cameras: CamerasScreen()
                            case .cinema: CinemaScreen()
                            case .gaming: GamingScreen(sheet: $sheet)
                            case .music: MusicScreen()
                            case .energy: EnergyScreen()
                            case .heating: HeatingScreen()
                            }
                            }
                        }
                        .padding(.horizontal, size.wide ? 24 : 16)
                        .padding(.top, 6)
                        .padding(.bottom, size.wide ? 24 : 110)
                    }
                    .scrollIndicators(.hidden)
                    .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "scrollBottom") ? .bottom : UserDefaults.standard.bool(forKey: "scrollMiddle") ? .center : .top)
                    .id(screen.rawValue)
                    // chauffage seul (sans énergie) : l'onglet porte son nom
                    .header(pal) { Header(title: screen.title, theme: $theme, now: ctx.date, sheet: $sheet) }
                }
                // fondu sous la barre d'onglets, jusqu'en bas de l'écran (le verre laisse voir la page)
                if !pal.glass && !size.wide { VStack(spacing: 0) {
                    Spacer()
                    LinearGradient(stops: [.init(color: pal.bg.opacity(0), location: 0), .init(color: pal.bg, location: 0.4)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 140)
                }
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false) }
                if store.blocker == nil && !size.wide { TabBar(screen: Binding(get: { screen }, set: { self.screen = $0 })) }
                // une détection ou l'alarme : par-dessus tout, jusqu'à ce qu'on la masque ou la désarme
                if let alarm = store.alarm, alarm.asksForCode, store.alarmDismissed != alarm.since {
                    AlarmAlert(alarm: alarm).transition(.opacity).zIndex(10)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: store.alarm?.since)
            .onChange(of: store.alarm?.since) { _, _ in
                // ce qui était ouvert se ferme : l'alerte doit être vue
                guard let alarm = store.alarm, alarm.asksForCode else { return }
                sheet = nil; store.autoEditing = nil; store.alarmSettingsOpen = false; store.noticesOpen = false; store.alarmDisarming = false; store.liveCamera = nil; store.eventRequest = nil
            }
            .environment(\.pal, pal)
            .environment(\.wide, size.wide)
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
                    case .openings: OpeningsSheet()
                    }
                }
                .environment(\.pal, pal)
                .environment(store)
                .presentationDetents(s == .settings ? [.large] : .page)
                .sheetGround(pal)
            }
            // l'éditeur d'automatisation, ouvert depuis Maison › Auto ou depuis la pastille d'un appareil
            .sheet(item: Binding(get: { store.autoEditing }, set: { store.autoEditing = $0 })) { automation in
                AutomationEditor(draft: automation)
                    .environment(\.pal, pal)
                    .environment(store)
                    .presentationDetents([.large])
                    .sheetGround(pal)
            }
            // Plus : les autres écrans, et le choix des quatre onglets
            .sheet(isPresented: Binding(get: { store.plusOpen }, set: { store.plusOpen = $0 })) {
                PlusSheet(screen: Binding(get: { screen }, set: { self.screen = $0 }))
                    .environment(\.pal, pal).environment(store)
                    .presentationDetents(.page).sheetGround(pal)
            }
            .sheet(isPresented: Binding(get: { store.noticesOpen }, set: { store.noticesOpen = $0 })) {
                NoticesSheet().environment(\.pal, pal).environment(store)
                    .presentationDetents([.large]).sheetGround(pal)
            }
            // les réglages de l'alarme, et le clavier pour la désarmer depuis sa carte
            .sheet(isPresented: Binding(get: { store.alarmSettingsOpen && store.alarm != nil }, set: { store.alarmSettingsOpen = $0 })) {
                if let alarm = store.alarm {
                    AlarmSettingsSheet(alarm: alarm)
                        .environment(\.pal, pal).environment(store)
                        .presentationDetents([.large]).sheetGround(pal)
                }
            }
            .background {
                Color.clear.sheet(isPresented: Binding(get: { store.alarmDisarming && store.alarm?.status != .disarmed }, set: { store.alarmDisarming = $0 })) {
                    DisarmSheet().environment(\.pal, pal).environment(store)
                        .presentationDetents([.large]).sheetGround(pal)
                }
            }
            // the detection a notification was tapped for
            .background {
                Color.clear.sheet(item: Binding(get: { store.eventRequest }, set: { store.eventRequest = $0 })) { request in
                    NotifiedEventView(request: request).environment(\.pal, pal).environment(store)
                        .presentationDetents([.large]).sheetGround(pal)
                }
            }
            .fullScreenCover(item: Binding(get: { store.liveCamera.map(LiveID.init) }, set: { store.liveCamera = $0?.id })) { live in
                CameraLiveView(camera: live.id).environment(\.pal, pal).environment(store)
            }
            .onAppear {
                #if DEBUG
                if let s = UserDefaults.standard.string(forKey: "sheet").flatMap(Sheet.init(rawValue:)) { sheet = s }
                // captures : `-autoEdit 0` ouvre la première automatisation, `-autoEdit mode` ou `schedule` une nouvelle
                if let which = UserDefaults.standard.string(forKey: "autoEdit"), !which.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        store.autoEditing = Int(which).flatMap { store.automations.indices.contains($0) ? store.automations[$0] : nil } ?? .new(mode: which == "mode")
                    }
                }
                if UserDefaults.standard.bool(forKey: "plus") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { store.plusOpen = true } }
                if UserDefaults.standard.bool(forKey: "alarmSettings") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { store.alarmSettingsOpen = true } }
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
    var title: String
    @Binding var theme: ThemeChoice
    let now: Date
    @Binding var sheet: Sheet?
    @AppStorage(LiquidGlass.key) private var glass = LiquidGlass.standard
    @Environment(\.wide) private var wide

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Circle().fill(dotColor).frame(width: 8, height: 8)
                    Text(store.conn == .connected ? Fmt.dayLong(now) : store.conn.label)
                        .font(.m(13, .semibold)).foregroundStyle(pal.text2)
                }
                Text(title).font(.m(30, .bold)).foregroundStyle(pal.text).contentTransition(.opacity)
            }
            Spacer()
            OpeningsButton { sheet = .openings }
                .padding(.trailing, 6)
            Button { sheet = .people } label: {
                HStack(spacing: -9) {
                    ForEach(HomeConfig.people, id: \.entity) { p in
                        let st = store.e(p.entity)
                        Avatar(initial: String(p.name.prefix(1)), home: st?.state == "home",
                               photo: p.photo ? store.imageURL(st?.string("entity_picture")) : nil,
                               faint: st == nil || st?.available == false)
                    }
                }
                .padding(.vertical, 6).padding(.horizontal, pal.glass ? 6 : 0).contentShape(Rectangle())
                .floating(pal, .clear, in: Capsule())
            }
            .buttonStyle(PressStyle(scale: 0.94))
            .padding(.trailing, 8)
            Menu {
                Picker("Thème", selection: $theme) { ForEach(ThemeChoice.allCases) { Text($0.label).tag($0) } }
                if LiquidGlass.available { Toggle("Liquid Glass", systemImage: "drop.halffull", isOn: $glass) }
                Button { sheet = .settings } label: { Label("Réglages Home Assistant", systemImage: "gearshape") }
            } label: {
                Image(systemName: "circle.lefthalf.filled").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(pal.text).frame(width: 42, height: 42).contentShape(Circle())
            }
            // the glass around the menu, not in its label: a menu stretches the glass of its label, a little oval
            .buttonStyle(.plain).frame(width: 42, height: 42).fixedSize()
            .floating(pal, pal.surface, in: Circle())
        }
        .padding(.horizontal, wide ? 26 : 20)
        .padding(.top, wide ? 14 : 6)
        .padding(.bottom, wide ? 14 : 10)
    }

    private var dotColor: Color {
        switch store.conn { case .connected: pal.green; case .connecting: pal.accent; default: pal.coral }
    }
}

/// Barre d'onglets : les onglets du téléphone (paddock.yaml › navigation.phone, autant qu'on veut), puis Plus ; l'onglet
/// actif s'élargit en pastille jaune avec son nom. Au-delà de quatre, les onglets défilent sur le côté et Plus reste au
/// bout. Un écran ouvert depuis Plus prend la place de Plus.
struct TabBar: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Binding var screen: Screen
    @Namespace private var ns
    var body: some View {
        let pinned = store.phonePinned
        let fromMore = !pinned.contains(screen)
        let scrolls = pinned.count > PhoneBar.tabs
        HStack(spacing: 4) {
            if scrolls {
                // more tabs than the width holds: they scroll, each at its own width, the current one kept in view
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) { tabs(pinned, fixed: true) }
                    }
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04),
                                                 .init(color: .black, location: 0.96), .init(color: .clear, location: 1)],
                                         startPoint: .leading, endPoint: .trailing))
                    .onChange(of: screen, initial: true) { _, s in
                        guard pinned.contains(s) else { return }
                        withAnimation(.snappy) { reader.scrollTo(s, anchor: .center) }
                    }
                }
            } else {
                tabs(pinned, fixed: false)
            }
            // Plus, or the screen opened from it: a tap opens the other screens again
            item(symbol: fromMore ? screen.symbol : "square.grid.2x2.fill", title: fromMore ? screen.short : "Plus", active: fromMore,
                 dot: !pinned.contains(.cameras) && !store.personAlerts.isEmpty && screen != .cameras, fixed: scrolls) {
                store.plusOpen = true
            }
        }
        .padding(6)
        .floating(pal, pal.surface, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .sensoryFeedback(.selection, trigger: screen)
    }

    @ViewBuilder private func tabs(_ pinned: [Screen], fixed: Bool) -> some View {
        ForEach(pinned) { s in
            item(symbol: s.symbol, title: s.short, active: s == screen, dot: s == .cameras && !store.personAlerts.isEmpty, fixed: fixed) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { screen = s }
            }
            .id(s)
        }
    }

    /// `fixed`: in a bar that scrolls, an icon has its own width instead of a share of the bar's.
    private func item(symbol: String, title: String, active a: Bool, dot: Bool, fixed: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                if a { Text(title).font(.m(14, .bold)).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(a ? pal.onAccent : pal.text2)
            .padding(.horizontal, a ? 16 : 0)
            .frame(width: !a && fixed ? 52 : nil)
            .frame(maxWidth: a || fixed ? nil : .infinity, minHeight: 46)
            .background { if a { Capsule().fill(pal.accent).matchedGeometryEffect(id: "pill", in: ns) } }
            .overlay(alignment: .topTrailing) { if dot { Circle().fill(pal.coral).frame(width: 8, height: 8).offset(x: -18, y: 8) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .accessibilityLabel(title)
    }
}
