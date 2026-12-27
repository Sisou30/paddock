import SwiftUI

/// Jetons de couleur du design system Homation (maquette « Homation Mobile »).
/// Noms identiques aux variables CSS `--hm-*` de la maquette.
struct Palette {
    var page, bg, sunk, seg, surface, surfaceOff, iconOff, control, controlPress, track, bar, line, stripe: Color
    var text, text2, text3, tickOff, tickOn: Color
    var accent, accentText, onSub, on, onFill, on2: Color
    var summary, summaryMeta, summaryText: Color
    var coral, coralText, alert, alertSub, gateMoving: Color
    var green, greenText, avatar, done, doneSub: Color
    var blue, blueText, pool, poolLabel, poolText, poolDeg, coverBar: Color
    /// encre posée sur l'accent jaune (identique dans les deux thèmes)
    var onAccent: Color = Color(hex: 0x2A2008)
    var isDark: Bool
    /// See-through surfaces over a backdrop (the iPhone app's Liquid Glass look).
    var glass = false

    static let dark = Palette(
        page: Color(hex: 0x0B0A08), bg: Color(hex: 0x1C1916), sunk: Color(hex: 0x100E0C), seg: Color(hex: 0x171512),
        surface: Color(hex: 0x26221E), surfaceOff: Color(hex: 0x211E1A), iconOff: Color(hex: 0x2A2622),
        control: Color(hex: 0x332E29), controlPress: Color(hex: 0x403A34), track: Color(hex: 0x45403A), bar: Color(hex: 0x3A342E),
        line: Color(hex: 0x2E2924), stripe: Color(hex: 0x2B2723),
        text: Color(hex: 0xF4EFE8), text2: Color(hex: 0xB8AFA4), text3: Color(hex: 0x8C8379), tickOff: Color(hex: 0x6B635A), tickOn: Color(hex: 0x9A7E3A),
        accent: Color(hex: 0xF5C451), accentText: Color(hex: 0xF5C451), onSub: Color(hex: 0xE6D3A8), on: Color(hex: 0x30291C), onFill: Color(hex: 0x4A3D22), on2: Color(hex: 0x3A301E),
        summary: Color(hex: 0x33291B), summaryMeta: Color(hex: 0xB8A98F), summaryText: Color(hex: 0xF8F0E2),
        coral: Color(hex: 0xF07A4A), coralText: Color(hex: 0xF07A4A), alert: Color(hex: 0x3A2219), alertSub: Color(hex: 0xECC9BA), gateMoving: Color(hex: 0x3D261C),
        green: Color(hex: 0x7FD1AE), greenText: Color(hex: 0x7FD1AE), avatar: Color(hex: 0x2C3A33), done: Color(hex: 0x22302A), doneSub: Color(hex: 0x9FDCC0),
        blue: Color(hex: 0x8EC5F0), blueText: Color(hex: 0x8EC5F0), pool: Color(hex: 0x1A2329), poolLabel: Color(hex: 0xB9D3E4), poolText: Color(hex: 0xE3F1FB), poolDeg: Color(hex: 0x8FB3C9),
        coverBar: Color(hex: 0xD9D1C6), isDark: true)

    static let light = Palette(
        page: Color(hex: 0xD6D1C9), bg: Color(hex: 0xEFEBE5), sunk: Color(hex: 0xE5E0D8), seg: Color(hex: 0xE9E4DD),
        surface: Color(hex: 0xFBF9F6), surfaceOff: Color(hex: 0xF3F0EC), iconOff: Color(hex: 0xEBE6E0),
        control: Color(hex: 0xECE7E0), controlPress: Color(hex: 0xDDD6CD), track: Color(hex: 0xD6CFC5), bar: Color(hex: 0xE3DDD5),
        line: Color(hex: 0xD8D1C7), stripe: Color(hex: 0xF3EFE9),
        text: Color(hex: 0x1F1B17), text2: Color(hex: 0x6B6259), text3: Color(hex: 0x7D7368), tickOff: Color(hex: 0xB3AA9F), tickOn: Color(hex: 0xD9AD4A),
        accent: Color(hex: 0xF5C451), accentText: Color(hex: 0x8A5D00), onSub: Color(hex: 0x7A5A10), on: Color(hex: 0xFCF1D6), onFill: Color(hex: 0xF7DF9E), on2: Color(hex: 0xF6E7C4),
        summary: Color(hex: 0xFAEFD5), summaryMeta: Color(hex: 0x8A7A5C), summaryText: Color(hex: 0x2A2218),
        coral: Color(hex: 0xF07A4A), coralText: Color(hex: 0xB8461C), alert: Color(hex: 0xFBE3D8), alertSub: Color(hex: 0x7A3418), gateMoving: Color(hex: 0xFBE1D6),
        green: Color(hex: 0x7FD1AE), greenText: Color(hex: 0x1F7A52), avatar: Color(hex: 0xD5EFE2), done: Color(hex: 0xDCF2E7), doneSub: Color(hex: 0x1F7A52),
        blue: Color(hex: 0x8EC5F0), blueText: Color(hex: 0x2A6F9E), pool: Color(hex: 0xDCEBF5), poolLabel: Color(hex: 0x2A5574), poolText: Color(hex: 0x12324A), poolDeg: Color(hex: 0x4F7A96),
        coverBar: Color(hex: 0x6B6259), isDark: false)
}

extension Palette {
    /// Carte du chauffage pendant qu'il chauffe (coûteux) : fond chaud et contour, comme sur la tablette.
    var heat: Color { glass ? coral.opacity(isDark ? 0.3 : 0.26) : isDark ? Color(hex: 0x4A2416) : Color(hex: 0xFDE0CF) }
    var heatLine: Color { isDark ? Color(hex: 0x8C3E1F) : Color(hex: 0xF2A27F) }
    /// Lignes d'un graphique à ne pas confondre avec les autres couleurs (`--pd-brick`, `--pd-caramel` sur la tablette).
    var brick: Color { isDark ? Color(hex: 0xC0503F) : Color(hex: 0xA83A2B) }
    var caramel: Color { isDark ? Color(hex: 0xD69A5C) : Color(hex: 0xA8662A) }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette.dark }
extension EnvironmentValues {
    var pal: Palette { get { self[PaletteKey.self] } set { self[PaletteKey.self] = newValue } }
}

enum ThemeChoice: String, CaseIterable, Identifiable {
    case dark, light, auto
    var id: String { rawValue }
    var label: String { switch self { case .dark: "Sombre"; case .light: "Clair"; case .auto: "Automatique" } }
    /// « auto » : clair de 7 h à 19 h, comme la maquette
    func resolved(at date: Date = .now) -> Palette {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .auto:
            let h = Calendar.current.component(.hour, from: date)
            return (7..<19).contains(h) ? .light : .dark
        }
    }
}
