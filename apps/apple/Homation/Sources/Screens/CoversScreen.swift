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

/// One shutter: its window, its state, up / stop / down, and a bar to slide to a position. `half`: one of two in a row,
/// the buttons go under the name.
struct CoverTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let cover: HomeConfig.Cover
    let half: Bool
    @State private var dragPos: Double?

    var body: some View {
        let e = store.e(cover.entity)
        let avail = e?.available ?? false
        let p = dragPos.map { Int($0) } ?? e?.int("current_position") ?? (e?.state == "open" ? 100 : 0)
        let status: String = {
            if !avail { return "Indisponible" }
            switch e?.state { case "opening": return "Ouverture…"; case "closing": return "Fermeture…"; default: break }
            return p >= 100 ? "Ouvert" : p <= 0 ? "Fermé" : "Ouvert à \(p) %"
        }()
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ShutterIcon(open: avail ? Double(p) / 100 : 0)
                VStack(alignment: .leading, spacing: 1) {
                    Text(cover.name).font(.m(16, .bold)).foregroundStyle(pal.text)
                    Text(status).font(.m(13, .medium)).foregroundStyle(avail ? pal.text2 : pal.coralText).tnum()
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                AutoBadge(entity: cover.entity)
                if !half { HStack(spacing: 8) { buttons } }
            }
            .frame(minHeight: 42)
            if half { HStack(spacing: 6) { buttons } }
            GeometryReader { g in
                Bar(value: Double(p) / 100)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in dragPos = max(0, min(100, (Double(v.location.x / g.size.width) * 100).rounded())) }
                        .onEnded { _ in
                            if let d = dragPos { store.coverPosition(cover.entity, Int(d)) }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { dragPos = nil }
                        })
            }
            .frame(height: 18)
        }
        .padding(.horizontal, half ? 12 : 14).padding(.top, 14).padding(.bottom, 6)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .opacity(avail ? 1 : 0.6)
    }

    @ViewBuilder private var buttons: some View {
        button("chevron.up", "Ouvrir", "up")
        button("stop.fill", "Arrêter", "stop")
        button("chevron.down", "Fermer", "down")
    }

    private func button(_ symbol: String, _ label: String, _ action: String) -> some View {
        Button { store.cover([cover.entity], action) } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: half ? nil : 42, height: 42).frame(maxWidth: half ? .infinity : nil)
                .background(pal.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .accessibilityLabel("\(label) \(cover.name)")
    }
}

/// A window with its shutter let down as far as the real one: seen before it is read.
private struct ShutterIcon: View {
    @Environment(\.pal) private var pal
    /// 0 closed … 1 open
    let open: Double
    private let size = CGSize(width: 36, height: 42)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack(alignment: .top) {
            // closed: nothing of the light at the corners
            pal.accent.opacity(open > 0 ? 0.85 : 0)
            // the frame of the panes
            Rectangle().fill(.black.opacity(0.2)).frame(width: 2)
            Rectangle().fill(.black.opacity(0.2)).frame(height: 2).offset(y: size.height / 2 - 1)
            // the slats, sliding up out of the window
            VStack(spacing: 2) { ForEach(0..<6, id: \.self) { _ in Rectangle().fill(pal.isDark ? Color(hex: 0x6B625A) : Color(hex: 0xB9AFA3)) } }
                .padding(.bottom, 2)
                .background(pal.isDark ? Color(hex: 0x463F38) : Color(hex: 0x988D81))
                .frame(height: size.height)
                .offset(y: -size.height * min(1, max(0, open)))
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .animation(.easeOut(duration: 0.3), value: open)
        .accessibilityHidden(true)
    }
}
