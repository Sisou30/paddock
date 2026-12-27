import SwiftUI
import UIKit

/// Onglet Loisirs › Jeux : mode jeu (la console sur le projecteur), la PS5, les jeux à venir et les mieux notés.
struct GamingScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Binding var sheet: Sheet?
    @State private var showConsole = false
    @State private var page: ListedGame?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Columns(most: 2) {
                ModeBar(game: true)
                ConsoleCard { showConsole = true }
            }
            if store.hasRawgKey {
                let now = Date()
                ShelfRow(title: "Bientôt sur PS5", games: Games.pickUpcoming(store.shelves?.upcoming ?? [], now: now), empty: shelfEmpty,
                         label: { g in g.tba || g.released == nil ? "Date à venir" : Games.longDate(g.released!) ?? "" }, score: { _ in nil }, open: { page = $0 })
                ShelfRow(title: "Les mieux notés par les joueurs", subtitle: "12 derniers mois", games: Games.pickBestRated(store.shelves?.bestRated ?? []), empty: shelfEmpty,
                         label: { g in "\(g.ratings) avis" }, score: { g in
                             g.metacritic.map { ScoreBadge.Score(value: "\($0)", tone: Games.tone(metacritic: $0)) }
                                 ?? g.rating.map { ScoreBadge.Score(value: Fmt.n($0), tone: Games.tone(rating: $0)) }
                         }, open: { page = $0 })
            } else {
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Jeux à venir et mieux notés").font(.m(16, .bold)).foregroundStyle(pal.text)
                        Text("La clé RAWG (gratuite, sur rawg.io) se règle une seule fois pour tous les appareils, dans paddock.yaml sur Home Assistant (gaming → rawgKey). Les listes, les fiches, les notes et les captures apparaîtront ici.")
                            .font(.m(13, .medium)).foregroundStyle(pal.text2)
                    }
                }
            }
        }
        .task(id: store.conn == .connected) {
            await store.loadShelves()
            if let t = store.ps5.game?.title ?? store.gameSessions.last?.title { await store.loadGameInfo(t) }
        }
        .sheet(isPresented: $showConsole) { styled(ConsoleSheet()) }
        .sheet(item: $page) { g in styled(GamePageSheet(game: g)) }
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.string(forKey: "gameSheet") == "console" { showConsole = true }
            debugPage()
            #endif
        }
        .onChange(of: store.shelves?.at) { _, _ in debugPage() }
    }

    /// tests simulateur : `-gameSheet page` ouvre la fiche du premier jeu à venir
    private func debugPage() {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "gameSheet") == "page", page == nil { page = Games.pickUpcoming(store.shelves?.upcoming ?? [], now: Date()).dropFirst().first }
        #endif
    }

    private var shelfEmpty: String { store.shelvesError ? "Liste indisponible pour le moment." : "Chargement…" }

    private func styled<V: View>(_ v: V) -> some View {
        v.environment(\.pal, pal).environment(store)
            .presentationDetents([.large]).sheetGround(pal)
    }
}

/// Mode cinéma / mode jeu, en une ligne (même bouton : le mode cinéma allume aussi la console sur le projecteur).
struct ModeBar: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    var game = false

    private var steps: [Bool] {
        let salonDark = ["living", "tv"].compactMap { id in HomeConfig.lights.first { $0.id == id } }.allSatisfy { !store.isOn($0.entity) }
        return [salonDark, store.screenDown, store.projectorOn, store.isOn(HomeConfig.amp)]
    }

    var body: some View {
        let on = store.isOn(HomeConfig.cinema)
        let done = steps.filter { $0 }.count
        Button { store.toggleCinema() } label: {
            HStack(spacing: 14) {
                IconCircle(symbol: game ? "gamecontroller.fill" : "film.fill", size: 46, bg: on ? pal.onAccent : pal.control, fg: on ? pal.accent : pal.text)
                VStack(alignment: .leading, spacing: 1) {
                    Text(game ? "Mode jeu" : "Mode cinéma").font(.m(18, .bold)).foregroundStyle(on ? pal.onAccent : pal.text)
                    Text(on ? "Activé · \(done)/4 prêts" : "Lumières tamisées, écran, projecteur, ampli")
                        .font(.m(13, .medium)).foregroundStyle(on ? pal.onAccent.opacity(0.75) : pal.text2).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                Text(on ? "Arrêter" : "Lancer").font(.m(14, .bold)).foregroundStyle(on ? pal.onAccent : pal.text)
                    .padding(.horizontal, 14).frame(height: 36).background(on ? pal.onAccent.opacity(0.12) : pal.control, in: Capsule())
            }
            .padding(12)
            .background(on ? pal.accent : pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.98))
    }
}

