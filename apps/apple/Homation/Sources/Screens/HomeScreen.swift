import SwiftUI

struct HomeScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Binding var sheet: Sheet?
    @Binding var screen: Screen
    @Environment(\.wide) private var wide
    @State private var done: Set<String> = []

    var body: some View {
        Columns(spacing: 12) {
            AlertsRow().fullWidth()
            weatherCard
            // toutes les sondes intérieures de paddock.yaml, trois par ligne au plus
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: min(3, max(1, HomeConfig.indoor.count + (HomeConfig.tempPool.isEmpty ? 0 : 1)))), spacing: 10) {
                ForEach(HomeConfig.indoor, id: \.temperature) { room in
                    tempTile(room.icon, room.label, room.temperature, hum: room.humidity.isEmpty ? nil : room.humidity, pool: false) { sheet = .climate }
                }
                if !HomeConfig.tempPool.isEmpty { tempTile("figure.pool.swim", "Piscine", HomeConfig.tempPool, hum: nil, pool: true) { sheet = .pool } }
            }
            AgendaCard { sheet = .agenda }
            summaryCard
            ThermostatCard()
            // sans thermostat de la maison : les pièces principales du chauffage (`home: true`, sinon les premières)
            if HomeConfig.climate.isEmpty, let zones = HomeConfig.heating?.zones, !zones.isEmpty {
                let chosen = zones.filter { $0.home == true }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(Array((chosen.isEmpty ? zones : chosen).prefix(4).enumerated()), id: \.offset) { _, z in
                        ZoneTile(cfg: z) { screen = .heating }
                    }
                }
            }
            ForEach(HomeConfig.gates.prefix(2)) { GateCard(gate: $0) }
            // les modes (Maison › Auto) : un appui les lance
            ForEach(store.automations.filter(\.isMode)) { mode in
                quick(AutoIcon.symbol(mode.icon), mode.name, mode.whatText) { Task { await store.runAutomation(mode) } }
            }
            // les boutons de `home.actions` (une prise, une scène…), puis ceux du chauffage marqués `home: true`
            ForEach(HomeConfig.homeActions, id: \.entity) { a in
                HeatingActionRow(cfg: .init(entity: a.entity, name: a.name, icon: a.icon, detail: a.detail, home: true), code: a.phoneCode)
            }
            ForEach(HomeConfig.heating?.actions.filter { $0.home == true } ?? [], id: \.entity) { HeatingActionRow(cfg: $0) }
            quick("power", "Tout éteindre", devicesOn > 0 ? Fmt.plural(devicesOn, "appareil allumé", "appareils allumés") : "Tout est éteint") { store.everythingOff() }
            if !HomeConfig.allCovers.isEmpty {
                quick("blinds.horizontal.closed", "Fermer les volets", openCovers > 0 ? Fmt.plural(openCovers, "volet ouvert", "volets ouverts") : "Tous fermés") {
                    store.cover(HomeConfig.allCovers.map(\.entity), "down")
                }
            }
            if HomeConfig.hasCinema {
                let cine = store.isOn(HomeConfig.cinema)
                quick("film.fill", "Mode cinéma", cine ? "En cours" : "Projecteur, écran, ampli", active: cine) { store.toggleCinema() }
            }
        }
    }

    private var devicesOn: Int {
        HomeConfig.lights.filter { store.isOn($0.entity) }.count + (store.isOn(HomeConfig.amp) ? 1 : 0) + (store.projectorOn ? 1 : 0)
    }
    private var openCovers: Int { HomeConfig.allCovers.filter { (store.e($0.entity)?.int("current_position") ?? 0) > 0 }.count }

    private var weatherCard: some View {
        let w = store.e(HomeConfig.weather)
        let out = store.num(HomeConfig.tempOut) ?? w?.double("temperature")
        let hum = store.num(HomeConfig.humOut) ?? w?.double("humidity")
        let night = store.e("sun.sun")?.state == "below_horizon"
        return Button { sheet = .weather } label: {
            Card(padding: 18) {
                HStack(spacing: 14) {
                    Image(systemName: WeatherIcon.symbol(w?.state ?? "", night: night))
                        .symbolRenderingMode(.multicolor).font(.system(size: 34))
                    BigNumber(value: out, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(WeatherIcon.label(w?.state ?? "—")).font(.m(16, .bold)).foregroundStyle(pal.text).lineLimit(2).minimumScaleFactor(0.8)
                        if let hum { Text("\(Int(hum)) % hum.").font(.m(13, .medium)).foregroundStyle(pal.text2).lineLimit(1) }
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) { if !wide { Text("15 jours") }; Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                        .font(.m(13, .semibold)).foregroundStyle(pal.text2).lineLimit(1).fixedSize()
                }
            }
        }.buttonStyle(PressStyle(scale: 0.98))
    }

    private func tempTile(_ icon: String, _ label: String, _ id: String, hum: String?, pool: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(pool ? pal.blue : pal.accent)
                    Text(label).font(.m(13, .semibold)).foregroundStyle(pool ? pal.poolLabel : pal.text2)
                }
                BigNumber(value: store.num(id), size: 26, color: pool ? pal.poolText : pal.text)
                Text(pool ? "Eau" : hum.flatMap { store.num($0) }.map { "\(Int($0)) % hum." } ?? " ")
                    .font(.m(11, .medium)).foregroundStyle(pool ? pal.poolDeg : pal.text3)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(pool ? pal.pool : pal.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }.buttonStyle(PressStyle())
    }

    @ViewBuilder private var summaryCard: some View {
        if let s = store.e(HomeConfig.summary), s.available, !s.state.isEmpty {
            Card(bg: pal.summary, padding: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "sparkles").foregroundStyle(pal.accent)
                        Text("RÉSUMÉ DU JOUR").font(.m(12, .heavy)).kerning(0.6).foregroundStyle(pal.accentText)
                        Spacer()
                        if let d = s.lastChanged { Text(Fmt.time(d)).font(.m(12, .semibold)).foregroundStyle(pal.summaryMeta) }
                    }
                    Text(s.state).font(.m(16, .medium)).lineSpacing(4).foregroundStyle(pal.summaryText)
                }
            }
        }
    }

    private func quick(_ icon: String, _ label: String, _ sub: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        let isDone = done.contains(label)
        return Button {
            action()
            withAnimation { _ = done.insert(label) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { withAnimation { _ = done.remove(label) } }
        } label: {
            HStack(spacing: 14) {
                IconCircle(symbol: isDone ? "checkmark" : icon, size: 46,
                           bg: active ? pal.onAccent : isDone ? pal.green : pal.control,
                           fg: active ? pal.accent : isDone ? Color(hex: 0x12261C) : pal.text)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(.m(16, .bold))
                    Text(isDone ? "C'est fait" : sub).font(.m(13, .medium))
                        .foregroundStyle(active ? Color(hex: 0x5C4712) : isDone ? pal.doneSub : pal.text2)
                }
                Spacer()
            }
            .foregroundStyle(active ? pal.onAccent : pal.text)
            .padding(14)
            .background(active ? pal.accent : isDone ? pal.done : pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.98))
    }
}

