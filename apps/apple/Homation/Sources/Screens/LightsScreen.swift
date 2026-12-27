import SwiftUI

struct LightsScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        Columns {
            let on = HomeConfig.lights.filter { store.isOn($0.entity) }.count
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Toute la maison").font(.m(16, .bold)).foregroundStyle(pal.text)
                    Text(on == 0 ? "Tout est éteint" : Fmt.plural(on, "allumée", "allumées")).font(.m(13, .semibold)).foregroundStyle(pal.text2)
                }
                Spacer()
                OffButton(title: "Tout éteindre", fill: pal.surface) { store.allLightsOff() }
            }
            .padding(14)
            .background(pal.sunk, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.bottom, 8)
            .fullWidth()
            ForEach(HomeConfig.lightRooms, id: \.self) { room in
                let ls = HomeConfig.lights.filter { $0.room == room }
                let n = ls.filter { store.isOn($0.entity) }.count
                VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: room, sub: n == 0 ? "Tout éteint" : Fmt.plural(n, "allumée", "allumées")) {
                    // one lamp alone already has its own switch
                    if ls.count > 1 { OffButton(title: "Éteindre") { store.lightsOff(ls.map(\.entity)) } }
                }
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(ls) { LightTile(light: $0) }
                }
                }
            }
            if !HomeConfig.scenes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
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
                }
            }
        }
    }
}

private struct OffButton: View {
    @Environment(\.pal) private var pal
    let title: String
    /// the whole-home block is sunk: its button takes the light surface, as on the covers page
    var fill: Color?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "power").font(.m(14, .bold)).foregroundStyle(pal.text)
                .padding(.horizontal, 14).frame(height: 40)
                .background(fill ?? pal.control, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.97))
    }
}

