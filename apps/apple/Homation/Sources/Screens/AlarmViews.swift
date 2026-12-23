import SwiftUI

/// L'alarme sur le téléphone : la même que sur la tablette (`apps/tablet/src/widgets/AlarmWidgets.tsx`),
/// tenue par l'intégration Paddock. Sa carte en haut de Maison › Auto, ses réglages, son clavier, son alerte.

private func alarmTime(_ d: Date) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR")
    f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "d MMM HH:mm"
    return f.string(from: d)
}

/// La carte : son état, le bouton qui l'arme ou la désarme, ses réglages.
struct AlarmSection: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @State private var problem = ""
    @State private var askOpen = false
    @State private var openNames: [String] = []

    var body: some View {
        if store.alarmStatus != .loading {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Alarme") {
                    // the home's other notifications (doorbell, gate…): next to the alarm's, the same phones
                    Button { store.noticesOpen = true } label: {
                        Image(systemName: "bell.badge").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(pal.text).frame(width: 38, height: 38).background(pal.surface, in: Circle())
                    }.buttonStyle(PressStyle()).accessibilityLabel("Notifications")
                    if store.alarm != nil {
                        Button { store.alarmSettingsOpen = true } label: {
                            HStack(spacing: 6) { Image(systemName: "slider.horizontal.3").font(.system(size: 12, weight: .bold)); Text("Réglages").font(.m(14, .bold)) }
                                .foregroundStyle(pal.text).padding(.horizontal, 14).frame(height: 38).background(pal.surface, in: Capsule())
                        }.buttonStyle(PressStyle())
                    }
                }
                if let alarm = store.alarm {
                    TimelineView(.periodic(from: .now, by: 0.5)) { ctx in card(alarm, now: ctx.date) }
                        .alert("Resté ouvert", isPresented: $askOpen) {
                            Button("Armer quand même") { armNow(alarm) }
                            Button("Annuler", role: .cancel) {}
                        } message: {
                            Text("\(openNames.joined(separator: ", ")). Ce qui est déjà ouvert ne déclenchera pas l'alarme.")
                        }
                } else {
                    cardView(tone: .off, symbol: "shield", status: "Indisponible",
                             detail: "L'alarme demande l'intégration Paddock 0.9.0 : mets-la à jour puis redémarre Home Assistant.", action: nil)
                }
            }
        }
    }

    private enum Tone { case off, arming, armed, alert }

    private func card(_ alarm: PaddockAlarm, now: Date) -> some View {
        let left = alarm.secondsLeft(now)
        let time = left.map(PaddockAlarm.countdown) ?? ""
        return cardView(tone: tone(alarm.status), symbol: symbol(alarm.status), status: PaddockAlarm.stateText(alarm.status, time: time),
                        detail: detail(alarm, now: now, time: time), action: action(alarm))
    }

    private func tone(_ s: PaddockAlarm.Status) -> Tone {
        switch s { case .disarmed: return .off; case .arming: return .arming; case .armed: return .armed; case .pending, .triggered: return .alert }
    }
    private func symbol(_ s: PaddockAlarm.Status) -> String {
        switch s { case .disarmed: return "shield"; case .arming, .armed: return "lock.shield.fill"; case .pending: return "sensor.fill"; case .triggered: return "bell.badge.fill" }
    }

    private func detail(_ alarm: PaddockAlarm, now: Date, time: String) -> String {
        switch alarm.status {
        case .disarmed:
            let sensors = AutoSensor.all
            if sensors.isEmpty { return "Aucun capteur dans paddock.yaml : un détecteur de présence, ou une caméra avec son capteur « personne »." }
            if !problem.isEmpty { return problem }
            let chosen = alarm.settings.sensors.filter { e in sensors.contains { $0.entity == e } }.count
            var parts: [String] = [chosen > 0 ? Fmt.plural(chosen, "capteur", "capteurs") : "Aucun capteur choisi"]
            if alarm.settings.silent { parts.append("essai silencieux") }
            return parts.joined(separator: " · ")
        case .arming: return "Le temps de sortir"
        case .armed: return "depuis \(alarmTime(HADate.parse(alarm.since) ?? now))"
        case .pending, .triggered:
            var parts: [String] = []
            if let s = alarm.sensor { parts.append(AutoSensor.name(s)) }
            parts.append(alarm.status == .pending ? "code attendu, \(time)" : "se réarme dans \(time)")
            return parts.joined(separator: " · ")
        }
    }

    private func action(_ alarm: PaddockAlarm) -> (String, () -> Void)? {
        if alarm.status == .disarmed {
            if AutoSensor.all.isEmpty { return nil }
            return ("Armer", { arm(alarm) })
        }
        return (alarm.status == .arming ? "Annuler" : "Désarmer", { disarm(alarm) })
    }

    /// Doors and windows of the alarm open now: already open, they will not set it off.
    private func leftOpen(_ alarm: PaddockAlarm) -> [String] {
        alarm.settings.sensors.filter { id in
            store.e(id)?.state == "on" && ["door", "window", "garage_door", "opening"].contains(store.e(id)?.string("device_class") ?? "")
        }
    }

    private func arm(_ alarm: PaddockAlarm) {
        let open = leftOpen(alarm)
        if open.isEmpty { armNow(alarm) } else { openNames = open.map(AutoSensor.name); askOpen = true }
    }

    private func armNow(_ alarm: PaddockAlarm) {
        Task {
            let refused = await store.armAlarm()
            problem = refused.map { alarm.refusal($0) } ?? ""
            if refused == nil { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        }
    }
    private func disarm(_ alarm: PaddockAlarm) {
        if alarm.hasCode { store.alarmDisarming = true } else { Task { _ = await store.disarmAlarm() } }
    }

    private func cardView(tone: Tone, symbol: String, status: String, detail: String, action: (String, () -> Void)?) -> some View {
        let bg: Color = switch tone { case .off: pal.surface; case .arming: pal.on; case .armed: pal.done; case .alert: pal.coral.opacity(0.22) }
        let fg: Color = switch tone { case .off: pal.text2; case .arming: pal.accentText; case .armed: pal.doneSub; case .alert: pal.coralText }
        return HStack(spacing: 12) {
            IconCircle(symbol: symbol, size: 48, bg: pal.control, fg: fg)
            VStack(alignment: .leading, spacing: 2) {
                Text(status).font(.m(18, .bold)).foregroundStyle(pal.text).tnum().lineLimit(1)
                Text(detail).font(.m(13, .medium)).foregroundStyle(pal.text2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if let action {
                Button(action: action.1) {
                    Text(action.0).font(.m(15, .bold)).foregroundStyle(tone == .off ? pal.onAccent : pal.text)
                        .padding(.horizontal, 18).frame(height: 46)
                        .background(tone == .off ? pal.accent : pal.surface, in: Capsule())
                }.buttonStyle(PressStyle())
            }
        }
        .padding(14)
        .background(bg, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - le clavier

/// Un code de 4 à 8 chiffres : les points, puis les touches. `onSubmit` reçoit le code.
struct AlarmKeypad: View {
    @Environment(\.pal) private var pal
    let message: String
    var error = false
    var disabled = false
    var onType: () -> Void = {}
    let onSubmit: (String) -> Void
    @State private var code = ""

    var body: some View {
        VStack(spacing: 18) {
            Text(message).font(.m(16, .bold)).foregroundStyle(error ? pal.coralText : pal.text).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                ForEach(0 ..< max(4, code.count), id: \.self) { i in
                    Circle().fill(i < code.count ? pal.text : pal.control).frame(width: 14, height: 14)
                }
            }
            .frame(height: 16)
            .modifier(Shake(on: error))
            let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "erase", "0", "ok"]
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 16), count: 3), spacing: 14) {
                ForEach(keys, id: \.self) { k in key(k) }
            }
        }
        .disabled(disabled).opacity(disabled ? 0.5 : 1)
    }

    @ViewBuilder private func key(_ k: String) -> some View {
        Button {
            switch k {
            case "erase": if !code.isEmpty { code.removeLast() }
            case "ok": guard code.count >= 4 else { return }; let c = code; code = ""; onSubmit(c)
            default: guard code.count < 8 else { return }; code.append(k); onType()
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            Group {
                switch k {
                case "erase": Image(systemName: "delete.left").font(.system(size: 20, weight: .semibold))
                case "ok": Image(systemName: "checkmark").font(.system(size: 20, weight: .bold))
                default: Text(k).font(.m(28, .semibold)).tnum()
                }
            }
            .foregroundStyle(k == "ok" ? pal.onAccent : pal.text)
            .frame(width: 78, height: 78)
            .background(k == "ok" ? (code.count >= 4 ? pal.accent : pal.control) : pal.surface, in: Circle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .accessibilityLabel(k == "erase" ? "Effacer" : k == "ok" ? "Valider" : k)
    }

    private struct Shake: ViewModifier {
        let on: Bool
        @State private var x: CGFloat = 0
        func body(content: Content) -> some View {
            content.offset(x: x).onChange(of: on) { _, new in
                guard new else { return }
                withAnimation(.default.repeatCount(3, autoreverses: true).speed(4)) { x = 8 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { x = 0 }
            }
        }
    }
}

/// Tape le code et désarme ; dit pourquoi un code a été refusé.
struct DisarmKeypad: View {
    @Environment(HomeStore.self) private var store
    let alarm: PaddockAlarm
    @State private var refused = ""
    @State private var attempt = 0
    @State private var busy = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let locked = alarm.lockedFor(ctx.date)
            AlarmKeypad(message: locked > 0 ? "Trop d'essais : réessaie dans \(locked) s" : refused.isEmpty ? "Tape le code" : refused,
                        error: !refused.isEmpty || locked > 0, disabled: busy || locked > 0, onType: { refused = "" }) { code in
                busy = true
                Task {
                    let reason = await store.disarmAlarm(code: code)
                    busy = false
                    if let reason {
                        refused = store.alarm?.refusal(reason) ?? alarm.refusal(reason)
                        attempt += 1
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                    }
                }
            }
            .id(attempt)
        }
    }
}

// MARK: - l'alerte, par-dessus tout

/// Le délai d'entrée et l'alarme elle-même : qui a détecté quoi, le temps qui reste, de quoi désarmer.
struct AlarmAlert: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let alarm: PaddockAlarm

    var body: some View {
        let pending = alarm.status == .pending
        ZStack {
            (pending ? pal.bg : Color(hex: 0x3A1414)).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    IconCircle(symbol: pending ? "sensor.fill" : "bell.badge.fill", size: 76, bg: pal.coral.opacity(0.25), fg: pal.coralText)
                        .padding(.top, 30)
                    Text(pending ? "Détection" : "Alarme déclenchée").font(.m(28, .bold)).foregroundStyle(pal.text)
                    if let s = alarm.sensor { Text(AutoSensor.name(s)).font(.m(16, .semibold)).foregroundStyle(pal.text2) }
                    TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                        Text(PaddockAlarm.countdown(alarm.secondsLeft(ctx.date) ?? 0)).font(.m(56, .bold)).foregroundStyle(pal.text).tnum()
                    }
                    Text(pending ? "avant l'alarme" : "avant de se réarmer").font(.m(14, .medium)).foregroundStyle(pal.text2)
                    if alarm.settings.silent {
                        Text("Essai silencieux : rien ne sonne.").font(.m(13, .semibold)).foregroundStyle(pal.text3)
                    }
                    Group {
                        if alarm.hasCode {
                            DisarmKeypad(alarm: alarm)
                        } else {
                            Button { Task { _ = await store.disarmAlarm() } } label: {
                                HStack(spacing: 8) { Image(systemName: "lock.open.fill"); Text("Désarmer").font(.m(18, .bold)) }
                                    .foregroundStyle(pal.onAccent).frame(maxWidth: .infinity).frame(height: 60).background(pal.accent, in: Capsule())
                            }.buttonStyle(PressStyle()).padding(.horizontal, 24)
                        }
                    }
                    .padding(.top, 12)
                    Button { store.alarmDismissed = alarm.since } label: {
                        Text("Masquer").font(.m(15, .bold)).foregroundStyle(pal.text2).padding(.horizontal, 20).frame(height: 44)
                    }.buttonStyle(PressStyle())
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// Le clavier pour désarmer, ouvert depuis la carte quand un code est demandé.
struct DisarmSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Text("Désarmer").font(.m(24, .bold)).foregroundStyle(pal.text)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text)
                        .frame(width: 40, height: 40).background(pal.surface, in: Circle())
                }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Fermer")
            }
            if let alarm = store.alarm { DisarmKeypad(alarm: alarm) }
            Spacer(minLength: 0)
        }
        .padding(20)
    }
}

