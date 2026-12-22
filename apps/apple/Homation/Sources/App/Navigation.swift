import SwiftUI

/// Every screen of the app, by the ids paddock.yaml and the tablet use (navigation.phone, navigation.more).
enum Screen: String, CaseIterable, Identifiable {
    case home, lights, covers, heating, cinema, gaming, music, energy, outdoor, cleaning, cameras, automations
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: "Accueil"; case .lights: "Éclairage"; case .covers: "Volets"; case .heating: "Chauffage"
        case .cinema: "Cinéma"; case .gaming: "Jeux"; case .music: "Musique"; case .energy: "Énergie"
        case .outdoor: "Extérieur"; case .cleaning: "Ménage"; case .cameras: "Caméras"; case .automations: "Automatisations"
        }
    }
    /// shorter, for the bar
    var short: String { self == .automations ? "Autos" : title }
    var symbol: String {
        switch self {
        case .home: "house.fill"; case .lights: "lightbulb.fill"; case .covers: "blinds.horizontal.closed"; case .heating: "thermometer.medium"
        case .cinema: "film.fill"; case .gaming: "gamecontroller.fill"; case .music: "music.note"; case .energy: "bolt.fill"
        case .outdoor: "tree.fill"; case .cleaning: "bubbles.and.sparkles.fill"; case .cameras: "video.fill"; case .automations: "clock.arrow.2.circlepath"
        }
    }

    /// The screens this home has settings for, in the usual order (as on the tablet); hidden ones left out.
    static var available: [Screen] {
        allCases.filter { s in
            guard !HomeConfig.navHidden.contains(s.rawValue) else { return false }
            switch s {
            case .home: return true
            case .lights: return HomeConfig.hasLights
            case .covers: return HomeConfig.hasCovers
            case .heating: return HomeConfig.hasHeating
            case .cinema: return HomeConfig.hasCinema
            case .gaming: return HomeConfig.hasGaming
            case .music: return HomeConfig.hasMusic
            case .energy: return HomeConfig.hasEnergy
            case .outdoor: return HomeConfig.hasOutdoor
            case .cleaning: return HomeConfig.hasCleaning
            case .cameras: return HomeConfig.hasCameras
            case .automations: return HomeConfig.automationsEnabled && HomeConfig.loaded
            }
        }
    }
}

/// The phone's bar: the tabs (as many as the home wants), then Plus. Same rules as the tablet's `navigation()`
/// (packages/core/src/domain/navigation.ts).
enum PhoneBar {
    /// Without navigation.phone: this many tabs. Also how many share the bar's width before it scrolls.
    static let tabs = 4

    /// `saved`: the tabs chosen on a phone of the home (kept by the integration), else paddock.yaml, else the first four.
    static func pinned(saved: [String]?) -> [Screen] {
        let all = Screen.available
        let wanted = saved ?? (HomeConfig.navPhone.isEmpty ? all.prefix(tabs).map(\.rawValue) : HomeConfig.navPhone)
        var seen = Set<String>()
        let pinned = wanted.compactMap { id in all.first { $0.rawValue == id && seen.insert(id).inserted } }
        return pinned.isEmpty ? Array(all.prefix(1)) : Array(pinned)
    }

    /// Behind Plus: the others, in the order of navigation.more, then the usual order.
    static func more(pinned: [Screen]) -> [Screen] {
        let rest = Screen.available.filter { !pinned.contains($0) }
        let first = HomeConfig.navMore.compactMap { id in rest.first { $0.rawValue == id } }
        return first + rest.filter { !first.contains($0) }
    }
}

extension HomeStore {
    var phonePinned: [Screen] { PhoneBar.pinned(saved: navPhone) }

    /// At each connection: the tabs chosen on a phone of the home, live. An older integration: paddock.yaml alone.
    func subscribeNavigation() async {
        // the demo home: the tabs can be tried, kept on this phone only until the demo ends
        if demo { navEditable = true; return }
        do {
            try await client.subscribe(["type": "paddock/navigation/subscribe"]) { [weak self] event in
                guard let self else { return }
                let view = event
                self.navPhone = view["phone"] as? [String]
                self.navEditable = true
            }
        } catch { navEditable = false }
    }

