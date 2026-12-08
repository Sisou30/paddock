import SwiftUI

struct CinemaScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ModeBar()
            CinemaControlsRow()
            MoviesLibrary()
        }
    }
}

/// Puces « ○ Lumières tamisées » qui passent à la ligne.
struct FlowChips: View {
    @Environment(\.pal) private var pal
    let items: [(String, Bool)]
    let active: Bool
    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.0) { it in
                HStack(spacing: 6) {
                    Image(systemName: it.1 ? "checkmark.circle.fill" : "circle").font(.system(size: 13, weight: .semibold))
                    Text(it.0).font(.m(13, .semibold))
                }
                .foregroundStyle(active ? pal.onAccent : pal.text2)
                .padding(.horizontal, 10).frame(height: 32)
                .background(active ? pal.onAccent.opacity(0.1) : pal.control, in: Capsule())
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 300
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > w, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
        return CGSize(width: w, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

/// Lecteur compact (média de la chambre).
struct MediaCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let entity: String
    @State private var vol: Double = 0
    @State private var editing = false

    var body: some View {
        let e = store.e(entity)
        let playing = e?.state == "playing"
        let on = !["off", "unavailable", "unknown", "standby", nil].contains(e?.state)
        Card(padding: 14) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Artwork(url: store.imageURL(e?.string("entity_picture")), size: 64, radius: 14)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(playing ? "Lecture en cours" : on ? "En pause" : "Éteint").font(.m(12, .bold)).foregroundStyle(playing ? pal.accentText : pal.text2)
                        Text(e?.mediaTitle ?? (on ? "Rien en lecture" : "Lecteur éteint")).font(.m(17, .bold)).foregroundStyle(pal.text).lineLimit(1)
                        Text(e?.string("media_artist") ?? e?.string("app_name") ?? "").font(.m(13, .medium)).foregroundStyle(pal.text2).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 22) {
                    round("backward.end.fill", 50) { store.media(entity, "media_previous_track") }
                    Button { store.media(entity, on ? "media_play_pause" : "turn_on") } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 24, weight: .bold)).foregroundStyle(pal.onAccent)
                            .frame(width: 64, height: 64).background(pal.accent, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9))
                    round("forward.end.fill", 50) { store.media(entity, "media_next_track") }
                }
                VolumeRow(value: $vol) { store.volume(entity, $0) } step: { d in store.volume(entity, vol + d); vol = max(0, min(1, vol + d)) }
            }
        }
        .onAppear { vol = e?.double("volume_level") ?? 0 }
        .onChange(of: e?.double("volume_level")) { _, v in if let v { vol = v } }
    }

    private func round(_ s: String, _ size: CGFloat, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: s).font(.system(size: size * 0.3, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: size, height: size).background(pal.control, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9))
    }
}

struct VolumeRow: View {
    @Environment(\.pal) private var pal
    @Binding var value: Double
    var commit: (Double) -> Void
    var step: (Double) -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button { step(-0.05) } label: { Image(systemName: "speaker.wave.1.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(pal.text).frame(width: 46, height: 46).background(pal.control, in: Circle()) }
                .buttonStyle(PressStyle(scale: 0.9))
            SlideBar(value: $value, onCommit: commit)
            Text("\(Int((value * 100).rounded()))").font(.m(14, .bold)).foregroundStyle(pal.text).tnum().frame(width: 30, alignment: .trailing)
            Button { step(0.05) } label: { Image(systemName: "speaker.wave.3.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(pal.text).frame(width: 46, height: 46).background(pal.control, in: Circle()) }
                .buttonStyle(PressStyle(scale: 0.9))
        }
    }
}

/// Pochette (rayures quand il n'y a pas d'image).
struct Artwork: View {
    @Environment(\.pal) private var pal
    let url: URL?
    var size: CGFloat?
    var radius: CGFloat = 18
    var body: some View {
        // carré fixe : l'image (même non carrée) remplit l'overlay sans jamais agrandir la mise en page
        Color.clear
            .frame(width: size, height: size)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                ZStack {
                    Stripes(a: pal.control, b: pal.stripe)
                    Image(systemName: "music.note").font(.system(size: (size ?? 200) * 0.3)).foregroundStyle(pal.text3)
                    if let url {
                        AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct Stripes: View {
    let a: Color, b: Color
    var body: some View {
        Canvas { ctx, sz in
            ctx.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(a))
            var x: CGFloat = -sz.height
            while x < sz.width {
                var p = Path()
                p.move(to: CGPoint(x: x, y: sz.height)); p.addLine(to: CGPoint(x: x + sz.height, y: 0))
                p.addLine(to: CGPoint(x: x + sz.height + 8, y: 0)); p.addLine(to: CGPoint(x: x + 8, y: sz.height)); p.closeSubpath()
                ctx.fill(p, with: .color(b)); x += 16
            }
        }
    }
}

struct RemoteCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    var tv: MoviesCfg.TV? = nil
    private func send(_ k: String) { if let tv { store.remote(k, tv: tv) } else { store.remote(k) } }
    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Télécommande").font(.m(14, .semibold)).foregroundStyle(pal.text2)
                HStack(alignment: .center) {
                    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                        GridRow { Color.clear.frame(width: 54, height: 54); key("chevron.up", "up"); Color.clear.frame(width: 54, height: 54) }
                        GridRow { key("chevron.left", "left"); key("circle", "ok", bg: pal.controlPress); key("chevron.right", "right") }
                        GridRow { Color.clear.frame(width: 54, height: 54); key("chevron.down", "down"); Color.clear.frame(width: 54, height: 54) }
                    }
                    Spacer()
                    Grid(horizontalSpacing: 8, verticalSpacing: 10) {
                        GridRow { round("arrow.left", "back"); round("house", "home") }
                        GridRow { round("power", "power"); round("speaker.slash", "mute") }
                        GridRow { round("minus", "vdown"); round("plus", "vup") }
                    }
                }
            }
        }
    }
    private func key(_ s: String, _ k: String, bg: Color? = nil) -> some View {
        Button { send(k) } label: {
            Image(systemName: s).font(.system(size: 17, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 54, height: 54).background(bg ?? pal.control, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.9))
    }
    private func round(_ s: String, _ k: String) -> some View {
        Button { send(k) } label: {
            Image(systemName: s).font(.system(size: 15, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 46, height: 46).background(pal.control, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9))
    }
}