// MARK: - les réglages

struct AlarmSettingsSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    let alarm: PaddockAlarm
    @State private var draft = PaddockAlarm.Settings()
    @State private var loaded = false
    @State private var error = ""
    @State private var codeStep: String?   // "set" · "remove"
    @State private var tested = false

    var body: some View {
        let current = store.alarm ?? alarm
        let armed = current.status != .disarmed
        let sensors = AutoSensor.all
        // un capteur choisi plus tôt puis retiré de paddock.yaml se montre comme tel, et part à l'enregistrement
        let gone = draft.sensors.filter { e in !sensors.contains { $0.entity == e } }
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Réglages de l'alarme").font(.m(24, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text)
                            .frame(width: 40, height: 40).background(pal.surface, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Fermer")
                }
                if let step = codeStep {
                    CodeSteps(hasCode: current.hasCode, remove: step == "remove") { codeStep = nil }
                        .frame(maxWidth: .infinity).padding(.top, 20)
                    Button { codeStep = nil } label: {
                        Text("Annuler").font(.m(15, .bold)).foregroundStyle(pal.text2).frame(maxWidth: .infinity).frame(height: 44)
                    }.buttonStyle(PressStyle())
                } else {
                    label("Capteurs qui la déclenchent")
                    if sensors.isEmpty && gone.isEmpty {
                        hint("Aucun capteur dans paddock.yaml : un détecteur de présence, ou une caméra avec son capteur « personne ».")
                    } else {
                        FlowLayout {
                            ForEach(sensors) { s in chip(s.name, chosen: draft.sensors.contains(s.entity)) { toggle(s.entity) } }
                            ForEach(gone, id: \.self) { e in chip("Capteur retiré", chosen: true) { toggle(e) } }
                        }
                    }

                    label("Délai de sortie")
                    FlowLayout { ForEach(PaddockAlarm.exitDelays, id: \.self) { s in chip(PaddockAlarm.delayText(s), chosen: draft.exit == s) { draft.exit = s } } }
                    hint("Le temps de quitter la maison après « Armer ».")

                    label("Délai d'entrée")
                    FlowLayout { ForEach(PaddockAlarm.entryDelays, id: \.self) { s in chip(PaddockAlarm.delayText(s), chosen: draft.entry == s) { draft.entry = s } } }
                    hint("Le temps de taper le code après une détection.")

                    label("Durée de l'alarme")
                    FlowLayout { ForEach(PaddockAlarm.durations, id: \.self) { m in chip("\(m) min", chosen: draft.duration == m) { draft.duration = m } } }
                    hint("Ensuite elle se réarme toute seule.")

                    if !HomeConfig.people.isEmpty {
                        label("Armement")
                        FlowLayout { chip("Toute seule quand tout le monde a quitté la zone", chosen: draft.autoArm) { draft.autoArm.toggle(); if !draft.autoArm { draft.autoDisarm = false } } }
                        if draft.autoArm {
                            zone
                            label("Désarmement")
                            FlowLayout { chip("Toute seule quand la première personne entre dans la zone", chosen: draft.autoDisarm) { draft.autoDisarm.toggle() } }
                            hint("Choisissez une petite zone : une zone large désarmerait depuis la rue. Une position ne compte que si toute sa précision GPS tient dans la zone.")
                        }
                    }

                    if let notifiers = current.notifiers {
                        let gone = draft.notify.filter { s in !notifiers.contains { $0.service == s } }
                        label("Prévenir ces téléphones")
                        if notifiers.isEmpty && gone.isEmpty {
                            hint("Aucun téléphone : autorise les notifications de Paddock sur un iPhone, ou installe l'application Home Assistant et connecte-la à cette maison.")
                        } else {
                            FlowLayout {
                                ForEach(notifiers, id: \.service) { n in chip(n.name, chosen: draft.notify.contains(n.service)) { toggleNotify(n.service) } }
                                ForEach(gone, id: \.self) { s in chip("Téléphone retiré", chosen: true) { toggleNotify(s) } }
                            }
                        }
                        hint("Les iPhone de l'app Paddock et les téléphones de l'app Home Assistant : une détection, l'alarme, et quand elle s'arme toute seule. Sur iPhone, les alertes urgentes passent même en mode Concentration.")
                        if !draft.notify.isEmpty {
                            FlowLayout {
                                chip(tested ? "Essai envoyé" : "Envoyer un essai", chosen: tested) {
                                    Task {
                                        if let refused = await store.testAlarmNotify(draft.notify) { error = current.refusal(refused); return }
                                        tested = true
                                        try? await Task.sleep(for: .seconds(2.5))
                                        tested = false
                                    }
                                }
                            }
                        }
                    }

                    label("Code de désarmement")
                    HStack(spacing: 8) {
                        Image(systemName: current.hasCode ? "lock.fill" : "lock.open").foregroundStyle(pal.text2)
                        Text(current.hasCode ? "Un code est demandé" : "Aucun : un appui suffit").font(.m(14, .semibold)).foregroundStyle(pal.text)
                        Spacer(minLength: 4)
                    }
                    FlowLayout {
                        chip(current.hasCode ? "Changer" : "Définir un code", chosen: false) { codeStep = "set" }
                        if current.hasCode { chip("Retirer", chosen: false) { codeStep = "remove" } }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "speaker.slash.fill").foregroundStyle(pal.text2)
                        Text("Pour l'instant l'alarme ne fait aucun bruit : elle passe par ses états et tient son historique, pour voir ce qui l'aurait déclenchée.")
                            .font(.m(13, .medium)).foregroundStyle(pal.text2).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14).background(pal.sunk, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(.top, 10)

                    label("Historique")
                    let history = Array(current.log.reversed().prefix(12))
                    if history.isEmpty { hint("Rien pour l'instant.") }
                    ForEach(Array(history.enumerated()), id: \.offset) { _, line in
                        HStack(spacing: 10) {
                            Image(systemName: PaddockAlarm.logSymbol(line.what)).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.text2).frame(width: 22)
                            Text(alarmTime(line.at)).font(.m(13, .semibold)).foregroundStyle(pal.text3).tnum()
                            Text(PaddockAlarm.logText(line.what) + (line.sensor.map { " · \(AutoSensor.name($0))" } ?? ""))
                                .font(.m(14, .medium)).foregroundStyle(pal.text).lineLimit(2)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            if codeStep == nil {
                VStack(spacing: 8) {
                    let note = error.isEmpty ? (armed ? "Désarme l'alarme pour changer ses réglages." : "") : error
                    if !note.isEmpty { Text(note).font(.m(13, .semibold)).foregroundStyle(pal.coralText).frame(maxWidth: .infinity, alignment: .leading) }
                    Button { save(gone) } label: {
                        Text("Enregistrer").font(.m(16, .bold)).foregroundStyle(pal.onAccent)
                            .frame(maxWidth: .infinity).frame(height: 54).background(pal.accent, in: Capsule())
                    }
                    .buttonStyle(PressStyle(scale: 0.98)).disabled(armed).opacity(armed ? 0.5 : 1)
                }
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8).background(pal.bg)
            }
        }
        .onAppear { if !loaded { draft = alarm.settings; loaded = true } }
        .onChange(of: draft) { error = "" }
    }

    /// La zone (dessinée sur la carte de Home Assistant), et où sont les personnes par rapport à elle.
    @ViewBuilder private var zone: some View {
        let zones = store.entities.values.filter { $0.id.hasPrefix("zone.") && $0.double("latitude") != nil }.sorted { $0.id < $1.id }
        label("Zone (dessinée sur la carte de Home Assistant)")
        FlowLayout {
            ForEach(zones, id: \.id) { z in
                chip("\(z.string("friendly_name") ?? z.id) · \(z.int("radius").map(String.init) ?? "?") m", chosen: draft.zone == z.id) { draft.zone = z.id }
            }
            if !zones.contains(where: { $0.id == draft.zone }) { chip("Zone supprimée", chosen: true) {} }
        }
        hint("Tant qu'une personne est dans la zone, l'alarme ne s'arme pas toute seule. Une zone se dessine dans Home Assistant : Paramètres → Zones.")
        FlowLayout { chip("Ignorer les personnes non localisées", chosen: draft.ignoreUntracked) { draft.ignoreUntracked.toggle() } }

        let places = HomeConfig.people.map { PaddockAlarm.whereabouts(store.e($0.entity), zone: draft.zone, entities: store.entities) }
        // une fois partis tous ceux qui sont localisés : ce qui se passerait (quelqu'un dedans maintenant n'y change rien)
        let why = PaddockAlarm.mayArm(places.filter { $0 != .inside } + (places.contains(.inside) ? [.outside] : []), ignoreUntracked: draft.ignoreUntracked)
        let waiting = places.contains(.inside) && why == nil
        VStack(alignment: .leading, spacing: 6) {
            ForEach([(Whereabouts.inside, "mappin.and.ellipse", "Dans la zone"), (.outside, "figure.walk", "Dehors"), (.unknown, "location.slash", "Non localisé")], id: \.2) { w, symbol, title in
                let who = zip(HomeConfig.people, places).filter { $0.1 == w }.map(\.0.name).joined(separator: ", ")
                if !who.isEmpty {
                    Label("\(title) : \(who)", systemImage: symbol).font(.m(14, .semibold)).foregroundStyle(pal.text)
                }
            }
            Text(waiting ? "Elle s'armera quand la dernière personne localisée aura quitté la zone."
                 : why == nil ? "Personne dans la zone : elle s'armerait au prochain départ."
                 : why == "unknown" ? "Des personnes ne sont pas localisées : elle ne s'armera pas toute seule, sauf à les ignorer."
                 : "Personne n'est localisé : elle ne peut pas s'armer toute seule.")
                .font(.m(13, .medium)).foregroundStyle(why == "unknown" || why == "nobody" ? pal.coralText : pal.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func toggleNotify(_ service: String) {
        if let i = draft.notify.firstIndex(of: service) { draft.notify.remove(at: i) } else { draft.notify.append(service) }
    }

    private func toggle(_ entity: String) {
        if let i = draft.sensors.firstIndex(of: entity) { draft.sensors.remove(at: i) } else { draft.sensors.append(entity) }
    }

    private func save(_ gone: [String]) {
        var next = draft
        next.sensors.removeAll { gone.contains($0) }
        Task {
            if let refused = await store.saveAlarm(next) { error = (store.alarm ?? alarm).refusal(refused) } else { dismiss() }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.m(13, .bold)).foregroundStyle(pal.text3).padding(.leading, 4).padding(.top, 10)
    }
    private func hint(_ text: String) -> some View {
        Text(text).font(.m(13, .medium)).foregroundStyle(pal.text3).padding(.horizontal, 4).fixedSize(horizontal: false, vertical: true)
    }
    private func chip(_ text: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.m(13, .bold)).foregroundStyle(chosen ? pal.onAccent : pal.text).lineLimit(1).fixedSize()
                .padding(.horizontal, 12).frame(height: 36).background(chosen ? pal.accent : pal.control, in: Capsule())
        }.buttonStyle(PressStyle(scale: 0.94))
    }
}

