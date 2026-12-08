import SwiftUI

struct LightsScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(HomeConfig.lightRooms, id: \.self) { room in
                let ls = HomeConfig.lights.filter { $0.room == room }
                let n = ls.filter { store.isOn($0.entity) }.count
                SectionHeader(title: room) {
                    Text(n == 0 ? "Tout éteint" : Fmt.plural(n, "allumée", "allumées")).font(.m(13, .semibold)).foregroundStyle(n == 0 ? pal.text3 : pal.accentText)
                }
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(ls) { LightTile(light: $0) }
                }
            }
            SectionHeader(title: "Ambiances")
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(HomeConfig.scenes, id: \.entity) { s in
                    Button { store.call("scene", "turn_on", ["entity_id": s.entity]) } label: {
                        VStack(alignment: .leading, spacing: 18) {
                            IconCircle(symbol: s.icon, size: 44)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.name).font(.m(17, .bold)).foregroundStyle(pal.text)
                                Text("Ambiance").font(.m(13, .medium)).foregroundStyle(pal.text2)
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }.buttonStyle(PressStyle())
                }
            }
            let on = HomeConfig.lights.filter { store.isOn($0.entity) }.count
            Button { store.allLightsOff() } label: {
                HStack(spacing: 14) {
                    IconCircle(symbol: "power", size: 44)
                    Text("Tout éteindre").font(.m(16, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Text(on == 0 ? "Tout est éteint" : Fmt.plural(on, "allumée", "allumées")).font(.m(13, .semibold)).foregroundStyle(pal.text2)
                }
                .padding(12).background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }.buttonStyle(PressStyle(scale: 0.98)).padding(.top, 4)
        }
    }
}

/// Tuile lumière : toucher = allumer/éteindre, glisser horizontalement = luminosité.
struct LightTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let light: HomeConfig.Light
    @State private var dragPct: Double?
    @State private var showSheet = false

    var body: some View {
        let e = store.e(light.entity)
        let avail = e?.available ?? false
        let on = avail && (e?.isOn ?? false)
        let modes = e?.strings("supported_color_modes") ?? []
        let dimmable = modes.isEmpty ? e?.double("brightness") != nil : modes != ["onoff"]
        let pct = dragPct ?? ((e?.double("brightness")).map { $0 / 255 * 100 } ?? (on ? 100 : 0))
        GeometryReader { g in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(on ? pal.on : avail ? pal.surface : pal.surfaceOff)
                if on && dimmable {
                    Rectangle().fill(pal.onFill).frame(width: g.size.width * pct / 100)
                }
                VStack(alignment: .leading) {
                    HStack(alignment: .top) {
                        IconCircle(symbol: light.icon, size: 44, bg: on ? pal.accent : pal.iconOff, fg: on ? pal.onAccent : avail ? pal.text2 : pal.text3)
                        Spacer()
                        if on && dimmable { Text("\(Int(pct.rounded())) %").font(.m(22, .regular)).foregroundStyle(pal.accentText).tnum() }
                        // pastille de la couleur actuelle (lampes couleur : appui long pour la changer)
                        if on, let rgb = e?.attributes["rgb_color"] as? [NSNumber], rgb.count == 3,
                           modes.contains(where: { ["hs", "xy", "rgb", "rgbw", "rgbww"].contains($0) }) {
                            Circle().fill(Color(.sRGB, red: rgb[0].doubleValue / 255, green: rgb[1].doubleValue / 255, blue: rgb[2].doubleValue / 255))
                                .frame(width: 14, height: 14).overlay(Circle().stroke(pal.text.opacity(0.4), lineWidth: 1)).padding(.top, 8)
                        }
                    }
                    Spacer()
                    Text(light.name).font(.m(15, .bold)).foregroundStyle(avail ? pal.text : pal.text3).lineLimit(1)
                    Text(!avail ? "Hors ligne" : on ? "Allumée" : "Éteinte").font(.m(13, .medium))
                        .foregroundStyle(!avail ? pal.coralText : on ? pal.onSub : pal.text2)
                }
                .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { if avail { store.toggleLight(light.entity) } }
            .onLongPressGesture(minimumDuration: 0.35) { if avail { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); showSheet = true } }
            .simultaneousGesture(DragGesture(minimumDistance: 12)
                .onChanged { v in
                    guard avail, dimmable, abs(v.translation.width) > abs(v.translation.height) else { return }
                    dragPct = max(1, min(100, v.location.x / g.size.width * 100))
                }
                .onEnded { _ in
                    if let p = dragPct { store.setBrightness(light.entity, pct: p) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { dragPct = nil }
                })
        }
        .frame(height: 124)
        .overlay(alignment: .topLeading) { AutoBadge(entity: light.entity).padding(.top, 19).padding(.leading, 12 + 44 + 8) }
        .animation(.easeOut(duration: 0.2), value: on)
        .sheet(isPresented: $showSheet) {
            LightSheet(light: light).environment(\.pal, pal).environment(store)
                .presentationDetents([.medium, .large]).presentationBackground(pal.bg).presentationCornerRadius(32)
        }
    }
}
