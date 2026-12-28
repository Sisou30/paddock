import SwiftUI
import Charts

struct SheetHeader: View {
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    let title: String
    var sub: String? = nil
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.m(26, .bold)).foregroundStyle(pal.text)
                if let sub { Text(sub).font(.m(13, .semibold)).foregroundStyle(pal.text2) }
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(pal.text)
                    .frame(width: 40, height: 40).background(pal.surface, in: Circle())
            }
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 8)
    }
}

struct WeatherSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    var body: some View {
        let days = store.forecast
        let lo = days.compactMap(\.low).min() ?? 0, hi = days.compactMap(\.high).max() ?? 30
        VStack(spacing: 0) {
            SheetHeader(title: "Météo", sub: "\(days.count) jours")
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(days) { d in
                        HStack(spacing: 12) {
                            Text(Calendar.current.isDateInToday(d.date) ? "Auj." : Fmt.weekdayShort(d.date)).font(.m(15, .bold)).foregroundStyle(pal.text).frame(width: 46, alignment: .leading)
                            Image(systemName: WeatherIcon.symbol(d.condition)).symbolRenderingMode(.multicolor).font(.system(size: 20)).frame(width: 30)
                            Text(d.precipProb.map { $0 >= 20 ? "\(Int($0)) %" : "" } ?? "").font(.m(12, .bold)).foregroundStyle(pal.blueText).frame(width: 40, alignment: .leading)
                            Text(d.low.map { "\(Int($0.rounded()))°" } ?? "").font(.m(15, .semibold)).foregroundStyle(pal.text2).frame(width: 34, alignment: .trailing)
                            GeometryReader { g in
                                let w = g.size.width, span = max(1, hi - lo)
                                let a = ((d.low ?? lo) - lo) / span, b = ((d.high ?? hi) - lo) / span
                                ZStack(alignment: .leading) {
                                    Capsule().fill(pal.bar).frame(height: 6)
                                    Capsule().fill(LinearGradient(colors: [pal.blue, pal.accent], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: max(6, (b - a) * w), height: 6).offset(x: a * w)
                                }.frame(maxHeight: .infinity)
                            }.frame(height: 20)
                            Text(d.high.map { "\(Int($0.rounded()))°" } ?? "").font(.m(15, .bold)).foregroundStyle(pal.text).frame(width: 34, alignment: .trailing)
                        }
                        .padding(.horizontal, 14).frame(height: 54)
                        .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    if days.isEmpty { Text("Prévisions indisponibles").font(.m(15, .medium)).foregroundStyle(pal.text2).padding(30) }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .task { await store.loadForecast() }
    }
}

struct AgendaSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    var body: some View {
        let byDay = Dictionary(grouping: store.events.filter { $0.end > .now }) { Calendar.current.startOfDay(for: max($0.start, Calendar.current.startOfDay(for: .now))) }
        VStack(spacing: 0) {
            SheetHeader(title: "Agenda", sub: "15 prochains jours")
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(byDay.keys.sorted(), id: \.self) { day in
                        Text(Calendar.current.isDateInToday(day) ? "Aujourd'hui" : Calendar.current.isDateInTomorrow(day) ? "Demain" : Fmt.dayLong(day))
                            .font(.m(15, .bold)).foregroundStyle(pal.text2).padding(.top, 10).padding(.leading, 4)
                        ForEach(byDay[day] ?? []) { ev in
                            HStack(alignment: .top, spacing: 14) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ev.allDay ? "Journée" : Fmt.time(ev.start)).font(.m(14, .bold)).foregroundStyle(pal.text)
                                    if !ev.allDay { Text(Fmt.time(ev.end)).font(.m(12, .medium)).foregroundStyle(pal.text3) }
                                }.frame(width: 64, alignment: .leading)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ev.summary).font(.m(16, .bold)).foregroundStyle(pal.text)
                                    if let l = ev.location, !l.isEmpty { Text(l).font(.m(13, .medium)).foregroundStyle(pal.text2) }
                                }
                                Spacer()
                            }
                            .padding(14)
                            .background(ev.start <= .now ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                    }
                    if byDay.isEmpty { Text("Rien de prévu").font(.m(15, .medium)).foregroundStyle(pal.text2).frame(maxWidth: .infinity).padding(30) }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .task { await store.loadEvents() }
    }
}

