import SwiftUI

struct CoversScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        // the tiles go by two inside a column: it takes a wider window to have two columns of them
        Columns(two: 720) {
            let all = HomeConfig.allCovers.map(\.entity)
            let openAll = all.filter { pos($0) > 0 }.count
            VStack(spacing: 12) {
                HStack {
                    Text("Toute la maison").font(.m(16, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Text("\(openAll) ouverts sur \(all.count)").font(.m(13, .semibold)).foregroundStyle(pal.text2)
                }
                HStack(spacing: 8) {
                    wide("chevron.up.2", "Tout ouvrir") { store.cover(all, "up") }
                    wide("chevron.down.2", "Tout fermer") { store.cover(all, "down") }
                }
            }
            .padding(14)
            .background(pal.sunk, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.bottom, 8)
            .fullWidth()
            ForEach(HomeConfig.coverGroups, id: \.name) { grp in
                let ids = grp.covers.map(\.entity)
                let open = ids.filter { pos($0) > 0 }.count
                VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: grp.name, sub: grp.covers.count == 1 ? nil : open == ids.count ? "Tous ouverts" : open == 0 ? "Tous fermés" : "\(open) sur \(ids.count) ouverts") {
                    if grp.covers.count > 1 {
                        HStack(spacing: 8) {
                            groupButton("chevron.up.2") { store.cover(ids, "up") }
                            groupButton("stop.fill") { store.cover(ids, "stop") }
                            groupButton("chevron.down.2") { store.cover(ids, "down") }
                        }
                    }
                }
                // two a row; the last of an odd number takes the whole width, so no hole is left
                let rows = stride(from: 0, to: grp.covers.count, by: 2).map { Array(grp.covers[$0..<min($0 + 2, grp.covers.count)]) }
                ForEach(rows, id: \.first?.id) { row in
                    HStack(spacing: 10) { ForEach(row) { CoverTile(cover: $0, half: row.count > 1) } }
                }
                }
            }
        }
    }

    private func pos(_ id: String) -> Int { store.e(id)?.int("current_position") ?? (store.e(id)?.state == "open" ? 100 : 0) }

    private func groupButton(_ s: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: s).font(.system(size: 13, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 42, height: 42).background(pal.surface, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9))
    }
    private func wide(_ s: String, _ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            HStack(spacing: 8) { Image(systemName: s).font(.system(size: 13, weight: .bold)); Text(t).font(.m(15, .bold)) }
                .foregroundStyle(pal.text).frame(maxWidth: .infinity).frame(height: 54)
                .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }.buttonStyle(PressStyle())
    }
}

/// One shutter. Rest a finger on it, then slide up to open or down to close: the figure follows in the corner and the
/// ground is the window, its light rising from the bottom as the shutter goes up. `half`: one of two in a row, the
/// buttons go under the name.
struct CoverTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let cover: HomeConfig.Cover
    let half: Bool
    @State private var dragPos: Double?
    /// where the shutter was when the finger took the tile; set while it holds it
    @State private var takenAt: Double?

    var body: some View {
        let e = store.e(cover.entity)
        let avail = e?.available ?? false
        let p = !avail ? 0 : dragPos.map { Int($0) } ?? e?.int("current_position") ?? (e?.state == "open" ? 100 : 0)
        let open = p > 0
        let status: String = {
            if !avail { return "Hors ligne" }
            if dragPos == nil {
                switch e?.state { case "opening": return "Ouverture…"; case "closing": return "Fermeture…"; default: break }
            }
            return p >= 100 ? "Ouvert" : p <= 0 ? "Fermé" : "Entrouvert"
        }()
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 6) {
                IconCircle(symbol: open ? "blinds.horizontal.open" : "blinds.horizontal.closed", size: 44,
                           bg: open ? pal.accent : pal.iconOff, fg: open ? pal.onAccent : avail ? pal.text2 : pal.text3)
                AutoBadge(entity: cover.entity).padding(.top, 7)
                // the figure takes what is left and shrinks: a fixed size pushed half a tile off the screen at 100 %
                Text(open || dragPos != nil ? "\(p) %" : "").font(.m(22, .regular)).foregroundStyle(pal.accentText).tnum()
                    .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .trailing)
            }
            if half {
                name(status, avail: avail, open: open)
                HStack(spacing: 6) { buttons }
            } else {
                HStack(spacing: 8) { name(status, avail: avail, open: open); Spacer(minLength: 0); buttons }
            }
        }
        .padding(12)
        .background { ShutterGround(open: Double(p) / 100, avail: avail, held: takenAt != nil) }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .holdAndSlide(enabled: avail) {
            takenAt = Double(p)
            dragPos = Double(p)
        } changed: { up in
            let to = ((takenAt ?? 0) + up * 100).rounded()
            // the ends are easy to reach: nobody aims for 2 %
            dragPos = to < 4 ? 0 : to > 96 ? 100 : to
        } ended: { slid in
            takenAt = nil
            guard slid, let d = dragPos else { dragPos = nil; return }
            store.coverPosition(cover.entity, Int(d))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if takenAt == nil { dragPos = nil } }
        }
        .scaleEffect(takenAt == nil ? 1 : 1.03)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: takenAt == nil)
        .zIndex(takenAt == nil ? 0 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(cover.name)
    }

    private func name(_ status: String, avail: Bool, open: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(cover.name).font(.m(15, .bold)).foregroundStyle(avail ? pal.text : pal.text3)
            Text(status).font(.m(13, .medium)).foregroundStyle(!avail ? pal.coralText : open ? pal.onSub : pal.text2)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        // the slide, for VoiceOver: up and down by ten
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { way in
            guard avail else { return }
            let now = store.e(cover.entity)?.int("current_position") ?? (open ? 100 : 0)
            store.coverPosition(cover.entity, max(0, min(100, now + (way == .increment ? 10 : -10))))
        }
    }

    @ViewBuilder private var buttons: some View {
        button("chevron.up", "Ouvrir", "up")
        button("stop.fill", "Arrêter", "stop")
        button("chevron.down", "Fermer", "down")
    }

    private func button(_ symbol: String, _ label: String, _ action: String) -> some View {
        Button { store.cover([cover.entity], action) } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: half ? nil : 46, height: 40).frame(maxWidth: half ? .infinity : nil)
                .background(pal.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(TapStyle())
        .accessibilityLabel("\(label) \(cover.name)")
    }
}

/// The ground of a shutter's tile: slats from the top down to where the shutter is, the light below.
private struct ShutterGround: View {
    @Environment(\.pal) private var pal
    /// 0 closed … 1 open
    let open: Double
    let avail: Bool
    /// under the finger: it follows at once
    let held: Bool

    var body: some View {
        GeometryReader { g in
            let light = g.size.height * min(1, max(0, open))
            ZStack(alignment: .bottom) {
                open > 0 ? pal.on : avail ? pal.surface : pal.surfaceOff
                Slats().stroke(pal.text.opacity(0.055), lineWidth: 1.5)
                    .frame(height: g.size.height).offset(y: -light)
                Rectangle().fill(pal.onFill).frame(height: light)
            }
        }
        .animation(held ? nil : .easeOut(duration: 0.3), value: open)
        .accessibilityHidden(true)
    }

    private struct Slats: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                for y in stride(from: r.maxY - 1, to: r.minY, by: -9) { p.move(to: CGPoint(x: r.minX, y: y)); p.addLine(to: CGPoint(x: r.maxX, y: y)) }
            }
        }
    }
}