/// Tuile lumière : toucher = allumer/éteindre, glisser horizontalement = luminosité,
/// rester appuyé = réglages (couleur…) : une onde part du doigt et couvre la tuile, le bord s'allume, puis la feuille s'ouvre.
struct LightTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let light: HomeConfig.Light
    @State private var dragPct: Double?
    @State private var showSheet = false
    /// the hold: how far the wave has spread (0…1), how visible it is, and where the finger came down
    @State private var hold: CGFloat = 0
    @State private var glow: Double = 0
    @State private var touch: CGPoint?
    /// the hold opened the settings: the rest of this touch neither switches nor slides
    @State private var held = false
    @State private var holdSteps: [DispatchWorkItem] = []
    /// A finger still for this long opens the settings; the wave only shows once it has been still for `waveDelay`,
    /// so a slide never starts one. Any movement past `stillness` points makes the touch a slide.
    private static let holdTime = 0.5
    private static let waveDelay = 0.12
    private static let stillness: CGFloat = 6

    var body: some View {
        let e = store.e(light.entity)
        let avail = e?.available ?? false
        let on = avail && (e?.isOn ?? false)
        let modes = e?.strings("supported_color_modes") ?? []
        let dimmable = modes.isEmpty ? e?.double("brightness") != nil : modes != ["onoff"]
        let pct = dragPct ?? ((e?.double("brightness")).map { $0 / 255 * 100 } ?? (on ? 100 : 0))
        let colorful = modes.contains(where: { ["hs", "xy", "rgb", "rgbw", "rgbww"].contains($0) })
        GeometryReader { g in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(on ? pal.on : avail ? pal.surface : pal.surfaceOff)
                if on && dimmable {
                    Rectangle().fill(pal.onFill).frame(width: g.size.width * CGFloat(pct) / 100)
                }
                if glow > 0 {
                    HoldRipple(origin: touch ?? CGPoint(x: g.size.width / 2, y: g.size.height / 2), size: g.size,
                               progress: hold, colorful: colorful, tint: pal.accent)
                        .opacity(glow)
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
            .overlay {
                // the border lights up as the wave spreads
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(colorful ? AnyShapeStyle(AngularGradient(colors: HoldRipple.rainbow, center: .center, angle: .degrees(Double(hold) * 220)))
                                           : AnyShapeStyle(pal.accent), lineWidth: 1 + 2 * hold)
                    .opacity(glow * Double(hold))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .modifier(StillTouch(enabled: avail, changed: touchChanged, fallbackHold: openSettings))
            .onTapGesture { if avail && !held { store.toggleLight(light.entity) } }
            .simultaneousGesture(DragGesture(minimumDistance: 12)
                .onChanged { v in
                    guard avail, dimmable, !held, abs(v.translation.width) > abs(v.translation.height) else { return }
                    cancelHold()
                    dragPct = max(1, min(100, Double(v.location.x / g.size.width) * 100))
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
                .presentationDetents(.page).sheetGround(pal)
        }
    }

    /// Down: wait for the finger to stay still, then the wave, then the settings. Moved: it is a slide, the hold is off.
    private func touchChanged(_ phase: TouchPhase) {
        switch phase {
        case .began(let point):
            touch = point; held = false
            cancelHold(fade: false)
            let wave = DispatchWorkItem {
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { hold = 0; glow = 1 }
                withAnimation(.easeOut(duration: Self.holdTime - Self.waveDelay)) { hold = 1 }
            }
            let open = DispatchWorkItem { openSettings() }
            holdSteps = [wave, open]
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.waveDelay, execute: wave)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdTime, execute: open)
        case .moved(let point):
            guard !held, let start = touch, hypot(point.x - start.x, point.y - start.y) > Self.stillness else { return }
            cancelHold()
        case .ended:
            if !held { cancelHold() }
        }
    }

    private func openSettings() {
        holdSteps = []
        held = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        showSheet = true
        withAnimation(.easeOut(duration: 0.5)) { glow = 0 }
    }

    private func cancelHold(fade: Bool = true) {
        holdSteps.forEach { $0.cancel() }
        holdSteps = []
        if fade, glow > 0 { withAnimation(.easeOut(duration: 0.25)) { glow = 0 } }
    }
}

/// The wave of a held tile: a circle from the finger that grows until it covers the whole tile.
private struct HoldRipple: View {
    let origin: CGPoint
    let size: CGSize
    let progress: CGFloat
    let colorful: Bool
    let tint: Color
    static let rainbow: [Color] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red]

    var body: some View {
        let corners = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)]
        let far = corners.map { hypot($0.x - origin.x, $0.y - origin.y) }.max() ?? 0
        let r = 12 + (far - 12) * progress
        let paint = colorful ? AnyShapeStyle(AngularGradient(colors: Self.rainbow, center: .center)) : AnyShapeStyle(tint)
        ZStack {
            Circle().fill(paint).opacity(colorful ? 0.30 : 0.22)
            Circle().strokeBorder(paint, lineWidth: 2.5).opacity(0.8)
        }
        .frame(width: r * 2, height: r * 2)
        .position(origin)
        .allowsHitTesting(false)
    }
}

enum TouchPhase { case began(CGPoint), moved(CGPoint), ended }

/// Follows one finger on a view: where it came down, where it is, when it lifts or the system takes it (scrolling).
/// iOS 18 and later; before, a plain long press opens the settings, without the wave.
private struct StillTouch: ViewModifier {
    let enabled: Bool
    let changed: (TouchPhase) -> Void
    let fallbackHold: () -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(TouchTracker { if enabled { changed($0) } })
        } else {
            content.onLongPressGesture(minimumDuration: 0.5, maximumDistance: 6) { if enabled { fallbackHold() } }
        }
    }
}

@available(iOS 18.0, *)
private struct TouchTracker: UIGestureRecognizerRepresentable {
    let changed: (TouchPhase) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let g = UILongPressGestureRecognizer()
        g.minimumPressDuration = 0
        g.allowableMovement = .greatestFiniteMagnitude
        g.cancelsTouchesInView = false
        g.delaysTouchesBegan = false
        g.delegate = context.coordinator
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UILongPressGestureRecognizer, context: Context) {
        switch g.state {
        case .began: changed(.began(context.converter.localLocation))
        case .changed: changed(.moved(context.converter.localLocation))
        default: changed(.ended)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    /// Never in the way: taps, the brightness drag and scrolling all go on as before.
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
