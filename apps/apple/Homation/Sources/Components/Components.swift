import SwiftUI

/// Retour tactile « appui » de la maquette (léger rétrécissement).
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Carte de base : fond `surface`, rayon 26.
struct Card<Content: View>: View {
    @Environment(\.pal) var pal
    var bg: Color? = nil
    var padding: CGFloat = 16
    var radius: CGFloat = 26
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(bg ?? pal.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Pastille ronde avec un SF Symbol.
struct IconCircle: View {
    @Environment(\.pal) var pal
    let symbol: String
    var size: CGFloat = 44
    var bg: Color? = nil
    var fg: Color? = nil
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(fg ?? pal.text)
            .frame(width: size, height: size)
            .background(bg ?? pal.control, in: Circle())
    }
}

/// Interrupteur pilule de la maquette (48×28).
struct PillToggle: View {
    @Environment(\.pal) var pal
    var on: Bool
    var body: some View {
        Capsule().fill(on ? pal.accent : pal.track)
            .frame(width: 48, height: 28)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle().fill(on ? pal.onAccent : pal.text3).frame(width: 20, height: 20).padding(4)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: on)
    }
}

/// Bouton carré arrondi (commandes de volets, télécommande…)
struct SquareButton: View {
    @Environment(\.pal) var pal
    let symbol: String
    var size: CGFloat = 44
    var bg: Color? = nil
    var fg: Color? = nil
    var weight: Font.Weight = .bold
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.36, weight: weight))
                .foregroundStyle(fg ?? pal.text)
                .frame(width: size, height: size)
                .background(bg ?? pal.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.9))
    }
}

/// Barre de progression fine.
/// La barre de la batterie : verte quand elle se charge, corail quand elle se décharge ; une bande de lumière la parcourt
/// dans le sens du courant (vers la droite en charge, vers la gauche en décharge), comme sur la tablette.
struct FlowBar: View {
    @Environment(\.pal) var pal
    @Environment(\.accessibilityReduceMotion) private var still
    var value: Double          // 0…1
    var flow: BatteryFlow
    var height: CGFloat = 10
    var body: some View {
        let tone = flow == .discharging ? pal.coral : pal.green
        GeometryReader { g in
            // a nearly empty battery that moves keeps room for its colour and its band of light
            let real = max(0, min(1, value)) * g.size.width
            let w = flow != .idle && real > 0 ? max(real, 24) : real
            ZStack(alignment: .leading) {
                Capsule().fill(pal.bar)
                Capsule().fill(tone).frame(width: w)
                if flow != .idle && !still && w > 0 {
                    TimelineView(.animation) { timeline in
                        let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) / 2.8
                        let p = flow == .charging ? phase : 1 - phase
                        let band = max(w * 0.45, 24)
                        LinearGradient(colors: [.clear, .white.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: band)
                            .offset(x: (w + band) * p - band)
                            .frame(width: w, alignment: .leading)
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.3), value: value)
        .animation(.easeInOut(duration: 0.6), value: flow)
    }
}

struct Bar: View {
    @Environment(\.pal) var pal
    var value: Double          // 0…1
    var color: Color? = nil
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(pal.bar)
                Capsule().fill(color ?? pal.coverBar).frame(width: max(0, min(1, value)) * g.size.width)
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.3), value: value)
    }
}

/// Curseur horizontal (volume) : glisser n'importe où sur la piste.
struct SlideBar: View {
    @Environment(\.pal) var pal
    @Binding var value: Double     // 0…1
    var color: Color? = nil
    var onCommit: (Double) -> Void
    @State private var dragging = false
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(pal.track).frame(height: 8)
                Capsule().fill(color ?? pal.text).frame(width: max(8, value * g.size.width), height: 8)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in dragging = true; value = max(0, min(1, v.location.x / g.size.width)) }
                .onEnded { _ in dragging = false; onCommit(value) })
        }
        .frame(height: 32)
    }
}

