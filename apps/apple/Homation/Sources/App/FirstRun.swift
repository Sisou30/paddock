import SwiftUI

/// What the app shows until there is a home: the welcome of a new install, the connection under way or failing,
/// and the three ways Home Assistant can be without settings for Paddock. Each one says what to do next.
struct FirstRun: View {
    let blocker: HomeStore.Blocker
    @Binding var sheet: Sheet?
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.openURL) private var openURL
    @State private var trying = false
    /// before the first sign-in: the screen that asks for the home network
    @State private var networkStep = false
    @State private var access = LocalNetworkAccess()

    private static let guide = URL(string: "https://github.com/paduction/paddock/blob/main/docs/fr/install.md")!
    private static let example = URL(string: "https://github.com/paduction/paddock/blob/main/paddock.example.yaml")!

    var body: some View {
        Group {
            if blocker == .welcome && networkStep {
                NetworkStep(access: access, done: signIn)
            } else {
                main
            }
        }
        #if DEBUG
        // screenshots: `-networkStep YES` opens the step, `-networkAsk YES` also starts the search
        .onAppear {
            if UserDefaults.standard.bool(forKey: "networkStep") { networkStep = true }
            if UserDefaults.standard.bool(forKey: "networkAsk") { access.request() }
        }
        #endif
    }

    /// Sign in: first the home network (once on this device), then the sign-in sheet, filled in with the
    /// Home Assistant found on the network if there is one.
    private func startSignIn() {
        if LocalNetworkAccess.asked { sheet = .settings } else { networkStep = true }
    }

    private func signIn() {
        LocalNetworkAccess.asked = true
        access.stop()
        if let found = access.found { store.localURL = found.url }
        networkStep = false
        sheet = .settings
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 14) {
            if blocker == .connecting {
                ProgressView().controlSize(.large).tint(pal.accent).frame(width: 52, height: 52)
            } else {
                IconCircle(symbol: icon, size: 52, bg: pal.accent, fg: pal.onAccent)
            }
            Text(title).font(.m(22, .bold)).foregroundStyle(pal.text).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.m(15, .medium)).lineSpacing(3).foregroundStyle(pal.text2).fixedSize(horizontal: false, vertical: true)
            if case .settings(.invalid(let message)) = blocker {
                Text(message).font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(pal.text)
                    .textSelection(.enabled)
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            if !steps.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, s in step(i + 1, s) }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            actions
        }
        .padding(.top, 24)
    }

    // MARK: - what each case says

    private var icon: String {
        switch blocker {
        case .welcome: "house.fill"
        case .connecting: "antenna.radiowaves.left.and.right"
        case .unreachable: "wifi.exclamationmark"
        case .refused: "lock.fill"
        case .settings(.noIntegration): "puzzlepiece.extension.fill"
        case .settings(.noFile): "doc.badge.plus"
        case .settings(.invalid): "exclamationmark.triangle.fill"
        }
    }

    private var title: String {
        switch blocker {
        case .welcome: "Ta maison, depuis ton iPhone"
        case .connecting: "Connexion à Home Assistant…"
        case .unreachable: "Home Assistant ne répond pas"
        case .refused: "Home Assistant a refusé la connexion"
        case .settings(.noIntegration): "L'intégration Paddock n'est pas installée"
        case .settings(.noFile): "Il manque le fichier paddock.yaml"
        case .settings(.invalid): "paddock.yaml contient une erreur"
        }
    }

    private var text: String {
        switch blocker {
        case .welcome:
            "Paddock affiche ton Home Assistant : lumières, volets, caméras, énergie… tels que les décrit ton fichier paddock.yaml, le même que pour la tablette murale. Il faut l'intégration Paddock dans Home Assistant (avec HACS)."
        case .connecting:
            "Ça ne prend en général que quelques secondes."
        case .unreachable(let why):
            "\(why). Vérifie que l'iPhone est sur le réseau de la maison et que l'adresse est la bonne. Hors de chez toi, il faut une adresse externe en https."
        case .refused:
            "Le jeton de cet iPhone n'est plus accepté : il a peut-être été révoqué dans ton profil Home Assistant. Reconnecte-toi."
        case .settings(.noIntegration):
            "La connexion fonctionne, mais ce Home Assistant ne connaît pas Paddock. L'app affiche ce que décrit le fichier paddock.yaml, et c'est l'intégration Paddock qui le transmet aux appareils connectés."
        case .settings(.noFile):
            "L'intégration Paddock est là, mais elle ne trouve pas paddock.yaml à côté de configuration.yaml."
        case .settings(.invalid):
            "Home Assistant a trouvé le fichier, mais il ne peut pas être lu. Corrige-le, puis touche Réessayer : pas besoin de redémarrer Home Assistant."
        }
    }

    private var steps: [String] {
        switch blocker {
        case .settings(.noIntegration): [
            "Dans HACS, ajoute le dépôt github.com/paduction/paddock (type Intégration) et installe Paddock.",
            "Ajoute-la dans Paramètres → Appareils et services, puis redémarre Home Assistant.",
            "Place ton fichier paddock.yaml à côté de configuration.yaml, puis reviens ici.",
        ]
        case .settings(.noFile): [
            "Pars de paddock.example.yaml, dans le dépôt Paddock.",
            "Remplace les entités de l'exemple par celles de ta maison.",
            "Enregistre-le à côté de configuration.yaml, puis touche Réessayer.",
        ]
        default: []
        }
    }

    @ViewBuilder private var actions: some View {
        switch blocker {
        case .welcome:
            primary("Se connecter à Home Assistant", "person.badge.key.fill") { startSignIn() }
            secondary("Essayer la démo", "sparkles") { store.startDemo() }
            Text("La démo montre une maison d'exemple, sans serveur. Rien ne quitte ton iPhone.")
                .font(.m(12, .medium)).foregroundStyle(pal.text3).frame(maxWidth: .infinity)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        case .connecting:
            secondary("Réglages de connexion", "gearshape.fill") { sheet = .settings }
        case .unreachable:
            primary("Réessayer", "arrow.clockwise") { store.client.restart() }
            secondary("Réglages de connexion", "gearshape.fill") { sheet = .settings }
        case .refused:
            primary("Se reconnecter", "person.badge.key.fill") { sheet = .settings }
        case .settings(let problem):
            switch problem {
            case .noIntegration: primary("Voir le guide d'installation", "book.fill") { openURL(Self.guide) }
            case .noFile: primary("Voir le fichier d'exemple", "doc.text.fill") { openURL(Self.example) }
            case .invalid: EmptyView()
            }
            secondary(trying ? "Vérification…" : "Réessayer", "arrow.clockwise", filled: problem.isInvalid) {
                trying = true
                Task { await store.loadPaddockConfig(); trying = false }
            }
            .disabled(trying)
            Button("Essayer la démo en attendant") { store.startDemo() }
                .font(.m(14, .bold)).foregroundStyle(pal.text2).frame(maxWidth: .infinity).padding(.top, 2)
        }
    }

    // MARK: - parts

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.m(13, .heavy)).foregroundStyle(pal.onAccent).frame(width: 24, height: 24).background(pal.accent, in: Circle())
            Text(text).font(.m(15, .medium)).foregroundStyle(pal.text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func primary(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.m(15, .bold)).foregroundStyle(pal.onAccent)
                .frame(maxWidth: .infinity, minHeight: 50).background(pal.accent, in: Capsule())
        }.buttonStyle(PressStyle(scale: 0.97))
    }

    private func secondary(_ title: String, _ symbol: String, filled: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.m(15, .bold)).foregroundStyle(filled ? pal.onAccent : pal.text)
                .frame(maxWidth: .infinity, minHeight: 50).background(filled ? pal.accent : pal.control, in: Capsule())
        }.buttonStyle(PressStyle(scale: 0.97))
    }
}

