import SwiftUI

/// Commandes du cinéma en une rangée de pastilles (comme la barre de la tablette).
struct CinemaControlsRow: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        let lightId = HomeConfig.lights.first { $0.id == "cinema" }?.entity
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                pill("video.fill", "Projecteur", on: store.projectorOn) { store.setProjector(!store.projectorOn) }
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Écran").font(.m(13, .bold)).foregroundStyle(pal.text)
                        Text(store.screenDown ? "Descendu" : "Remonté").font(.m(10, .semibold)).foregroundStyle(pal.text2)
                    }
                    .padding(.leading, 12)
                    square("arrow.down") { store.screen("down") }
                    square("arrow.up") { store.screen("up") }
                }
                .padding(.trailing, 5).frame(height: 46).background(pal.control, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                pill("hifispeaker.fill", "Ampli", on: store.isOn(HomeConfig.amp)) { store.toggleSwitch(HomeConfig.amp) }
                if let lightId, store.avail(lightId) {
                    pill("lightbulb.fill", "Lumière", on: store.isOn(lightId)) { store.toggleLight(lightId) }
                }
            }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .padding(.horizontal, -16)
    }

    private func pill(_ icon: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 13, weight: .bold))
                Text(label).font(.m(13, .bold))
            }
            .foregroundStyle(on ? pal.onAccent : pal.text)
            .padding(.horizontal, 14).frame(height: 46)
            .background(on ? pal.accent : pal.control, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }.buttonStyle(PressStyle())
    }

    private func square(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 34, height: 34).background(pal.controlPress, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }.buttonStyle(PressStyle())
    }
}

/// Bibliothèque Plex : sections, vues, affiches ; fiche du film et lancement sur une Apple TV.
struct MoviesLibrary: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @State private var open: Movie?
    @State private var remoteTV: MoviesCfg.TV?
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Films").font(.m(20, .bold)).foregroundStyle(pal.text)
                Spacer()
                if let tvs = store.moviesCfg?.tvs, !tvs.isEmpty {
                    Menu {
                        ForEach(tvs, id: \.self) { tv in Button(tv.remoteTitle) { remoteTV = tv } }
                    } label: {
                        Label("Télécommande", systemImage: "appletvremote.gen4.fill").font(.m(13, .bold)).foregroundStyle(pal.text)
                            .padding(.horizontal, 12).frame(height: 36).background(pal.control, in: Capsule())
                    }
                }
            }
            .padding(.top, 6)
            if store.demo {
                // the example names a plex-info server that does not exist: nothing to read without a real home
                note("Pas de bibliothèque de films dans la démo. Chez toi, cet onglet montre ta bibliothèque Plex, lue par le service plex-info (movies → server dans paddock.yaml).")
            } else if store.moviesCfg == nil {
                note("La bibliothèque Plex se règle dans paddock.yaml sur Home Assistant (movies → server).")
            } else {
                Segmented(items: store.movieSections.map { ($0, $0, nil) },
                          selection: Binding(get: { store.movieSection }, set: { s in Task { await store.loadMovies(section: s) } }))
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(MoviesView.allCases, id: \.self) { v in
                            let a = store.movieView == v
                            Button { Task { await store.loadMovies(view: v) } } label: {
                                Text(v.label).font(.m(13, .bold)).foregroundStyle(a ? pal.onAccent : pal.text2)
                                    .padding(.horizontal, 14).frame(height: 34).background(a ? pal.accent : pal.control, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
                if store.movies.isEmpty {
                    note(store.moviesError ? "Bibliothèque injoignable pour le moment." : store.moviesLoading ? "Chargement…" : "Rien ici pour le moment.")
                } else {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(store.movies) { m in
                            Button { open = m } label: { PosterTile(movie: m) }.buttonStyle(PressStyle())
                        }
                    }
                }
            }
        }
        .task(id: store.moviesCfg?.server) { await store.loadMovies() }
        .sheet(item: $open) { m in
            MovieSheetView(movie: m) { tv in
                open = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { remoteTV = tv }
            }
            .environment(\.pal, pal).environment(store)
            .presentationDetents([.large]).presentationBackground(pal.bg).presentationCornerRadius(32)
        }
        .sheet(item: Binding(get: { remoteTV.map(TVBox.init) }, set: { remoteTV = $0?.tv })) { box in
            VStack(spacing: 14) {
                SheetHeader(title: box.tv.remoteTitle)
                RemoteCard(tv: box.tv)
                MediaCard(entity: box.tv.media)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20).padding(.top, 8)
            .environment(\.pal, pal).environment(store)
            .presentationDetents([.large]).presentationBackground(pal.bg).presentationCornerRadius(32)
        }
    }

    private struct TVBox: Identifiable { let tv: MoviesCfg.TV; var id: String { tv.media } }

    private func note(_ t: String) -> some View {
        Text(t).font(.m(13, .medium)).foregroundStyle(pal.text2).padding(.vertical, 12)
    }
}