// MARK: - console

private func statusOf(_ c: GameConsole, _ pal: Palette) -> (String, Color) {
    if c.power == .standby { return ("En veille", pal.coral) }
    if c.status == .online || c.power == .on { return ("En ligne", pal.green) }
    if c.status == .away { return ("Absent", pal.accent) }
    if c.status == .app { return ("Sur l'appli", pal.accent) }
    return ("Hors ligne", pal.text3)
}

struct StatusPill: View {
    @Environment(\.pal) private var pal
    let label: String, color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.m(13, .bold)).foregroundStyle(pal.text)
        }
        .padding(.horizontal, 12).frame(height: 30).background(pal.control, in: Capsule())
    }
}

/// Ce que montre la console : le jeu en cours, sinon la dernière partie.
struct GameFocus {
    let title: String?
    let kicker: String
    let active: Bool
    let detail: String?
    let session: GameSession?

    @MainActor init(_ store: HomeStore, now: Date) {
        let c = store.ps5, sessions = store.gameSessions
        let week = { (t: String) in Games.playtime(sessions, from: now.addingTimeInterval(-7 * 86400), now: now, title: t) }
        if let g = c.game {
            let cur = sessions.last { $0.title == g.title }
            title = g.title; active = true; session = cur
            kicker = (cur?.start ?? g.since).map { "En jeu · \(Games.since($0, now: now))" } ?? "En jeu"
            detail = week(g.title) > 0 ? "\(Games.hm(week(g.title))) sur 7 jours" : nil
        } else if let last = sessions.last {
            title = last.title; active = false; session = last
            kicker = last.end.map { "Dernier jeu · \(Games.when($0, now: now))" } ?? "Dernier jeu"
            let d = last.duration(now)
            detail = [Games.hm(d), week(last.title) > d ? "\(Games.hm(week(last.title))) sur 7 jours" : nil].compactMap { $0 }.joined(separator: " · ")
        } else {
            title = nil; active = false; session = nil; kicker = "Dernier jeu"
            detail = "Lance un jeu sur la PS5 : il apparaîtra ici."
        }
    }
}