private extension HomeStore.ConfigProblem {
    var isInvalid: Bool { if case .invalid = self { true } else { false } }
}

/// Above every screen while the demo is on: it is not a real home, and the way out.
struct DemoBanner: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text("Démo").font(.m(14, .bold)).foregroundStyle(pal.text)
                Text("Une maison d'exemple, rien n'est réel").font(.m(12, .medium)).foregroundStyle(pal.text2)
            }
            Spacer(minLength: 8)
            Button("Quitter") { store.leaveDemo() }
                .font(.m(13, .bold)).foregroundStyle(pal.onAccent)
                .padding(.horizontal, 14).frame(height: 32).background(pal.accent, in: Capsule())
                .buttonStyle(PressStyle(scale: 0.95))
        }
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8)
        .background(pal.surface, in: Capsule())
        .padding(.bottom, 12)
    }
}

/// Before the first sign-in: Home Assistant is on the home network, and iOS asks before the app may reach it.
/// Continuer makes iOS ask now (not in the middle of the sign-in), then opens the sign-in.
private struct NetworkStep: View {
    let access: LocalNetworkAccess
    let done: () -> Void
    @Environment(\.pal) private var pal
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var waited = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IconCircle(symbol: access.state == .denied ? "wifi.slash" : "wifi.router", size: 52, bg: access.state == .denied ? pal.coral : pal.accent, fg: pal.onAccent)
            Text(access.state == .denied ? "L'accès au réseau local est refusé" : "Home Assistant est sur le réseau de ta maison")
                .font(.m(22, .bold)).foregroundStyle(pal.text).fixedSize(horizontal: false, vertical: true)
            Text(access.state == .denied
                 ? "Sans cet accès, Paddock ne peut pas joindre Home Assistant à la maison. Active « Réseau local » dans Réglages › Paddock, puis reviens ici."
                 : "Pour le joindre, Paddock a besoin de l'accès au réseau local. iOS va te poser la question : réponds « Autoriser ». Tu pourras changer d'avis dans Réglages › Paddock.")
                .font(.m(15, .medium)).lineSpacing(3).foregroundStyle(pal.text2).fixedSize(horizontal: false, vertical: true)
            if let found = access.found {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(pal.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Trouvé : \(found.name)").font(.m(15, .bold)).foregroundStyle(pal.text)
                        Text(found.url).font(.m(13, .medium)).foregroundStyle(pal.text2)
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            switch access.state {
            case .idle:
                button("Continuer", "arrow.right", filled: true) {
                    access.request()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { waited = true }
                }
            case .asking:
                HStack(spacing: 10) {
                    ProgressView().tint(pal.accent)
                    Text("Réponds à la question d'iOS…").font(.m(14, .semibold)).foregroundStyle(pal.text2)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
                // nothing on the network announces itself: after the answer, the person goes on by hand
                if waited { button("Continuer", "arrow.right", filled: true, done) }
            case .granted:
                button("Continuer", "arrow.right", filled: true, done)
            case .denied:
                button("Ouvrir les Réglages", "gearshape.fill", filled: true) {
                    if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
                }
                button("Réessayer", "arrow.clockwise", filled: false) { access.request() }
                Button("Continuer quand même (adresse https)") { done() }
                    .font(.m(13, .bold)).foregroundStyle(pal.text3).frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 24)
        // back from the Settings: ask again
        .onChange(of: phase) { _, p in if p == .active, access.state == .denied { access.request() } }
        // found at home: straight on to the sign-in, already filled in
        .onChange(of: access.found?.url) { _, url in
            if url != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { done() } }
        }
    }

    private func button(_ title: String, _ symbol: String, filled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.m(15, .bold)).foregroundStyle(filled ? pal.onAccent : pal.text)
                .frame(maxWidth: .infinity, minHeight: 50).background(filled ? pal.accent : pal.control, in: Capsule())
        }.buttonStyle(PressStyle(scale: 0.97))
    }
}

