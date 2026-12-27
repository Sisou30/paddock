import SwiftUI

/// The Liquid Glass look (iOS 26 and later), chosen in the theme menu beside the app's own.
///
/// Glass is for what floats over the page: the header, the tab bar, the buttons over a camera. The cards stay content:
/// translucent colours over `Backdrop`, not glass on glass, which would be hard to read and heavy with dozens on screen.
enum LiquidGlass {
    /// `@AppStorage` key; a launch argument too (`-glass YES`).
    static let key = "glass"
    /// Until the person chooses: on for the iPad, off for the iPhone.
    static var standard: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    static var available: Bool { if #available(iOS 26, *) { true } else { false } }
}

extension Palette {
    /// The same palette with see-through surfaces, for the cards laid on `Backdrop`.
    var liquid: Palette {
        var p = self
        p.glass = true
        let ink: Color = isDark ? .white : Color(hex: 0x2A1E08)
        p.surface = isDark ? .white.opacity(0.085) : .white.opacity(0.64)
        p.surfaceOff = isDark ? .white.opacity(0.05) : .white.opacity(0.42)
        p.stripe = isDark ? .white.opacity(0.05) : .white.opacity(0.35)
        p.control = ink.opacity(isDark ? 0.12 : 0.065)
        p.controlPress = ink.opacity(isDark ? 0.2 : 0.12)
        p.iconOff = ink.opacity(isDark ? 0.08 : 0.05)
        p.track = ink.opacity(isDark ? 0.22 : 0.15)
        p.bar = ink.opacity(isDark ? 0.15 : 0.1)
        p.line = ink.opacity(0.12)
        p.sunk = isDark ? .black.opacity(0.28) : ink.opacity(0.06)
        p.seg = isDark ? .black.opacity(0.24) : ink.opacity(0.055)
        p.on = accent.opacity(isDark ? 0.17 : 0.3)
        p.onFill = accent.opacity(isDark ? 0.2 : 0.38)
        p.on2 = accent.opacity(isDark ? 0.2 : 0.34)
        p.summary = accent.opacity(isDark ? 0.14 : 0.26)
        p.alert = coral.opacity(isDark ? 0.24 : 0.2)
        p.gateMoving = coral.opacity(isDark ? 0.26 : 0.22)
        p.done = green.opacity(isDark ? 0.18 : 0.3)
        p.pool = blue.opacity(isDark ? 0.17 : 0.3)
        // the backdrop is brighter in places than the plain background: the faintest text gains a step
        p.text3 = isDark ? Color(hex: 0xA59C91) : Color(hex: 0x695F55)
        return p
    }
}

/// What the glass and the see-through cards let show: the warm colours of the brand, still.
struct Backdrop: View {
    let pal: Palette
    var body: some View {
        GeometryReader { g in
            let r = max(g.size.width, g.size.height)
            ZStack {
                pal.isDark ? Color(hex: 0x15110E) : Color(hex: 0xEDE6DB)
                glow(pal.accent, pal.isDark ? 0.34 : 0.55, at: .init(x: 0.05, y: 0.02), r * 0.55)
                glow(pal.coral, pal.isDark ? 0.30 : 0.34, at: .init(x: 1.05, y: 0.42), r * 0.5)
                glow(pal.blue, pal.isDark ? 0.20 : 0.42, at: .init(x: -0.05, y: 0.78), r * 0.48)
                glow(pal.accent, pal.isDark ? 0.18 : 0.38, at: .init(x: 0.95, y: 1.02), r * 0.42)
            }
        }
    }
    private func glow(_ c: Color, _ strength: Double, at p: UnitPoint, _ radius: CGFloat) -> some View {
        RadialGradient(colors: [c.opacity(strength), c.opacity(0)], center: p, startRadius: 0, endRadius: radius)
    }
}

extension View {
    /// The ground of something that floats: glass with the Liquid Glass look, else the plain colour given.
    @ViewBuilder func floating<S: Shape>(_ pal: Palette, _ plain: Color, in shape: S, tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26, *), pal.glass {
            glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background(plain, in: shape)
        }
    }

    /// The ground of a sheet. With glass, the page it covers shows through, blurred.
    @ViewBuilder func sheetGround(_ pal: Palette) -> some View {
        if pal.glass {
            presentationBackground { ZStack { Rectangle().fill(.ultraThinMaterial); Backdrop(pal: pal).opacity(0.6) } }
        } else {
            presentationBackground(pal.bg).presentationCornerRadius(32)
        }
    }

    /// A row of buttons kept at the bottom of a sheet, over what scrolls.
    @ViewBuilder func barGround(_ pal: Palette) -> some View {
        if pal.glass { background(.ultraThinMaterial) } else { background(pal.bg) }
    }

    /// The header: above the page, or with glass over it, the page fading as it goes under.
    @ViewBuilder func header<H: View>(_ pal: Palette, @ViewBuilder _ header: () -> H) -> some View {
        if #available(iOS 26, *), pal.glass {
            scrollEdgeEffectStyle(.soft, for: .top).safeAreaBar(edge: .top, spacing: 0, content: header)
        } else {
            VStack(spacing: 0) { header(); self }
        }
    }
}
