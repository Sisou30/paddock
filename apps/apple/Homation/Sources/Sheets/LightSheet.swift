import SwiftUI

/// Réglages d'une lampe : intensité, blancs (température) et couleurs — pour les Hue notamment.
struct LightSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let light: HomeConfig.Light
    @State private var pct: Double = 0
    @State private var dragging = false
    @State private var custom: Color = .orange

    private let whites: [(String, Int)] = [("Bougie", 2200), ("Chaud", 2700), ("Neutre", 4000), ("Froid", 6500)]
    private let colors: [(String, [Int])] = [("Rouge", [255, 40, 30]), ("Orange", [255, 130, 20]), ("Jaune", [255, 214, 60]), ("Vert", [60, 220, 90]),
                                             ("Turquoise", [40, 220, 210]), ("Bleu", [40, 90, 255]), ("Violet", [150, 60, 255]), ("Rose", [255, 70, 170])]

    var body: some View {
        let e = store.e(light.entity)
        let modes = e?.strings("supported_color_modes") ?? []
        let hasColor = modes.contains { ["hs", "xy", "rgb", "rgbw", "rgbww"].contains($0) }
        let hasTemp = modes.contains("color_temp")
        let on = e?.isOn ?? false
        let cur = currentColor(e)
        VStack(spacing: 0) {
            SheetHeader(title: light.name, sub: !(e?.available ?? false) ? "Hors ligne" : on ? "Allumée · \(Int(pct.rounded())) %" : "Éteinte")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // intensité : grande barre à glisser, teintée de la couleur actuelle
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(pal.surface)
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(LinearGradient(colors: [cur.opacity(0.55), cur], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(52, g.size.width * CGFloat(on ? pct : 0) / 100))
                            HStack {
                                Image(systemName: on ? "sun.max.fill" : "sun.min").font(.system(size: 22, weight: .semibold))
                                Spacer()
                                Text(on ? "\(Int(pct.rounded())) %" : "Éteinte").font(.m(22, .bold)).tnum()
                            }
                            .foregroundStyle(on ? Color(hex: 0x1C1916) : pal.text).padding(.horizontal, 20)
                        }
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { v in dragging = true; pct = max(1, min(100, Double(v.location.x / g.size.width) * 100)) }
                            .onEnded { _ in store.setLight(light.entity, pct: pct); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { dragging = false } })
                    }
                    .frame(height: 76)

                    Button { store.toggleLight(light.entity) } label: {
                        Label(on ? "Éteindre" : "Allumer", systemImage: "power").font(.m(16, .bold)).foregroundStyle(pal.text)
                            .frame(maxWidth: .infinity).frame(height: 50).background(pal.surface, in: Capsule())
                    }.buttonStyle(PressStyle(scale: 0.98))

                    if hasTemp {
                        Text("Blancs").font(.m(15, .bold)).foregroundStyle(pal.text2)
                        HStack(spacing: 8) {
                            ForEach(whites, id: \.1) { w in
                                let a = e?.string("color_mode") == "color_temp" && abs((e?.int("color_temp_kelvin") ?? 0) - w.1) < 250
                                Button { store.setLight(light.entity, kelvin: w.1) } label: {
                                    VStack(spacing: 6) {
                                        Circle().fill(kelvinColor(w.1)).frame(width: 34, height: 34)
                                            .overlay(Circle().stroke(a ? pal.accent : .clear, lineWidth: 3).padding(-4))
                                        Text(w.0).font(.m(12, .bold)).foregroundStyle(pal.text2)
                                    }.frame(maxWidth: .infinity).padding(.vertical, 10).background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                }.buttonStyle(PressStyle())
                            }
                        }
                    }

                    if hasColor {
                        Text("Couleurs").font(.m(15, .bold)).foregroundStyle(pal.text2)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
                            ForEach(colors, id: \.0) { c in
                                Button { store.setLight(light.entity, rgb: c.1) } label: {
                                    VStack(spacing: 6) {
                                        Circle().fill(Color(.sRGB, red: Double(c.1[0]) / 255, green: Double(c.1[1]) / 255, blue: Double(c.1[2]) / 255)).frame(width: 46, height: 46)
                                            .overlay(Circle().stroke(isCurrent(e, c.1) ? pal.text : .clear, lineWidth: 3).padding(-4))
                                        Text(c.0).font(.m(11, .bold)).foregroundStyle(pal.text2)
                                    }
                                }.buttonStyle(PressStyle(scale: 0.9))
                            }
                        }
                        HStack {
                            Text("Autre couleur").font(.m(15, .bold)).foregroundStyle(pal.text)
                            Spacer()
                            ColorPicker("", selection: $custom, supportsOpacity: false).labelsHidden()
                        }
                        .padding(14).background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onChange(of: custom) { _, c in
                            let u = UIColor(c); var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                            u.getRed(&r, green: &g, blue: &b, alpha: &a)
                            store.setLight(light.entity, rgb: [r, g, b].map { Int(max(0, min(1, $0)) * 255) })
                        }
                    }
                    if !hasColor && !hasTemp {
                        Text("Cette lampe ne règle que l'intensité.").font(.m(13, .medium)).foregroundStyle(pal.text3)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .onAppear { pct = brightness(e) }
        .onChange(of: e?.double("brightness")) { _, _ in if !dragging { pct = brightness(store.e(light.entity)) } }
    }

    private func brightness(_ e: HAEntity?) -> Double { (e?.double("brightness")).map { $0 / 255 * 100 } ?? (e?.isOn == true ? 100 : 0) }

    private func currentColor(_ e: HAEntity?) -> Color {
        if let rgb = e?.attributes["rgb_color"] as? [NSNumber], rgb.count == 3 {
            return Color(.sRGB, red: rgb[0].doubleValue / 255, green: rgb[1].doubleValue / 255, blue: rgb[2].doubleValue / 255)
        }
        return pal.accent
    }

    private func isCurrent(_ e: HAEntity?, _ c: [Int]) -> Bool {
        guard let rgb = e?.attributes["rgb_color"] as? [NSNumber], rgb.count == 3 else { return false }
        return zip(rgb.map(\.intValue), c).allSatisfy { abs($0 - $1) < 30 }
    }

    /// teinte approximative d'un blanc (K) pour l'aperçu
    private func kelvinColor(_ k: Int) -> Color {
        switch k {
        case ..<2500: Color(hex: 0xFFB45A)
        case ..<3200: Color(hex: 0xFFD08A)
        case ..<5000: Color(hex: 0xFFF1DC)
        default: Color(hex: 0xDDE8FF)
        }
    }
}
