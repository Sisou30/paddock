import SwiftUI

/// Paddock sur Apple TV : onglets en haut, télécommande Siri ; la sonnette s'ouvre en plein écran quand on sonne.
@main
struct PaddockTVApp: App {
    @State private var store = DeskStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            TVRoot()
                .id(store.configVersion)
                .environment(store)
                .environment(\.pal, .dark)
                .preferredColorScheme(.dark)
                .onAppear { if store.isConfigured { store.start() } }
                .onChange(of: phase) { _, p in if p == .active, store.isConfigured, store.conn != .connected { store.start() } }
        }
    }
}

struct TVRoot: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @AppStorage("tv.tab") private var tab = DeskSection.home.rawValue

    var body: some View {
        @Bindable var store = store
        Group {
            if store.isConfigured {
                TabView(selection: $tab) {
                    ForEach(DeskSection.allCases) { s in
                        s.screen.tabItem { Label(s.title, systemImage: s.icon) }.tag(s.rawValue)
                    }
                    TVSettings().tabItem { Label("Réglages", systemImage: "gearshape.fill") }.tag("settings")
                }
            } else {
                LoginDesk(deviceName: "Paddock TV")
            }
        }
        .background(pal.bg.ignoresSafeArea())
        .fullScreenCover(item: Binding(get: { store.liveCamera.map(CamID.init) }, set: { store.liveCamera = $0?.id })) { c in
            CameraLiveDesk(camera: c.id).environment(store).environment(\.pal, pal)
        }
    }
}

struct CamID: Identifiable { let id: String }

struct TVSettings: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    var body: some View {
        DeskPage {
            Text("Réglages").font(.m(m.title, .bold)).foregroundStyle(pal.text)
            Text("Home Assistant : \(store.serverURL)").font(.m(m.body, .semibold)).foregroundStyle(pal.text2)
            Text("État : \(store.conn.label)").font(.m(m.body, .semibold)).foregroundStyle(pal.text2)
            Pill(icon: "rectangle.portrait.and.arrow.right", title: "Se déconnecter") { store.signOut() }
        }
    }
}
