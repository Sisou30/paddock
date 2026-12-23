import SwiftUI
import ImageIO

/// Tailles des grands écrans : Apple TV (vue de loin, télécommande) et Mac (souris, fenêtre).
struct Metrics {
    var title: CGFloat, h2: CGFloat, body: CGFloat, small: CGFloat, icon: CGFloat
    var corner: CGFloat, pad: CGFloat, gap: CGFloat, tileMin: CGFloat, tileHeight: CGFloat, camMin: CGFloat

    static let tv = Metrics(title: 56, h2: 34, body: 28, small: 22, icon: 40, corner: 28, pad: 80, gap: 36, tileMin: 300, tileHeight: 190, camMin: 520)
    static let mac = Metrics(title: 28, h2: 18, body: 15, small: 12, icon: 20, corner: 16, pad: 28, gap: 14, tileMin: 170, tileHeight: 104, camMin: 300)

    #if os(tvOS)
    static let current = tv
    #else
    static let current = mac
    #endif
}

private struct MetricsKey: EnvironmentKey { static let defaultValue = Metrics.current }
private struct SnapshotKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var metrics: Metrics { get { self[MetricsKey.self] } set { self[MetricsKey.self] = newValue } }
    /// rendu hors écran (captures de vérification) : pas de défilement
    var snapshotting: Bool { get { self[SnapshotKey.self] } set { self[SnapshotKey.self] = newValue } }
}

/// Grille à colonnes adaptatives (largeur minimale) : simple, sans chargement paresseux (peu d'éléments),
/// et rendue aussi hors écran.
struct TileGrid: Layout {
    var minWidth: CGFloat
    var spacing: CGFloat

    private func columns(_ width: CGFloat) -> Int { max(1, Int((width + spacing) / (minWidth + spacing))) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minWidth * 3
        let n = columns(width)
        let w = (width - spacing * CGFloat(n - 1)) / CGFloat(n)
        var height: CGFloat = 0
        for row in stride(from: 0, to: subviews.count, by: n) {
            let h = subviews[row..<min(row + n, subviews.count)].map { $0.sizeThatFits(.init(width: w, height: nil)).height }.max() ?? 0
            height += h + (row > 0 ? spacing : 0)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let n = columns(bounds.width)
        let w = (bounds.width - spacing * CGFloat(n - 1)) / CGFloat(n)
        var y = bounds.minY
        for row in stride(from: 0, to: subviews.count, by: n) {
            let items = subviews[row..<min(row + n, subviews.count)]
            let h = items.map { $0.sizeThatFits(.init(width: w, height: nil)).height }.max() ?? 0
            for (i, v) in items.enumerated() {
                v.place(at: CGPoint(x: bounds.minX + CGFloat(i) * (w + spacing), y: y), proposal: .init(width: w, height: h))
            }
            y += h + spacing
        }
    }
}

/// Bouton des grands écrans : carte qui se soulève au focus sur l'Apple TV, survol discret sur le Mac.
struct DeskButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

extension View {
    /// style de bouton adapté à la plateforme
    @ViewBuilder func deskButton() -> some View {
        #if os(tvOS)
        self.buttonStyle(.card)
        #else
        self.buttonStyle(DeskButtonStyle())
        #endif
    }
}

/// Tuile de commande : icône, nom, état ; fond jaune quand c'est allumé.
struct Tile: View {
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let icon: String
    let title: String
    var status: String = ""
    var on = false
    var dimmed = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: m.gap * 0.3) {
                Image(systemName: icon)
                    .font(.system(size: m.icon, weight: .semibold))
                    .foregroundStyle(on ? pal.onAccent : pal.text)
                    .frame(width: m.icon * 1.8, height: m.icon * 1.8)
                    .background(Circle().fill(on ? pal.onAccent.opacity(0.12) : pal.control))
                Spacer(minLength: 0)
                Text(title).font(.m(m.body, .bold)).foregroundStyle(on ? pal.onAccent : pal.text).lineLimit(1).minimumScaleFactor(0.7)
                if !status.isEmpty {
                    Text(status).font(.m(m.small, .semibold)).foregroundStyle(on ? pal.onAccent.opacity(0.7) : pal.text2).lineLimit(1)
                }
            }
            .padding(m.gap * 0.6)
            .frame(maxWidth: .infinity, minHeight: m.tileHeight, alignment: .topLeading)
            .background(on ? pal.accent : pal.surface, in: RoundedRectangle(cornerRadius: m.corner, style: .continuous))
            .opacity(dimmed ? 0.45 : 1)
        }
        .deskButton()
    }
}

/// Bouton texte (pastille)
struct Pill: View {
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let icon: String
    let title: String
    var accent = false
    /// la couleur chaude, pour ce qui défait un réglage forcé
    var warm = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.m(m.body, .bold))
                .foregroundStyle(accent || warm ? pal.onAccent : pal.text)
                .padding(.horizontal, m.gap * 0.8).padding(.vertical, m.gap * 0.4)
                .background(warm ? pal.coral : accent ? pal.accent : pal.control, in: Capsule())
        }
        .deskButton()
    }
}

struct SectionTitle: View {
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let text: String
    var body: some View {
        Text(text).font(.m(m.h2, .bold)).foregroundStyle(pal.text2).padding(.top, m.gap * 0.5)
    }
}

/// Image distante qui garde la précédente pendant le chargement (pas de clignotement des caméras).
struct LiveImage: View {
    @Environment(\.pal) private var pal
    let url: URL?
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            pal.sunk
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "video.fill").font(.system(size: 30)).foregroundStyle(pal.text3)
            }
        }
        .clipped()
        .task(id: url) {
            guard let url, let (d, _) = try? await URLSession.shared.data(from: url),
                  let src = CGImageSourceCreateWithData(d as CFData, nil),
                  let img = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                         kCGImageSourceThumbnailMaxPixelSize: 1280,
                                                                         kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return }
            image = img
        }
    }
}

/// Bandeau d'état de la connexion (affiché seulement quand ça ne va pas)
struct ConnBanner: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    var body: some View {
        if store.conn != .connected {
            HStack(spacing: m.gap * 0.4) {
                if store.conn == .connecting { ProgressView() } else { Image(systemName: "wifi.exclamationmark") }
                Text(store.conn.label).font(.m(m.body, .semibold))
            }
            .foregroundStyle(pal.text2)
            .padding(.horizontal, m.gap).padding(.vertical, m.gap * 0.4)
            .background(pal.surface, in: Capsule())
        }
    }
}

func fmtTemp(_ v: Double?) -> String { v.map { String(format: "%.1f°", $0).replacingOccurrences(of: ".", with: ",") } ?? "—" }

/// l'interface est en français, quelle que soit la langue de l'appareil
let frLocale = Locale(identifier: "fr_FR")

extension String {
    /// « mercredi 25 novembre » → « Mercredi 25 novembre »
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