struct PosterTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let movie: Movie
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Color(pal.sunk)
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay {
                    ZStack {
                        Image(systemName: "film").font(.system(size: 22, weight: .semibold)).foregroundStyle(pal.text3)
                        if let u = store.movieImage(movie.poster) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if movie.watched {
                        Label("Vu", systemImage: "checkmark").font(.m(10, .bold)).foregroundStyle(pal.greenText)
                            .padding(.horizontal, 7).frame(height: 20).background(.black.opacity(0.6), in: Capsule()).padding(5)
                    }
                }
                .overlay(alignment: .bottom) {
                    if movie.done > 0.02 && !movie.watched {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.black.opacity(0.5))
                                Capsule().fill(pal.accent).frame(width: g.size.width * CGFloat(movie.done))
                            }
                        }
                        .frame(height: 4).padding(6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(movie.title).font(.m(12, .bold)).foregroundStyle(pal.text).lineLimit(1)
            Text([movie.year.map(String.init), Movie.duration(movie.durationMin)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.m(11, .medium)).foregroundStyle(pal.text2).lineLimit(1)
        }
    }
}

struct MovieSheetView: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let movie: Movie
    var played: (MoviesCfg.TV) -> Void
    @State private var full: Movie?
    @AppStorage("movies.tv") private var tvIndex = 0

    var body: some View {
        let m = full ?? movie
        let tvs = store.moviesCfg?.tvs ?? []
        let tv = tvs.indices.contains(tvIndex) ? tvs[tvIndex] : tvs.first
        VStack(spacing: 0) {
            SheetHeader(title: "Film")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 14) {
                        Color(pal.sunk).frame(width: 110, height: 165)
                            .overlay { if let u = store.movieImage(m.poster) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear } } }
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(m.title).font(.m(22, .bold)).foregroundStyle(pal.text).fixedSize(horizontal: false, vertical: true)
                            Text([m.year.map(String.init), Movie.duration(m.durationMin), m.rating.map { "★ " + Fmt.n($0) }, m.studio].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.m(13, .semibold)).foregroundStyle(pal.text2)
                            if let g = m.genres, !g.isEmpty {
                                FlowLayout(spacing: 6) {
                                    ForEach(g.prefix(4), id: \.self) { InfoChip(symbol: "tag", label: $0) }
                                }
                            }
                        }
                    }
                    if let s = m.summary, !s.isEmpty {
                        Text(s).font(.m(14, .medium)).foregroundStyle(pal.text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                    let credits = [m.directors?.isEmpty == false ? "Réalisé par " + m.directors!.joined(separator: ", ") : nil, m.countries?.joined(separator: ", ")].compactMap { $0 }.filter { !$0.isEmpty }
                    if !credits.isEmpty { Text(credits.joined(separator: " · ")).font(.m(12, .semibold)).foregroundStyle(pal.text2) }
                    if let cast = m.cast, !cast.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(cast.prefix(10), id: \.self) { p in
                                    VStack(spacing: 4) {
                                        Circle().fill(pal.control).frame(width: 58, height: 58)
                                            .overlay { if let u = store.movieImage(p.photo) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Text(String(p.name.prefix(1))).font(.m(18, .bold)).foregroundStyle(pal.text2) } } else { Text(String(p.name.prefix(1))).font(.m(18, .bold)).foregroundStyle(pal.text2) } }
                                            .clipShape(Circle())
                                        Text(p.name).font(.m(11, .bold)).foregroundStyle(pal.text).lineLimit(2).multilineTextAlignment(.center)
                                        if let r = p.role { Text(r).font(.m(10, .medium)).foregroundStyle(pal.text3).lineLimit(1) }
                                    }
                                    .frame(width: 74)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    if tvs.count > 1 {
                        Text("Regarder sur").font(.m(13, .bold)).foregroundStyle(pal.text2)
                        Segmented(items: tvs.indices.map { ("\($0)", tvs[$0].name, "appletv.fill") },
                                  selection: Binding(get: { "\(tvIndex)" }, set: { tvIndex = Int($0) ?? 0 }))
                    }
                    if let tv {
                        Button {
                            store.playMovie(m, on: tv)
                            played(tv)
                        } label: {
                            Label(m.remaining > 0 ? "Reprendre sur \(tv.name) · \(Movie.duration(m.remaining)) restantes" : "Lancer sur \(tv.name)", systemImage: "play.fill")
                                .font(.m(16, .bold)).foregroundStyle(pal.onAccent).lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity).frame(height: 54).background(pal.accent, in: Capsule())
                        }.buttonStyle(PressStyle(scale: 0.98))
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .task { full = await store.loadMovieSheet(movie) }
    }
}