    /// New tabs for every phone of the home (nil: back to paddock.yaml). Shown at once.
    func savePhoneTabs(_ screens: [Screen]?) {
        let before = navPhone
        navPhone = screens?.map(\.rawValue)
        if demo { return }
        Task {
            do { _ = try await client.send(["type": "paddock/navigation/save", "phone": screens.map { $0.map(\.rawValue) as Any } ?? NSNull()]) }
            catch { navPhone = before }
        }
    }
}

/// Plus: the other screens, and "Modifier" to choose the tabs.
struct PlusSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    @Binding var screen: Screen
    @State private var editing = false

    var body: some View {
        let pinned = store.phonePinned
        let more = PhoneBar.more(pinned: pinned)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(editing ? "Dans la barre" : "Autres écrans").font(.m(22, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    if store.navEditable {
                        Button { withAnimation(.snappy) { editing.toggle() } } label: {
                            Text(editing ? "Terminé" : "Modifier").font(.m(14, .bold)).foregroundStyle(pal.text)
                                .padding(.horizontal, 16).frame(height: 38).background(pal.control, in: Capsule())
                        }.buttonStyle(PressStyle())
                    }
                }
                if editing {
                    ForEach(Array(pinned.enumerated()), id: \.element) { i, s in
                        HStack(spacing: 10) {
                            Image(systemName: s.symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(pal.text).frame(width: 24)
                            Text(s.title).font(.m(15, .bold)).foregroundStyle(pal.text).lineLimit(1)
                            Spacer(minLength: 4)
                            small("chevron.up", "Monter", enabled: i > 0) { move(pinned, i, -1) }
                            small("chevron.down", "Descendre", enabled: i < pinned.count - 1) { move(pinned, i, 1) }
                            small("minus", "Retirer de la barre", enabled: pinned.count > 1) { store.savePhoneTabs(pinned.filter { $0 != s }) }
                        }
                        .padding(.leading, 14).padding(.trailing, 4).frame(height: 48)
                        .background(pal.control, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    Text("AUTRES ÉCRANS").font(.m(12, .heavy)).foregroundStyle(pal.text3).padding(.top, 4)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(more) { s in
                        Button {
                            if editing { store.savePhoneTabs(pinned + [s]) } else { screen = s; dismiss() }
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: s.symbol).font(.system(size: 22, weight: .semibold))
                                Text(s.title).font(.m(13, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(s == screen && !editing ? pal.onAccent : pal.text)
                            .frame(maxWidth: .infinity).frame(height: editing ? 72 : 92)
                            .background(s == screen && !editing ? pal.accent : pal.control, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                if editing { Image(systemName: "plus.circle.fill").font(.system(size: 17)).foregroundStyle(pal.accentText).padding(7) }
                            }
                        }.buttonStyle(PressStyle(scale: 0.95))
                    }
                }
                if editing {
                    Text(more.isEmpty ? "Tous les écrans sont dans la barre." : "Touchez un écran pour l'ajouter à la barre. Au-delà de quatre, la barre défile sur le côté. Vaut pour tous les téléphones de la maison.")
                        .font(.m(12, .medium)).foregroundStyle(pal.text3).fixedSize(horizontal: false, vertical: true)
                    if store.navPhone != nil {
                        Button { store.savePhoneTabs(nil) } label: {
                            Text("Revenir à paddock.yaml").font(.m(14, .bold)).foregroundStyle(pal.text)
                                .padding(.horizontal, 16).frame(height: 38).background(pal.control, in: Capsule())
                        }.buttonStyle(PressStyle())
                    }
                } else if !store.navEditable {
                    Text("Pour choisir les onglets d'ici, il faut l'intégration Paddock 0.14.0. Sinon : paddock.yaml › navigation.phone.")
                        .font(.m(12, .medium)).foregroundStyle(pal.text3).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func move(_ pinned: [Screen], _ i: Int, _ by: Int) {
        var p = pinned
        p.swapAt(i, i + by)
        store.savePhoneTabs(p)
    }

    private func small(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text2).frame(width: 40, height: 40)
        }
        .buttonStyle(PressStyle(scale: 0.9)).disabled(!enabled).opacity(enabled ? 1 : 0.3).accessibilityLabel(label)
    }
}
