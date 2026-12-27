import SwiftUI
import AVFoundation

struct CamerasScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @AppStorage("camTab") private var camTab = "live"
    @AppStorage("evFilter") private var filter = "all"
    @State private var openEvent: CamEvent?
    /// Group touched on the screen, nil while none was: the screen opens on the default one each time.
    @State private var picked: String?
    @Environment(\.wide) private var wide
    private func cols(_ least: CGFloat) -> [GridItem] {
        wide ? [GridItem(.adaptive(minimum: least), spacing: 10)] : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            security
            Segmented(items: [("live", "Caméras", "video.fill"), ("events", "Événements", "photo.on.rectangle")], selection: $camTab)
            if !groups.isEmpty { groupBar }
            if camTab == "events" { events } else { grid }
        }
        .task(id: "\(camTab)|\(store.conn == .connected)") {
            if camTab == "events" && store.conn == .connected { await store.loadCamEvents() }
        }
        .sheet(item: $openEvent) { ev in
            EventPlayer(event: ev).environment(\.pal, pal).environment(store)
                .presentationDetents([.large]).sheetGround(pal)
        }
    }

    // MARK: surveillance

    private var security: some View {
        let mode = store.securityMode
        let cur = HomeStore.securityModes.first { $0.key == mode }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: cur?.symbol ?? "shield").foregroundStyle(color(mode))
                Text(cur.map { "Surveillance : \($0.label)" } ?? "Surveillance indisponible").font(.m(15, .bold)).foregroundStyle(pal.text)
                Spacer()
            }
            HStack(spacing: 4) {
                ForEach(HomeStore.securityModes, id: \.key) { m in
                    let a = m.key == mode
                    Button { store.setSecurity(m.key) } label: {
                        HStack(spacing: 6) { Image(systemName: m.symbol).font(.system(size: 12, weight: .bold)); Text(m.label).font(.m(14, .bold)) }
                            .foregroundStyle(a ? Color(hex: 0x1C1916) : pal.text2)
                            .frame(maxWidth: .infinity).frame(height: 40)
                            .background(a ? color(m.key) : .clear, in: Capsule())
                    }
                    .buttonStyle(PressStyle()).disabled(mode == nil)
                }
            }
            .padding(4).background(pal.seg, in: Capsule()).opacity(mode == nil ? 0.5 : 1)
        }
        .padding(14)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func color(_ mode: String?) -> Color {
        switch mode { case "Home": pal.green; case "Away": pal.coral; default: pal.text3 }
    }

    // MARK: groupes

    private var groups: [String] { CameraGroups.names(HomeConfig.cameras.map(\.group)) }
    private var group: String { CameraGroups.shown(groups, picked: picked, fallback: HomeConfig.defaultCameraGroup) }
    private var cameras: [HomeConfig.Camera] { group.isEmpty ? HomeConfig.cameras : HomeConfig.cameras.filter { $0.group == group } }

    private var groupBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach([""] + groups, id: \.self) { g in
                    let a = g == group
                    let count = g.isEmpty ? HomeConfig.cameras.count : HomeConfig.cameras.filter { $0.group == g }.count
                    Button { picked = g; filter = "all" } label: {
                        Text("\(g.isEmpty ? "Toutes" : g) · \(count)").font(.m(14, .bold)).foregroundStyle(a ? pal.onAccent : pal.text2)
                            .padding(.horizontal, 14).frame(height: 36).background(a ? pal.accent : pal.surface, in: Capsule())
                    }.buttonStyle(PressStyle())
                }
            }
        }.scrollIndicators(.hidden)
    }

    // MARK: grille

    private var grid: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            LazyVGrid(columns: cols(300), spacing: 10) {
                ForEach(cameras) { cam in
                    CameraTile(cam: cam, bucket: Int(ctx.date.timeIntervalSince1970 / 30))
                }
            }
        }
    }

    // MARK: événements

    private var events: some View {
        // a folder of recordings belongs to the group of its camera
        let shown = Set(cameras.map(\.id))
        let events = group.isEmpty ? store.camEvents : store.camEvents.filter { store.camera(ofFolder: $0.dir).map(shown.contains) ?? false }
        let dirs = Array(Set(events.map(\.dir))).sorted()
        // the camera filter is remembered: one of another group would leave the list empty
        let camera = groups.isEmpty || dirs.contains(filter) ? filter : "all"
        let list = events.filter { camera == "all" || $0.dir == camera }
        return VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    chip("all", "Toutes", selected: camera)
                    ForEach(dirs, id: \.self) { d in chip(d, CamEvent(dir: d, date: .now, end: .now, kind: "").cameraName, selected: camera) }
                    Button { Task { await store.loadCamEvents(force: true) } } label: {
                        Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .bold)).foregroundStyle(pal.text)
                            .frame(width: 36, height: 36).background(pal.surface, in: Circle())
                    }.buttonStyle(PressStyle())
                }
            }.scrollIndicators(.hidden)
            if list.isEmpty {
                Text(store.camEventsLoading ? "Chargement…" : "Aucun événement ces 7 derniers jours")
                    .font(.m(15, .medium)).foregroundStyle(pal.text2).frame(maxWidth: .infinity).padding(.vertical, 40)
            }
            LazyVGrid(columns: cols(220), spacing: 10) {
                ForEach(list) { ev in
                    Button { openEvent = ev } label: { EventTile(event: ev) }.buttonStyle(PressStyle())
                }
            }
        }
    }

    private func chip(_ key: String, _ label: String, selected: String) -> some View {
        let a = selected == key
        return Button { filter = key } label: {
            Text(label).font(.m(14, .bold)).foregroundStyle(a ? pal.onAccent : pal.text)
                .padding(.horizontal, 14).frame(height: 36).background(a ? pal.accent : pal.surface, in: Capsule())
        }.buttonStyle(PressStyle())
    }
}

