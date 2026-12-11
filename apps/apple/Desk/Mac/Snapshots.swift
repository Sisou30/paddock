#if DEBUG
import SwiftUI
import AppKit

/// Captures des écrans sans fenêtre ni Home Assistant (vérification de mise en page) :
/// `Paddock.app/Contents/MacOS/Paddock -snapshots /dossier` écrit un PNG par écran, au format Mac et au format TV.
@MainActor
enum Snapshots {
    static func render(to dir: String, store: DeskStore) {
        store.entities = fakeStates()
        store.hasToken = true
        let sizes: [(String, Metrics, CGSize)] = [("mac", .mac, CGSize(width: 1080, height: 760)), ("tv", .tv, CGSize(width: 1920, height: 1080))]
        for (kind, metrics, size) in sizes {
            for theme in [("dark", Palette.dark), ("light", Palette.light)] where kind == "mac" || theme.0 == "dark" {
                for s in DeskSection.allCases {
                    let view = s.screen
                        .environment(store).environment(\.pal, theme.1).environment(\.metrics, metrics).environment(\.snapshotting, true)
                        .frame(width: size.width, height: size.height, alignment: .top)
                        .background(theme.1.bg)
                    write(view, "\(dir)/\(kind)-\(theme.0)-\(s.rawValue).png")
                }
            }
        }
        let login = LoginDesk(deviceName: "Paddock TV").environment(store).environment(\.pal, Palette.dark).environment(\.metrics, Metrics.tv)
            .frame(width: 1920, height: 1080)
        write(login, "\(dir)/tv-dark-login.png")
        NSApp.terminate(nil)
    }

    private static func write(_ v: some View, _ path: String) {
        let r = ImageRenderer(content: v)
        r.scale = 1
        guard let img = r.cgImage else { print("échec", path); return }
        let rep = NSBitmapImageRep(cgImage: img)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        print("ok", path)
    }

    private static func fakeStates() -> [String: HAEntity] {
        var d: [String: HAEntity] = [:]
        func put(_ id: String, _ s: String, _ a: [String: Any] = [:]) { d[id] = HAEntity(id: id, state: s, attributes: a) }
        put(HomeConfig.tempOut, "11.4"); put(HomeConfig.tempIn, "20.8"); put(HomeConfig.tempBureau, "19.6")
        put(HomeConfig.gateStateEntity, "closed"); put(HomeConfig.cinema, "off"); put(HomeConfig.amp, "on")
        put(HomeConfig.securityMain, "Away"); put(HomeConfig.defaultSpeaker, "playing", ["media_title": "Titre en cours"])
        for (i, l) in HomeConfig.lights.enumerated() { put(l.entity, i % 3 == 0 ? "on" : "off", ["brightness": 180.0]) }
        for (i, c) in HomeConfig.allCovers.enumerated() { put(c.entity, i % 2 == 0 ? "closed" : "open", ["current_position": i % 2 == 0 ? 0 : 100]) }
        for c in HomeConfig.cameras { put(c.id, "idle"); put(c.person, c.id == HomeConfig.doorbellCamera ? "on" : "off") }
        return d
    }
}
#endif