/// Above every screen while the home shown is only the last one seen: what is wrong, and what to do.
struct StatusBanner: View {
    let warning: HomeStore.Warning
    @Binding var sheet: Sheet?
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @State private var open = false
    @State private var trying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(pal.coral)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.m(14, .bold)).foregroundStyle(pal.text)
                    Text(warning == .outdated ? "Certaines fonctions peuvent manquer" : "Dernière version connue affichée").font(.m(12, .medium)).foregroundStyle(pal.text2)
                    // why each address failed (home, outside), so that the fix is in the banner
                    if warning == .unreachable, let why = store.conn.detail ?? store.lastFailure {
                        Text(why).font(.m(12, .medium)).foregroundStyle(pal.text).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    }
                }
                Spacer(minLength: 8)
                Button(buttonTitle, action: act)
                    .font(.m(13, .bold)).foregroundStyle(pal.text)
                    .padding(.horizontal, 14).frame(height: 32).background(pal.control, in: Capsule())
                    .buttonStyle(PressStyle(scale: 0.95)).disabled(trying)
            }
            if open, warning == .outdated {
                Text("Cette app attend l'intégration Paddock \(HomeConfig.minIntegration) ou plus\(store.integrationVersion.map { " (installée : \($0))" } ?? ""). Mets-la à jour dans HACS, puis redémarre Home Assistant.")
                    .font(.m(13, .medium)).foregroundStyle(pal.text).fixedSize(horizontal: false, vertical: true)
            }
            if open, case .settings(let problem) = warning {
                Text(detail(problem)).font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(pal.text)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Button(trying ? "Vérification…" : "Réessayer") { retry() }
                    .font(.m(13, .bold)).foregroundStyle(pal.onAccent)
                    .padding(.horizontal, 14).frame(height: 32).background(pal.accent, in: Capsule())
                    .buttonStyle(PressStyle(scale: 0.95)).disabled(trying)
            }
        }
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(pal.coral.opacity(0.45), lineWidth: 1))
        .padding(.bottom, 12)
        .animation(.easeOut(duration: 0.2), value: open)
    }

    private var icon: String {
        switch warning {
        case .unreachable: "wifi.exclamationmark"
        case .refused: "lock.fill"
        case .settings: "exclamationmark.triangle.fill"
        case .outdated: "arrow.down.circle.fill"
        }
    }

    private var title: String {
        switch warning {
        case .unreachable: "Maison injoignable"
        case .refused: "Connexion refusée"
        case .settings(.noIntegration): "Intégration Paddock absente"
        case .settings(.noFile): "paddock.yaml introuvable"
        case .settings(.invalid): "paddock.yaml contient une erreur"
        case .outdated: "Intégration Paddock à mettre à jour"
        }
    }

    private var buttonTitle: String {
        switch warning {
        case .unreachable: trying ? "…" : "Réessayer"
        case .refused: "Se reconnecter"
        case .settings, .outdated: open ? "Masquer" : "Détails"
        }
    }

    private func detail(_ problem: HomeStore.ConfigProblem) -> String {
        switch problem {
        case .noIntegration: "Home Assistant ne connaît plus la commande paddock/config : l'intégration a été retirée ou n'est pas chargée."
        case .noFile: "L'intégration ne trouve plus paddock.yaml à côté de configuration.yaml."
        case .invalid(let message): message
        }
    }

    private func act() {
        switch warning {
        case .unreachable:
            trying = true; store.client.restart()
            Task { try? await Task.sleep(for: .seconds(3)); trying = false }
        case .refused: sheet = .settings
        case .settings, .outdated: open.toggle()
        }
    }

    private func retry() {
        trying = true
        Task { await store.loadPaddockConfig(); trying = false }
    }
}