/// Sélecteur segmenté de la maquette (fond `seg`, pastille jaune).
struct Segmented: View {
    @Environment(\.pal) private var pal
    let items: [(key: String, label: String, symbol: String?)]
    @Binding var selection: String
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.key) { it in
                let a = it.key == selection
                Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = it.key } } label: {
                    HStack(spacing: 6) {
                        if let s = it.symbol { Image(systemName: s).font(.system(size: 12, weight: .bold)) }
                        Text(it.label).font(.m(14, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(a ? pal.onAccent : pal.text2)
                    .frame(maxWidth: .infinity).frame(height: 40)
                    .background { if a { Capsule().fill(pal.accent).matchedGeometryEffect(id: "seg", in: ns) } }
                    .contentShape(Capsule())
                }.buttonStyle(PressStyle())
            }
        }
        .padding(4).background(pal.seg, in: Capsule())
    }
}

struct CameraTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let cam: HomeConfig.Camera
    let bucket: Int
    @State private var bad = false

    var body: some View {
        let e = store.e(cam.id)
        let avail = e?.available ?? false
        let person = store.isOn(cam.person)
        let url = store.imageURL(e?.string("entity_picture"))?.busting("\(bucket)-\(store.camRefresh)")
        Button { if avail { store.liveCamera = cam.id } } label: {
            // cadre 16:10 fixe : l'image remplit le cadre sans jamais le déformer ni le déborder
            Color(pal.sunk)
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay {
                    if avail && !bad {
                        RemoteImage(url: url) { ok in bad = !ok }
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: avail ? "video.slash" : "wifi.slash").font(.system(size: 20, weight: .semibold))
                            Text(avail ? "Pas d'image" : "Hors ligne").font(.m(12, .semibold))
                        }.foregroundStyle(pal.text3)
                    }
                }
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 6) {
                        Circle().fill(person ? pal.coral : avail && !bad ? pal.green : pal.text3).frame(width: 7, height: 7)
                        Text(cam.name).font(.m(13, .bold)).foregroundStyle(.white).lineLimit(1)
                        if person { Text("personne").font(.m(11, .bold)).foregroundStyle(pal.coral) }
                    }
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(8)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(person ? pal.coral : .clear, lineWidth: 2))
        }
        .buttonStyle(PressStyle())
        .onChange(of: url) { _, _ in bad = false }   // nouvelle image demandée : on réessaie même après un échec
    }
}

struct EventTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let event: CamEvent
    @State private var url: URL?
    @State private var frame: UIImage?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color(pal.sunk)
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay { if let frame { Image(uiImage: frame).resizable().aspectRatio(contentMode: .fill) } else { RemoteImage(url: url) } }
                .overlay(alignment: .topTrailing) {
                    if event.video != nil {
                        HStack(spacing: 4) { Image(systemName: "play.fill").font(.system(size: 9, weight: .bold)); Text("Vidéo").font(.m(11, .bold)) }
                            .foregroundStyle(.white).padding(.horizontal, 8).frame(height: 22).background(.black.opacity(0.5), in: Capsule()).padding(6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text("\(event.kindLabel) · \(event.cameraName)").font(.m(13, .bold)).foregroundStyle(pal.text).lineLimit(1)
                Text(when(event.date)).font(.m(12, .medium)).foregroundStyle(pal.text2)
            }.padding(.horizontal, 4)
        }
        .task {
            if let i = event.image { url = await store.resolveMedia(i) }
            else if let v = event.video, let u = await store.resolveMedia(v) { frame = await VideoThumb.image(u) }
        }
    }
    private func when(_ d: Date) -> String {
        Calendar.current.isDateInToday(d) ? "Aujourd'hui \(Fmt.time(d))"
            : Calendar.current.isDateInYesterday(d) ? "Hier \(Fmt.time(d))" : "\(Fmt.weekdayShort(d)) \(Fmt.time(d))"
    }
}

/// Première image d'une vidéo d'événement (miniature), gardée en mémoire.
enum VideoThumb {
    nonisolated(unsafe) private static let cache = NSCache<NSURL, UIImage>()
    static func image(_ url: URL) async -> UIImage? {
        if let c = cache.object(forKey: url as NSURL) { return c }
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 640, height: 400)
        guard let (cg, _) = try? await gen.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)) else { return nil }
        let img = UIImage(cgImage: cg)
        cache.setObject(img, forKey: url as NSURL)
        return img
    }
}
