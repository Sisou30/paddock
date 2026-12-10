import SwiftUI

/// La couleur du jour d'un tarif (Tempo…), comme sur la tablette (`RateWidget`, règles dans `packages/core/src/domain/rate.ts`).
@MainActor enum RateDays {
    typealias Colour = PaddockConfig.Energy.Rate.Colour

    /// La couleur dont le capteur donne l'état (majuscules et espaces ne comptent pas).
    static func colour(_ cfg: PaddockConfig.Energy.Rate, _ state: String?) -> Colour? {
        guard let w = state?.trimmingCharacters(in: .whitespaces).lowercased(), !w.isEmpty else { return nil }
        return cfg.colours.first { $0.state.trimmingCharacters(in: .whitespaces).lowercased() == w }
    }
    static func today(_ cfg: PaddockConfig.Energy.Rate, _ store: HomeStore) -> Colour? {
        colour(cfg, store.e(cfg.today).flatMap { $0.available ? $0.state : nil })
    }
    static func tomorrow(_ cfg: PaddockConfig.Energy.Rate, _ store: HomeStore) -> Colour? {
        cfg.tomorrow.flatMap { colour(cfg, store.e($0).flatMap { $0.available ? $0.state : nil }) }
    }
    /// Les alertes demandées par les couleurs : le jour même (`day`), la veille (`eve`), ou les deux.
    static func alerts(_ store: HomeStore) -> [(day: String, colour: Colour)] {
        guard let cfg = HomeConfig.rate else { return [] }
        var out: [(String, Colour)] = []
        if let t = today(cfg, store), t.alert == "day" || t.alert == "both" { out.append(("Aujourd'hui", t)) }
        if let t = tomorrow(cfg, store), t.alert == "eve" || t.alert == "both" { out.append(("Demain", t)) }
        return out
    }
    static func tone(_ t: String) -> Color {
        switch t { case "blue": Color(hex: 0x4A8FE7); case "white": Color(hex: 0xEDEDED); case "red": Color(hex: 0xE5484D); case "green": Color(hex: 0x46A758); case "yellow": Color(hex: 0xF5C04A); default: Color.gray.opacity(0.4) }
    }
}

struct RateCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        if let cfg = HomeConfig.rate {
            Card(padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(cfg.name).font(.m(16, .bold)).foregroundStyle(pal.text)
                    HStack(spacing: 10) {
                        day("Aujourd'hui", RateDays.today(cfg, store))
                        if cfg.tomorrow != nil { day("Demain", RateDays.tomorrow(cfg, store)) }
                    }
                    let left = cfg.colours.compactMap { c in c.left.flatMap { store.num($0) }.map { (c, Int($0.rounded())) } }
                    if !left.isEmpty {
                        FlowLayout {
                            ForEach(Array(left.enumerated()), id: \.offset) { _, l in
                                HStack(spacing: 6) {
                                    Circle().fill(RateDays.tone(l.0.tone)).frame(width: 10, height: 10)
                                    Text("\(l.0.name) · \(l.1) j").font(.m(13, .semibold)).foregroundStyle(pal.text2)
                                }
                                .padding(.horizontal, 10).frame(height: 30).background(pal.control, in: Capsule())
                            }
                        }
                    }
                }
            }
        }
    }

    private func day(_ caption: String, _ c: RateDays.Colour?) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(c.map { RateDays.tone($0.tone) } ?? pal.control).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(caption).font(.m(12, .semibold)).foregroundStyle(pal.text3)
                Text(c?.name ?? "À venir").font(.m(15, .bold)).foregroundStyle(pal.text).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10).frame(maxWidth: .infinity).background(pal.sunk, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