struct ConsoleCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    var open: () -> Void

    var body: some View {
        let c = store.ps5, now = Date()
        let f = GameFocus(store, now: now)
        let info = f.title.flatMap { store.gameInfos[$0] }
        let (label, color) = statusOf(c, pal)
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(HomeConfig.PS5.name).font(.m(20, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    StatusPill(label: label, color: color)
                }
                Button(action: open) {
                    HStack(spacing: 14) {
                        GameArt(url: f.title.flatMap { store.gameCover($0, live: c.game?.picture) }).frame(width: 92, height: 92)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(f.kicker).font(.m(12, .bold)).foregroundStyle(f.active ? pal.accentText : pal.text2)
                            Text(f.title ?? "Aucune partie récente").font(.m(18, .bold)).foregroundStyle(pal.text).lineLimit(2)
                            if let d = f.detail, !d.isEmpty { Text(d).font(.m(13, .medium)).foregroundStyle(pal.text2).lineLimit(2) }
                        }
                        Spacer(minLength: 0)
                        VStack(spacing: 8) {
                            if let m = info?.metacritic { ScoreBadge(score: .init(value: "\(m)", tone: Games.tone(metacritic: m))) }
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(pal.text3)
                        }
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(PressStyle(scale: 0.98))
                HStack(spacing: 10) {
                    if !c.onlineId.isEmpty {
                        GameArt(url: store.imageURL(c.avatar), symbol: "person.fill").frame(width: 34, height: 34).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 0) {
                            Text(c.onlineId).font(.m(14, .bold)).foregroundStyle(pal.text).lineLimit(1)
                            Text(accountDetail(c, now)).font(.m(12, .medium)).foregroundStyle(pal.text2).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    let awake = c.power == .on
                    Button { store.ps5Power(!awake) } label: {
                        Label(awake ? "Mettre en veille" : "Allumer la \(HomeConfig.PS5.name)", systemImage: awake ? "moon.zzz.fill" : "power")
                            .lineLimit(1).fixedSize()
                            .font(.m(14, .bold)).foregroundStyle(awake ? pal.text : pal.onAccent)
                            .padding(.horizontal, 14).frame(height: 40).background(awake ? pal.control : pal.accent, in: Capsule())
                    }.buttonStyle(PressStyle())
                }
            }
        }
        .task(id: f.title) { if let t = f.title { await store.loadGameInfo(t) } }
    }

    private func accountDetail(_ c: GameConsole, _ now: Date) -> String {
        let d = [c.level.map { "Niveau \(Int($0))" }, c.plus ? "PlayStation Plus" : nil].compactMap { $0 }.joined(separator: " · ")
        return !d.isEmpty ? d : c.lastOnline.map { "Vu il y a \(Games.since($0, now: now))" } ?? ""
    }
}

// MARK: - listes

struct ShelfRow: View {
    @Environment(\.pal) private var pal
    let title: String
    var subtitle: String? = nil
    let games: [ListedGame]
    let empty: String
    let label: (ListedGame) -> String
    let score: (ListedGame) -> ScoreBadge.Score?
    let open: (ListedGame) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: title, sub: subtitle)
            if games.isEmpty {
                Text(empty).font(.m(13, .medium)).foregroundStyle(pal.text2).padding(.vertical, 8)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(games) { g in
                            Button { open(g) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    GameArt(url: g.image.flatMap(URL.init(string:))).frame(width: 190, height: 118)
                                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        .overlay(alignment: .topTrailing) { if let s = score(g) { ScoreBadge(score: s).padding(8) } }
                                    Text(g.name).font(.m(14, .bold)).foregroundStyle(pal.text).lineLimit(1)
                                    Text(label(g)).font(.m(12, .medium)).foregroundStyle(pal.text2).lineLimit(1)
                                }
                                .frame(width: 190, alignment: .leading)
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .padding(.horizontal, -16)
            }
        }
    }
}

// MARK: - petits éléments

struct ScoreBadge: View {
    @Environment(\.pal) private var pal
    struct Score { let value: String; let tone: Games.Tone }
    let score: Score
    var body: some View {
        Text(score.value).font(.m(14, .heavy)).tnum().foregroundStyle(Color(hex: 0x1B1A17))
            .frame(minWidth: 36, minHeight: 30).padding(.horizontal, 4)
            .background(color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
    private var color: Color { switch score.tone { case .good: pal.green; case .mixed: pal.accent; case .bad: pal.coral } }
}

struct InfoChip: View {
    @Environment(\.pal) private var pal
    let symbol: String, label: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
            Text(label).font(.m(13, .semibold))
        }
        .foregroundStyle(pal.text2).padding(.horizontal, 10).frame(height: 30).background(pal.control, in: Capsule())
    }
}

/// Image de jeu (fichier gardé sur l'iPhone ou adresse web), rayures en attendant.
struct GameArt: View {
    @Environment(\.pal) private var pal
    let url: URL?
    var symbol = "gamecontroller.fill"
    var body: some View {
        Color.clear.overlay {
            ZStack {
                Stripes(a: pal.control, b: pal.stripe)
                Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(pal.text3)
                if let url {
                    if url.isFileURL { if let img = UIImage(contentsOfFile: url.path) { Image(uiImage: img).resizable().scaledToFill() } }
                    else { AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
                }
            }
        }
        .clipped()
    }
}