/// Bandeau d'alertes : appareils hors ligne, piles faibles.
struct AlertsRow: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    private var alerts: [(String, String, String)] {
        // hors ligne : les portes, les lumières, les volets (comme sur la tablette)
        let gateOffline = HomeConfig.gates.filter { !store.gateState($0).available }.map { ("wifi.slash", "Hors ligne", $0.name) }
        let down = HomeConfig.lights.map { ($0.entity, $0.name) } + HomeConfig.coverGroups.flatMap(\.covers).map { ($0.entity, $0.name) }
        let offline = gateOffline + down.filter { store.e($0.0)?.state == "unavailable" }.map { ("wifi.slash", "Hors ligne", $0.1) }
            + store.silentOpenings.map { ("wifi.slash", "Hors ligne", $0) }
        let low = HomeConfig.batteries.compactMap { id -> (String, String, String)? in
            guard let e = store.e(id), let v = e.number, v <= HomeConfig.batteryLow else { return nil }
            let n = e.name.replacingOccurrences(of: " Batterie", with: "").replacingOccurrences(of: " Battery", with: "")
            return ("battery.25percent", "Pile faible", "\(n) · \(Int(v)) %")
        }
        var all = offline + low
        // la panne de ce qui chauffe la maison
        if let house = HomeConfig.heating?.machine, let code = HeatingRules.fault(house.error.flatMap(store.e)) {
            all.insert(("exclamationmark.circle.fill", house.name, "Erreur \(code)"), at: 0)
        }
        // la sonnette, dans les deux minutes
        if store.ringing { all.insert(("bell.fill", "On sonne", "Sonnette"), at: 0) }
        // les portes restées ouvertes
        for g in HomeConfig.gates {
            let st = store.gateState(g)
            guard st.state == "open", let since = st.since else { continue }
            let minutes = Int(Date().timeIntervalSince(since) / 60)
            if Double(minutes) >= g.alertAfter { all.insert(("door.garage.open", "\(g.name) ouvert", "depuis \(minutes) min"), at: 0) }
        }
        // les portes et fenêtres ouvertes alors que personne n'est là
        let leftOpen = store.leftOpen
        if !leftOpen.isEmpty { all.insert(("window.vertical.open", "Resté ouvert", leftOpen.joined(separator: ", ")), at: 0) }
        // le tarif du jour, quand sa couleur demande une alerte
        for r in RateDays.alerts(store) { all.insert(("bolt.circle.fill", r.colour.name, r.day), at: 0) }
        // Météo-France : vigilance du département et pluie dans l'heure
        if let vg = store.e(HomeConfig.vigilance), ["Jaune", "Orange", "Rouge"].contains(vg.state) {
            let risks = vg.attributes.compactMap { k, v in (v as? String) == vg.state ? k.replacingOccurrences(of: "-", with: " ").lowercased() : nil }.sorted()
            all.insert(("exclamationmark.triangle.fill", "Vigilance \(vg.state.lowercased())", risks.isEmpty ? "Météo" : risks.joined(separator: ", ")), at: 0)
        }
        if let f = store.e(HomeConfig.nextRain)?.attributes["1_hour_forecast"] as? [String: String] {
            let steps = f.compactMap { k, v in Int(k.split(separator: " ").first ?? "").map { ($0, v) } }.sorted { $0.0 < $1.0 }
            if let wet = steps.first(where: { !$0.1.localizedCaseInsensitiveContains("sec") }) {
                all.append(("cloud.rain.fill", wet.0 == 0 ? "Il pleut" : "Pluie dans \(wet.0) min", wet.1))
            }
        }
        return all
    }

    var body: some View {
        let all = alerts
        let persons = store.personAlerts
        if !all.isEmpty || !persons.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(persons) { cam in
                        Button { store.liveCamera = cam.id } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "figure.walk").font(.system(size: 13, weight: .bold)).foregroundStyle(pal.coral)
                                Text("Personne").font(.m(14, .bold)).foregroundStyle(pal.text)
                                Text(cam.name).font(.m(14, .medium)).foregroundStyle(pal.alertSub)
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(pal.alertSub)
                            }
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(pal.alert, in: Capsule())
                        }.buttonStyle(PressStyle())
                    }
                    ForEach(Array(all.enumerated()), id: \.offset) { _, a in
                        HStack(spacing: 7) {
                            Image(systemName: a.0).font(.system(size: 13, weight: .bold)).foregroundStyle(pal.coral)
                            Text(a.1).font(.m(14, .bold)).foregroundStyle(pal.text)
                            Text(a.2).font(.m(14, .medium)).foregroundStyle(pal.alertSub)
                        }
                        .padding(.horizontal, 14).frame(height: 40)
                        .background(pal.alert, in: Capsule())
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct AgendaCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let open: () -> Void
    var body: some View {
        let now = Date()
        let upcoming = store.events.filter { $0.end > now }
        let first = upcoming.first
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Agenda").font(.m(15, .semibold)).foregroundStyle(pal.text2)
                    Spacer()
                    HStack(spacing: 4) { Text(upcoming.isEmpty ? "Rien de prévu" : Fmt.plural(upcoming.count, "événement", "événements")); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                        .font(.m(13, .semibold)).foregroundStyle(pal.text2)
                }
                .padding(.horizontal, 4)
                if let ev = first {
                    let live = ev.start <= now
                    VStack(alignment: .leading, spacing: 4) {
                        Text(live ? "En cours" : Calendar.current.isDateInToday(ev.start) ? "Aujourd'hui" : Fmt.dayLong(ev.start))
                            .font(.m(12, .bold)).foregroundStyle(pal.accentText)
                        Text(ev.summary).font(.m(17, .bold)).foregroundStyle(pal.text).lineLimit(1)
                        Text(ev.allDay ? "Toute la journée" : "\(Fmt.time(ev.start)) – \(Fmt.time(ev.end))" + (ev.location.map { " · \($0)" } ?? ""))
                            .font(.m(13, .medium)).foregroundStyle(pal.text2).lineLimit(1)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .padding(10).padding(.top, 4)
            .background(pal.sunk, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.98))
    }
}