/// Avatar de présence : la photo de la personne dans HA (`avatar: photo`), sinon son initiale.
struct Avatar: View {
    @Environment(\.pal) var pal
    let initial: String
    var home: Bool
    var photo: URL? = nil
    var size: CGFloat = 30
    var ring: Bool = true
    /// Home Assistant does not know where this person is. Only the face fades: the disc stays solid, or the one behind
    /// it would show through where they overlap.
    var faint = false
    var body: some View {
        ZStack {
            Text(initial).font(.m(size * 0.43, .bold))
                .foregroundStyle(home ? pal.greenText : pal.text3)
            if let photo {
                RemoteImage(url: photo).saturation(home ? 1 : 0)
            }
        }
        .opacity(faint ? 0.45 : 1)
        .frame(width: size, height: size)
        // a solid colour with glass too, where `control` is see-through
        .background(home ? pal.avatar : pal.isDark ? Palette.dark.control : Palette.light.control)
        .clipShape(Circle())
        .overlay(Circle().stroke(pal.bg, lineWidth: ring ? 2 : 0))
    }
}

/// Titre de section (« Salon », « Extérieur »…) avec une info à droite.
struct SectionHeader<Trailing: View>: View {
    @Environment(\.pal) var pal
    let title: String
    var sub: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.m(20, .semibold)).foregroundStyle(pal.text)
                if let sub { Text(sub).font(.m(13, .medium)).foregroundStyle(pal.text2) }
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
    }
}
extension SectionHeader where Trailing == EmptyView {
    init(title: String, sub: String? = nil) { self.title = title; self.sub = sub; self.trailing = EmptyView() }
}

/// Grand chiffre « 19,6° » en Manrope Light.
struct BigNumber: View {
    @Environment(\.pal) var pal
    let value: Double?
    var size: CGFloat = 40
    var decimals = 1
    var unit = "°"
    var color: Color? = nil
    var body: some View {
        HStack(alignment: .top, spacing: 1) {
            Text(value.map { Fmt.n($0, decimals) } ?? "—").font(.m(size, .light)).tnum()
            Text(unit).font(.m(size * 0.42, .regular)).padding(.top, size * 0.08)
        }
        // a number, with its unit, is never cut in two lines nor squeezed: its neighbours give way
        .lineLimit(1).fixedSize().layoutPriority(1)
        .foregroundStyle(color ?? pal.text)
    }
}

enum Fmt {
    static let fr = Locale(identifier: "fr_FR")
    static func n(_ v: Double, _ d: Int = 1) -> String { v.formatted(.number.precision(.fractionLength(d)).locale(fr)) }
    static func pct(_ v: Double?) -> String { v.map { "\(Int($0.rounded())) %" } ?? "—" }
    static func time(_ d: Date) -> String { d.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(fr)) }
    static func dayLong(_ d: Date) -> String { d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(fr)).capitalizedFirst }
    static func weekdayShort(_ d: Date) -> String { d.formatted(.dateTime.weekday(.abbreviated).locale(fr)).capitalizedFirst }
    static func mmss(_ s: Double) -> String { let t = max(0, Int(s)); return "\(t / 60):" + String(format: "%02d", t % 60) }
    static func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n > 1 ? many : one)" }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Icône météo (SF Symbols multicolores) à partir de la condition HA.
enum WeatherIcon {
    static func symbol(_ c: String, night: Bool = false) -> String {
        switch c {
        case "clear-night": "moon.stars.fill"
        case "cloudy": "cloud.fill"
        case "fog": "cloud.fog.fill"
        case "hail": "cloud.hail.fill"
        case "lightning": "cloud.bolt.fill"
        case "lightning-rainy": "cloud.bolt.rain.fill"
        case "partlycloudy": night ? "cloud.moon.fill" : "cloud.sun.fill"
        case "pouring": "cloud.heavyrain.fill"
        case "rainy": "cloud.rain.fill"
        case "snowy": "cloud.snow.fill"
        case "snowy-rainy": "cloud.sleet.fill"
        case "sunny": night ? "moon.fill" : "sun.max.fill"
        case "windy", "windy-variant": "wind"
        case "exceptional": "exclamationmark.triangle.fill"
        default: "cloud.fill"
        }
    }
    static func label(_ c: String) -> String {
        ["clear-night": "Nuit claire", "cloudy": "Nuageux", "exceptional": "Exceptionnel", "fog": "Brouillard", "hail": "Grêle", "lightning": "Orageux",
         "lightning-rainy": "Orage et pluie", "partlycloudy": "Éclaircies", "pouring": "Averses", "rainy": "Pluie", "snowy": "Neige",
         "snowy-rainy": "Neige et pluie", "sunny": "Ensoleillé", "windy": "Venteux", "windy-variant": "Venteux"][c] ?? c.capitalizedFirst
    }
}