/// Un nouveau code tapé deux fois ; celui en place d'abord.
private struct CodeSteps: View {
    @Environment(HomeStore.self) private var store
    let hasCode: Bool
    let remove: Bool
    let onDone: () -> Void
    @State private var step = ""
    @State private var current: String?
    @State private var first = ""
    @State private var refused = ""
    @State private var attempt = 0

    var body: some View {
        let s = step.isEmpty ? (hasCode ? "current" : "new") : step
        AlarmKeypad(message: refused.isEmpty ? ["current": "Code actuel", "new": "Nouveau code, 4 à 8 chiffres", "again": "Encore une fois"][s]! : refused,
                    error: !refused.isEmpty, onType: { refused = "" }) { code in
            switch s {
            case "current":
                if remove { send("", code); return }
                current = code; step = "new"
            case "new":
                guard PaddockAlarm.isCode(code) else { again("Nouveau code, 4 à 8 chiffres", "new"); return }
                first = code; step = "again"
            default:
                guard code == first else { again("Les deux codes diffèrent : recommence", "new"); return }
                send(code, current)
            }
        }
        .id("\(s)-\(attempt)")
    }

    private func again(_ message: String, _ back: String) { refused = message; step = back; attempt += 1 }

    private func send(_ code: String, _ with: String?) {
        Task {
            guard let reason = await store.setAlarmCode(code, current: with) else { onDone(); return }
            again(store.alarm?.refusal(reason) ?? reason, hasCode ? "current" : "new")
        }
    }
}
