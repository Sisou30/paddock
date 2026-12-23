import SwiftUI

@main
struct HomationApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = HomeStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .id(store.configVersion)   // new settings of the home: every screen is drawn again
                .environment(store)
                .onAppear {
                    store.launch()
                    // notification (sonnette…) : onglet Caméras, puis le direct de la caméra en plein écran
                    AppDelegate.openCamera = { cam in
                        guard HomeConfig.cameras.contains(where: { $0.id == cam }) else { return }   // only a camera of this home
                        UserDefaults.standard.set(Screen.cameras.rawValue, forKey: "screen")
                        UserDefaults.standard.set("live", forKey: "camTab")
                        store.liveCamera = cam
                    }
                    AppDelegate.openEvent = { cam, sent in
                        guard HomeConfig.cameras.contains(where: { $0.id == cam }) else { return }
                        // without a folder of events there is nothing to look for: the live view, as before
                        guard !HomeConfig.eventsRoot.isEmpty else { AppDelegate.openCamera?(cam); return }
                        UserDefaults.standard.set(Screen.cameras.rawValue, forKey: "screen")
                        UserDefaults.standard.set("events", forKey: "camTab")
                        let request = EventRequest(camera: cam, sent: sent)
                        guard store.liveCamera != nil else { store.eventRequest = request; return }
                        // a live view is up: it goes first, a sheet asked at the same moment would be lost
                        store.liveCamera = nil
                        Task { @MainActor in try? await Task.sleep(for: .milliseconds(450)); store.eventRequest = request }
                    }
                    AppDelegate.flushPending()
                    if let t = UserDefaults.standard.string(forKey: "push.token") { Task { await AppDelegate.register(t) } }
                }
                // paddock://camera/<entité> (widget Sonnette) : même chemin qu'une notification
                .onOpenURL { url in
                    guard url.scheme == "paddock", url.host == "camera", let cam = url.pathComponents.dropFirst().first else { return }
                    if let open = AppDelegate.openCamera { open(cam) }
                }
                .onChange(of: phase) { _, p in if p == .active { store.resume() } }
        }
    }
}
