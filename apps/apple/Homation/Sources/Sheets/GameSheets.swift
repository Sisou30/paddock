import SwiftUI

/// Fiche de la console : le jeu, le temps de jeu, les bandes-annonces, les parties récentes, les trophées.
struct ConsoleSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let now = ctx.date, c = store.ps5, f = GameFocus(store, now: now)
            let info = f.title.flatMap { store.gameInfos[$0] }
            let sessions = store.gameSessions
            VStack(spacing: 0) {
                SheetHeader(title: HomeConfig.PS5.name, sub: c.onlineId.isEmpty ? nil : c.onlineId)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        hero(f, info, cover: f.title.flatMap { store.gameCover($0, live: c.game?.picture) })
                        stats(f, sessions, now)
                        if f.title != nil {
                            SectionHeader(title: "Bandes-annonces")
                            if let ids = info?.trailers, !ids.isEmpty { TrailerStrip(ids: ids) }
                            else { Text(info == nil ? "Chargement…" : "Pas de bande-annonce trouvée pour ce jeu.").font(.m(13, .medium)).foregroundStyle(pal.text2) }
                        }
                        if let shots = info?.screenshots, !shots.isEmpty { ShotStrip(thumbs: shots, large: shots) }
                        if let info, !info.description.isEmpty || !info.developers.isEmpty { AboutCard(info: info) }
                        recent(sessions, now)
                        if f.title == nil { top(sessions, now) }
                        trophies(c)
                    }
                    .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "scrollBottom") ? .bottom : .top)
            }
        }
        .task { await store.loadGameHistory() }
    }

    private func hero(_ f: GameFocus, _ info: GameInfo?, cover: URL?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .top, spacing: 14) {
            GameArt(url: cover).frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(f.kicker).font(.m(12, .bold)).foregroundStyle(f.active ? pal.accentText : pal.text2)
                Text(f.title ?? "Aucune partie récente").font(.m(22, .bold)).foregroundStyle(pal.text).lineLimit(3)
                if let info {
                    let meta = [info.released.map { String($0.prefix(4)) }, info.genres.prefix(2).map(Games.genre).joined(separator: ", ")]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty { Text(meta).font(.m(13, .medium)).foregroundStyle(pal.text2) }
                    if let m = info.metacritic {
                        HStack(spacing: 8) { ScoreBadge(score: .init(value: "\(m)", tone: Games.tone(metacritic: m))); Text("Metacritic").font(.m(12, .semibold)).foregroundStyle(pal.text2) }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        if let info { GameChips(info: info, trailers: false) }
        }
    }

    private func stats(_ f: GameFocus, _ s: [GameSession], _ now: Date) -> some View {
        let today = Calendar.current.startOfDay(for: now), week = now.addingTimeInterval(-7 * 86400)
        let items: [(String, String)] = f.title.map { t in [
            (f.active ? "Cette partie" : "Dernière", f.session.map { Games.hm($0.duration(now)) } ?? "—"),
            ("Aujourd'hui", Games.hm(Games.playtime(s, from: today, now: now, title: t))),
            ("7 jours", Games.hm(Games.playtime(s, from: week, now: now, title: t))),
        ] } ?? [
            ("Aujourd'hui", Games.hm(Games.playtime(s, from: today, now: now))),
            ("7 jours", Games.hm(Games.playtime(s, from: week, now: now))),
            ("30 jours", Games.hm(Games.playtime(s, from: now.addingTimeInterval(-30 * 86400), now: now))),
        ]
        return HStack(spacing: 8) {
            ForEach(items, id: \.0) { it in
                VStack(alignment: .leading, spacing: 2) {
                    Text(it.1).font(.m(18, .bold)).foregroundStyle(pal.text).tnum().lineLimit(1).minimumScaleFactor(0.7)
                    Text(it.0).font(.m(12, .semibold)).foregroundStyle(pal.text2)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    @ViewBuilder private func recent(_ s: [GameSession], _ now: Date) -> some View {
        SectionHeader(title: "Parties récentes")
        Card(padding: 6) {
            if s.isEmpty {
                Text("Les parties apparaîtront ici dès que tu joueras.").font(.m(13, .medium)).foregroundStyle(pal.text2).padding(10)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(s.reversed().prefix(7)), id: \.self) { x in
                        HStack(spacing: 12) {
                            GameArt(url: store.gameCover(x.title)).frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(x.title).font(.m(14, .bold)).foregroundStyle(pal.text).lineLimit(1)
                                Text(x.end == nil ? "En cours" : Games.when(x.start, now: now)).font(.m(12, .medium)).foregroundStyle(x.end == nil ? pal.accentText : pal.text2)
                            }
                            Spacer(minLength: 0)
                            Text(Games.hm(x.duration(now))).font(.m(14, .bold)).foregroundStyle(pal.text).tnum()
                        }
                        .padding(8)
                    }
                }
            }
        }
    }

    @ViewBuilder private func top(_ s: [GameSession], _ now: Date) -> some View {
        let t = Games.top(s, from: now.addingTimeInterval(-30 * 86400), now: now)
        if !t.isEmpty {
            SectionHeader(title: "Les plus joués", sub: "30 jours")
            Card(padding: 14) {
                VStack(spacing: 12) {
                    ForEach(t, id: \.title) { g in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack { Text(g.title).font(.m(14, .bold)).foregroundStyle(pal.text).lineLimit(1); Spacer(); Text(Games.hm(g.time)).font(.m(13, .bold)).foregroundStyle(pal.text2).tnum() }
                            Bar(value: g.time / max(1, t[0].time))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func trophies(_ c: GameConsole) -> some View {
        if let level = c.level {
            let n = { (id: String) in store.num(id).map { String(Int($0)) } ?? "—" }
            SectionHeader(title: "Trophées")
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Niveau \(Int(level))").font(.m(18, .bold)).foregroundStyle(pal.text)
                        Spacer()
                        if let next = store.num(HomeConfig.PS5.nextLevel) { Text("\(Int(next.rounded())) % vers le suivant").font(.m(12, .semibold)).foregroundStyle(pal.text2) }
                    }
                    Bar(value: (store.num(HomeConfig.PS5.nextLevel) ?? 0) / 100)
                    HStack(spacing: 8) {
                        count("Platine", n(HomeConfig.PS5.platinum), pal.blue)
                        count("Or", n(HomeConfig.PS5.gold), pal.accent)
                        count("Argent", n(HomeConfig.PS5.silver), pal.text2)
                        count("Bronze", n(HomeConfig.PS5.bronze), pal.coral)
                    }
                }
            }
        }
    }

    private func count(_ label: String, _ v: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) { Circle().fill(color).frame(width: 8, height: 8); Text(label).font(.m(12, .semibold)).foregroundStyle(pal.text2) }
            Text(v).font(.m(18, .bold)).foregroundStyle(pal.text).tnum()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Fiche complète d'un jeu ouvert depuis les listes.
struct GamePageSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let game: ListedGame

    var body: some View {
        let page = store.gamePages[game.id]
        VStack(spacing: 0) {
            SheetHeader(title: "Fiche du jeu")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    GameArt(url: (page?.shots.first?.large ?? game.image).flatMap(URL.init(string:))).frame(maxWidth: .infinity).frame(height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    VStack(alignment: .leading, spacing: 6) {
                        if let page { Text(kicker(page)).font(.m(12, .bold)).foregroundStyle(pal.accentText) }
                        HStack(alignment: .top) {
                            Text(page?.info.name ?? game.name).font(.m(24, .bold)).foregroundStyle(pal.text)
                            Spacer(minLength: 8)
                            if let s = score(page) { VStack(alignment: .trailing, spacing: 3) { ScoreBadge(score: s.0); Text(s.1).font(.m(11, .semibold)).foregroundStyle(pal.text2) } }
                        }
                    }
                    if let page {
                        GameChips(info: page.info, trailers: true)
                        if !page.info.trailers.isEmpty { SectionHeader(title: "Bandes-annonces"); TrailerStrip(ids: page.info.trailers) }
                        if !page.shots.isEmpty { SectionHeader(title: "Captures"); ShotStrip(thumbs: page.shots.map(\.thumb), large: page.shots.map(\.large)) }
                        facts(page)
                        AboutCard(info: page.info, credits: false)
                    } else {
                        Text(store.gamePageFailed.contains(game.id) ? "Fiche indisponible pour le moment." : "Chargement…")
                            .font(.m(14, .medium)).foregroundStyle(pal.text2).padding(.vertical, 20)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "scrollBottom") ? .bottom : .top)
        }
        .task { await store.loadGamePage(game.id) }
    }

    private func kicker(_ p: GamePage) -> String {
        guard let r = p.info.released, let d = Games.day(r), let s = Games.longDate(r) else { return "Date à venir" }
        return d > Date() ? "Sortie le \(s)" : "Sorti le \(s)"
    }

    private func score(_ p: GamePage?) -> (ScoreBadge.Score, String)? {
        if let m = p?.info.metacritic ?? game.metacritic { return (.init(value: "\(m)", tone: Games.tone(metacritic: m)), "Metacritic") }
        let r = p?.info.rating ?? game.rating, n = p?.info.ratings ?? game.ratings
        if let r, n >= 5 { return (.init(value: Fmt.n(r), tone: Games.tone(rating: r)), "Joueurs · \(n) avis") }
        return nil
    }

    private func facts(_ p: GamePage) -> some View {
        let rows: [(String, String)] = [
            ("Développeur", p.info.developers.prefix(3).joined(separator: ", ")),
            ("Éditeur", p.info.publishers.prefix(3).joined(separator: ", ")),
            ("Genres", p.info.genres.map(Games.genre).joined(separator: ", ")),
            ("Plateformes", p.platforms.joined(separator: ", ")),
        ].filter { !$0.1.isEmpty }
        return FactsCard(rows: rows)
    }
}

// MARK: - morceaux communs

struct GameChips: View {
    let info: GameInfo
    var trailers: Bool
    var body: some View {
        FlowLayout(spacing: 6) {
            if let e = info.esrb { InfoChip(symbol: "figure.2.and.child.holdinghands", label: Games.esrb(e)) }
            if let h = info.playtime { InfoChip(symbol: "clock", label: "En moyenne \(h) h de jeu") }
            if trailers, !info.trailers.isEmpty { InfoChip(symbol: "play.rectangle.fill", label: Fmt.plural(info.trailers.count, "bande-annonce", "bandes-annonces")) }
        }
    }
}

struct FactsCard: View {
    @Environment(\.pal) private var pal
    let rows: [(String, String)]
    var body: some View {
        if !rows.isEmpty {
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(rows, id: \.0) { r in
                        HStack(alignment: .firstTextBaseline) {
                            Text(r.0).font(.m(13, .semibold)).foregroundStyle(pal.text2).frame(width: 104, alignment: .leading)
                            Text(r.1).font(.m(14, .bold)).foregroundStyle(pal.text)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }
}

struct AboutCard: View {
    @Environment(\.pal) private var pal
    let info: GameInfo
    var credits = true
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "À propos du jeu")
            if !info.description.isEmpty {
                Text(info.description).font(.m(14, .medium)).foregroundStyle(pal.text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            if credits {
                FactsCard(rows: [
                    ("Développeur", info.developers.prefix(2).joined(separator: ", ")),
                    ("Éditeur", info.publishers.prefix(2).joined(separator: ", ")),
                    ("Sortie", info.released.flatMap(Games.longDate) ?? ""),
                    ("Avis des joueurs", info.rating.map { "\(Fmt.n($0)) / 5" } ?? ""),
                ].filter { !$0.1.isEmpty })
            }
            let links = [info.rawgURL.map { ("RAWG", $0) }, info.wikipediaURL.map { ("Wikipédia", $0) }].compactMap { $0 }
            if !links.isEmpty {
                HStack(spacing: 10) {
                    Text("Infos :").font(.m(12, .semibold)).foregroundStyle(pal.text3)
                    ForEach(links, id: \.0) { l in
                        if let u = URL(string: l.1) { Link(l.0, destination: u).font(.m(12, .bold)).foregroundStyle(pal.accentText) }
                    }
                }
            }
        }
    }
}

/// Bandes-annonces : sur l'iPhone, elles s'ouvrent dans l'appli YouTube ; on peut aussi les lancer sur une Apple TV.
struct TrailerStrip: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.openURL) private var openURL
    let ids: [String]
    @State private var picked: String?
    @State private var sent: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(ids, id: \.self) { id in
                        Button { picked = id } label: {
                            GameArt(url: Games.youtubeThumb(id), symbol: "play.rectangle").frame(width: 240, height: 135)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay {
                                    Image(systemName: "play.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                                        .frame(width: 54, height: 54).background(.black.opacity(0.55), in: Circle())
                                }
                        }.buttonStyle(PressStyle())
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .padding(.horizontal, -20)
            if let sent { Text("Envoyée sur l'\(sent) : elle s'ouvre dans YouTube.").font(.m(12, .semibold)).foregroundStyle(pal.text2) }
        }
        .confirmationDialog("Bande-annonce", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), titleVisibility: .visible, presenting: picked) { id in
            Button("Regarder sur l'iPhone") { if let u = Games.youtubeWatch(id) { openURL(u) } }
            ForEach(HomeConfig.appleTVs, id: \.media) { tv in
                Button("Sur l'\(tv.name)") { store.playTrailer(on: tv.media, id); sent = tv.name }
            }
            Button("Annuler", role: .cancel) {}
        }
    }
}

/// Captures : bande horizontale, plein écran au toucher.
struct ShotStrip: View {
    let thumbs: [String]
    let large: [String]
    @State private var open: Int?
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(thumbs.enumerated()), id: \.offset) { i, t in
                    Button { open = i } label: {
                        GameArt(url: URL(string: t), symbol: "photo").frame(width: 200, height: 125).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }.buttonStyle(PressStyle())
                }
            }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .padding(.horizontal, -20)
        .fullScreenCover(item: Binding(get: { open.map { ShotIndex(id: $0) } }, set: { open = $0?.id })) { s in
            ShotViewer(urls: large, index: s.id)
        }
    }
    private struct ShotIndex: Identifiable { let id: Int }
}

struct ShotViewer: View {
    @Environment(\.dismiss) private var dismiss
    let urls: [String]
    @State var index: Int
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(urls.enumerated()), id: \.offset) { i, u in
                    AsyncImage(url: URL(string: u)) { $0.resizable().scaledToFit() } placeholder: { ProgressView().tint(.white) }
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .ignoresSafeArea()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(.white.opacity(0.18), in: Circle())
            }
            .padding(16)
        }
    }
}
