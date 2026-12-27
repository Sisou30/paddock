import SwiftUI

struct CoversScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        Columns {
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
                ForEach(grp.covers) { CoverRow(cover: $0) }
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

struct CoverRow: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let cover: HomeConfig.Cover
    @State private var dragPos: Double?

    var body: some View {
        let e = store.e(cover.entity)
        let avail = e?.available ?? false
        let p = dragPos.map { Int($0) } ?? e?.int("current_position") ?? (e?.state == "open" ? 100 : 0)
        let status: String = {
            if !avail { return "Indisponible" }
            switch e?.state { case "opening": return "Ouverture…"; case "closing": return "Fermeture…"; default: break }
            return p >= 100 ? "Ouvert" : p <= 0 ? "Fermé" : "Entrouvert"
        }()
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(cover.name).font(.m(16, .bold)).foregroundStyle(pal.text)
                    // the position beside the state: on its own it had no room left and broke in two
                    Text(avail ? "\(status) · \(p) %" : status).font(.m(13, .medium)).foregroundStyle(avail ? pal.text2 : pal.coralText).tnum()
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                AutoBadge(entity: cover.entity)
                Spacer(minLength: 0)
                SquareButton(symbol: "chevron.up", size: 42) { store.cover([cover.entity], "up") }
                SquareButton(symbol: "stop.fill", size: 42) { store.cover([cover.entity], "stop") }
                SquareButton(symbol: "chevron.down", size: 42) { store.cover([cover.entity], "down") }
            }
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
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .opacity(avail ? 1 : 0.6)
    }
}
