import SwiftUI

/// Paddock sur Mac : barre latérale, thème clair / sombre du système ; la sonnette s'ouvre quand on sonne.
@main
struct PaddockMacApp: App {
    @State private var store = DeskStore()

    var body: some Scene {
        WindowGroup("Paddock") {
            MacRoot()
                .id(store.configVersion)
                .environment(store)
                .frame(minWidth: 900, minHeight: 600)
                .onAppear {
                    #if DEBUG
                    if let out = UserDefaults.standard.string(forKey: "snapshots") { Snapshots.render(to: out, store: store); return }
                    #endif
                    if store.isConfigured { store.start() }
                }
        }
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(after: .appSettings) {
                Button("Se déconnecter de Home Assistant") { store.signOut() }
            }
        }
    }
}

struct MacRoot: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @AppStorage("mac.section") private var section: DeskSection = .home

    var body: some View {
        @Bindable var store = store
        let pal: Palette = scheme == .dark ? .dark : .light
        Group {
            if store.isConfigured {
                NavigationSplitView {
                    List(DeskSection.allCases, selection: Binding(get: { section }, set: { if let s = $0 { section = s } })) { s in
                        Label(s.title, systemImage: s.icon).font(.m(14, .semibold)).tag(s)
                    }
                    .navigationSplitViewColumnWidth(min: 180, ideal: 200)
                } detail: {
                    section.screen
                        .background(pal.bg)
                        .navigationTitle(section.title)
                }
            } else {
                LoginDesk(deviceName: "Paddock Mac")
            }
        }
        .environment(\.pal, pal)
        .sheet(item: Binding(get: { store.liveCamera.map(CamID.init) }, set: { store.liveCamera = $0?.id })) { c in
            CameraLiveDesk(camera: c.id).environment(store).environment(\.pal, pal).frame(minWidth: 960, minHeight: 560)
        }
    }
}

struct CamID: Identifiable { let id: String }