struct ClimateSheet: View {
    enum Mode { case inside, pool }
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let initial: Mode
    @State private var range: ClimRange = .day

    private var series: [(String, String, Color)] {
        initial == .pool ? [(HomeConfig.tempPool, "Piscine", pal.blue)]
            : zip(HomeConfig.indoor, [pal.accent, pal.green]).map { ($0.temperature, $0.label, $1) } + (HomeConfig.tempOut.isEmpty ? [] : [(HomeConfig.tempOut, "Extérieur", pal.blue)])
    }

    var body: some View {
        // read here, not inside the chart's closures, so that the history's arrival redraws the sheet
        let curves = series.map { (id: $0.0, label: $0.1, color: $0.2, points: store.climSeries[$0.0 + range.rawValue]) }
        let waiting = curves.allSatisfy { $0.points == nil }
        VStack(spacing: 0) {
            SheetHeader(title: initial == .pool ? "Piscine" : "Températures", sub: "Historique")
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 4) {
                        ForEach(ClimRange.allCases) { r in
                            Button { range = r } label: {
                                Text(r.rawValue).font(.m(14, .bold)).foregroundStyle(range == r ? pal.onAccent : pal.text2)
                                    .frame(maxWidth: .infinity).frame(height: 38).background(range == r ? pal.accent : .clear, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }.padding(4).background(pal.seg, in: Capsule())
                    HStack(spacing: 10) {
                        ForEach(series, id: \.0) { s in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) { Circle().fill(s.2).frame(width: 8, height: 8); Text(s.1).font(.m(13, .semibold)).foregroundStyle(pal.text2) }
                                BigNumber(value: store.num(s.0), size: 26)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                    }
                    Card(padding: 14) {
                        Chart {
                            ForEach(curves, id: \.id) { s in
                                ForEach(s.points ?? []) { p in
                                    LineMark(x: .value("t", p.date), y: .value("°C", p.value), series: .value("s", s.label))
                                        .foregroundStyle(s.color).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.2))
                                }
                            }
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel().font(.m(11, .semibold)).foregroundStyle(pal.text3); AxisGridLine().foregroundStyle(pal.line) } }
                        .chartYAxis { AxisMarks(position: .leading) { _ in AxisValueLabel().font(.m(11, .semibold)).foregroundStyle(pal.text3); AxisGridLine().foregroundStyle(pal.line) } }
                        .frame(height: 240)
                        .overlay { if waiting { ProgressView() } }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        // recharge quand la plage change ou quand la connexion arrive
        .task(id: "\(range.rawValue)|\(store.conn == .connected)") {
            guard store.conn == .connected else { return }
            // a request that fails is asked again as long as the sheet shows this range
            while !Task.isCancelled, !(await store.loadClimate(series.map(\.0), range: range)) {
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

/// Réglages de la connexion : les deux adresses de Home Assistant, puis le compte (identifiant, mot de passe,
/// code de double authentification si le compte en a une). Le mot de passe n'est pas gardé : `HALogin` fait créer
/// un jeton « Paddock iPhone » dans le profil, et lui seul va dans le trousseau. Coller un jeton reste possible.
struct SettingsSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var local = ""
    @State private var external = ""
    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var token = ""
    /// l'autre façon d'entrer : un jeton longue durée collé à la main
    @State private var useToken = false
    /// connexion en cours : le serveur qui a répondu, et son parcours quand il attend le code de double authentification
    @State private var login: HALogin?
    @State private var flowID: String?
    @State private var busy = false
    @State private var error: String?

    private var askingCode: Bool { flowID != nil }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Home Assistant", sub: store.demo ? "Démo" : store.conn.label)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if store.demo {
                        note("Tu regardes la démo. Connecte-toi à ton Home Assistant pour voir ta maison : la démo s'arrête alors toute seule.")
                    }
                    if !askingCode {
                        field("Adresse à la maison", "http://homeassistant.local:8123", $local)
                        field("Adresse externe (facultatif)", "https://…ui.nabu.casa", $external)
                        note("Hors de la maison : une adresse https (Nabu Casa, un nom de domaine), ou celle de Home Assistant dans Tailscale, par exemple http://100.x.x.x:8123 ou http://homeassistant.ton-reseau.ts.net:8123.")
                    }
                    if store.hasToken {
                        note("Cet iPhone est connecté. Son jeton est dans le trousseau et figure dans ton profil Home Assistant (Sécurité → Jetons d'accès longue durée), où tu peux le révoquer.")
                        primary("Enregistrer") { store.saveSettings(local: local, external: external, token: nil) }
                            .disabled(local.isEmpty)
                    } else if useToken {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Jeton d'accès longue durée").font(.m(13, .bold)).foregroundStyle(pal.text2)
                            SecureField("Coller le jeton ici", text: $token)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .font(.m(15, .medium)).padding(14).background(pal.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        note("Dans Home Assistant : ton profil → Sécurité → Jetons d'accès longue durée → Créer un jeton. Il reste uniquement sur cet iPhone, dans le trousseau.")
                        primary("Se connecter") {
                            store.saveSettings(local: local, external: external, token: token)
                            token = ""
                        }
                        .disabled(local.isEmpty || token.isEmpty)
                    } else if askingCode {
                        note("Ton compte est protégé par une double authentification : saisis le code de ton application.")
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Code de vérification").font(.m(13, .bold)).foregroundStyle(pal.text2)
                            TextField("123 456", text: $code)
                                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                                .font(.m(20, .bold)).monospacedDigit().padding(14)
                                .background(pal.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        primary(busy ? "Connexion…" : "Valider") { Task { await signIn() } }
                            .disabled(busy || code.isEmpty)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Nom d'utilisateur").font(.m(13, .bold)).foregroundStyle(pal.text2)
                            TextField("", text: $username)
                                .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                                .font(.m(15, .medium)).padding(14).background(pal.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Mot de passe").font(.m(13, .bold)).foregroundStyle(pal.text2)
                            SecureField("", text: $password)
                                .textContentType(.password)
                                .font(.m(15, .medium)).padding(14).background(pal.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        note("Ton compte Home Assistant. Le mot de passe n'est pas gardé : un jeton « Paddock iPhone » est créé dans ton profil, où tu peux le révoquer.")
                        primary(busy ? "Connexion…" : "Se connecter") { Task { await signIn() } }
                            .disabled(busy || local.isEmpty || username.isEmpty || password.isEmpty)
                    }
                    if let error {
                        Text(error).font(.m(13, .bold)).foregroundStyle(pal.coralText)
                            .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    }
                    if store.conn == .connected {
                        Button("Fermer") { dismiss() }.font(.m(15, .bold)).foregroundStyle(pal.text).frame(maxWidth: .infinity)
                    }
                    if store.demo {
                        Button("Quitter la démo") { store.leaveDemo(); dismiss() }.font(.m(14, .bold)).foregroundStyle(pal.text2).frame(maxWidth: .infinity)
                    }
                    if store.hasToken {
                        Button(role: .destructive) { store.signOut() } label: { Text("Se déconnecter").font(.m(14, .bold)) }.frame(maxWidth: .infinity)
                    } else if askingCode {
                        Button("Recommencer") { restart() }.font(.m(14, .bold)).foregroundStyle(pal.text2).frame(maxWidth: .infinity)
                    } else {
                        Button(useToken ? "Se connecter avec un compte" : "Utiliser un jeton d'accès") { useToken.toggle(); error = nil }
                            .font(.m(14, .bold)).foregroundStyle(pal.text2).frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear { local = store.localURL; external = store.externalURL }
    }

    /// Une étape de la connexion : identifiant et mot de passe, puis le code si Home Assistant le demande.
    private func signIn() async {
        busy = true; error = nil
        defer { busy = false }
        do {
            let server: HALogin
            let step: HALogin.Step
            if let login, let flowID {
                server = login
                step = try await server.submit(flowID, ["code": code.filter { !$0.isWhitespace }])
            } else {
                let (found, first) = try await reach()
                guard case .form(let id, let fields, _) = first, fields.contains("username") else {
                    throw HALogin.Failure.refused("Ce Home Assistant ne se connecte pas par nom d'utilisateur : utilise un jeton d'accès")
                }
                server = found; login = found
                step = try await server.submit(id, ["username": username.trimmingCharacters(in: .whitespaces), "password": password])
            }
            switch step {
            case .done(let authCode):
                let made = try await server.longLivedToken(code: authCode, name: "Paddock iPhone")
                restart(); username = ""
                store.saveSettings(local: local, external: external, token: made)
            case .form(let id, let fields, let problem):
                if fields.contains("code") {
                    flowID = id; code = ""; error = problem
                } else if fields.contains("username") {
                    restart(); error = problem ?? "Connexion refusée par Home Assistant"
                } else {
                    restart(); error = "Ce compte demande une étape que l'app ne connaît pas : utilise un jeton d'accès"
                }
            }
        } catch {
            restart()
            self.error = error.localizedDescription
        }
    }

    /// Le premier des deux serveurs qui répond : à la maison, sinon de l'extérieur. Le parcours continue avec lui.
    private func reach() async throws -> (HALogin, HALogin.Step) {
        let addresses = [local, external].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var first: Error?   // the home address says best what is wrong
        for address in addresses {
            let server = try HALogin(address)
            do { return (server, try await server.start()) } catch let e as HALogin.Failure {
                guard case .unreachable = e else { throw e }
                if first == nil { first = e }
            }
        }
        throw first ?? HALogin.Failure.badURL
    }

    private func restart() { login = nil; flowID = nil; code = ""; password = "" }

    private func primary(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.m(16, .bold)).foregroundStyle(pal.onAccent)
                .frame(maxWidth: .infinity).frame(height: 54).background(pal.accent, in: Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.m(12, .medium)).foregroundStyle(pal.text3).fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ label: String, _ ph: String, _ b: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.m(13, .bold)).foregroundStyle(pal.text2)
            TextField(ph, text: b).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .font(.m(15, .medium)).padding(14).background(pal.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Présence : qui est à la maison, depuis quand (comme le panneau de la tablette).
struct PeopleSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    var body: some View {
        let home = HomeConfig.people.filter { store.e($0.entity)?.state == "home" }.count
        VStack(spacing: 0) {
            SheetHeader(title: "Présence", sub: home == 0 ? "Personne à la maison" : "\(home) à la maison")
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(HomeConfig.people, id: \.entity) { p in row(p.name, store.e(p.entity), photo: p.photo) }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
    }

    private func row(_ name: String, _ e: HAEntity?, photo: Bool) -> some View {
        let trackers = (e?.attributes["device_trackers"] as? [String]) ?? []
        let tracked = e != nil && !trackers.isEmpty && e?.state != "unknown" && e?.state != "unavailable"
        let isHome = e?.state == "home"
        let since = Self.ago(e?.lastChanged)
        let status: String = !tracked ? "Pas encore suivi · aucun téléphone"
            : isHome ? "À la maison \(since)"
            : e?.state == "not_home" ? "Absent \(since)" : "À \(e?.state ?? "") \(since)"
        let icon = !tracked ? "questionmark" : isHome ? "house.fill" : e?.state == "not_home" ? "figure.walk" : "mappin.circle.fill"
        return HStack(spacing: 14) {
            Avatar(initial: String(name.prefix(1)), home: isHome,
                   photo: photo ? store.imageURL(e?.string("entity_picture")) : nil, size: 48, ring: false)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.m(17, .bold)).foregroundStyle(pal.text)
                Text(status).font(.m(13, .medium)).foregroundStyle(isHome ? pal.greenText : tracked ? pal.text2 : pal.text3)
            }
            Spacer()
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(isHome ? pal.greenText : pal.text3)
        }
        .padding(14)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .opacity(tracked ? 1 : 0.75)
    }

    static func ago(_ d: Date?) -> String {
        guard let d else { return "" }
        let mn = max(0, Int(Date().timeIntervalSince(d) / 60))
        if mn < 1 { return "à l'instant" }
        if mn < 60 { return "depuis \(mn) min" }
        if mn < 1440 { let h = mn / 60, r = mn % 60; return "depuis \(h) h" + (r > 0 ? String(format: " %02d", r) : "") }
        let dd = mn / 1440; return "depuis \(dd) jour\(dd > 1 ? "s" : "")"
    }
}
