import SwiftUI

/// Créer ou modifier un mode ou un horaire : son nom, quand il agit, à quelles conditions, ce que fait chaque appareil.
/// Le même éditeur que sur la tablette (`apps/tablet/src/widgets/AutomationEditor.tsx`).
struct AutomationEditor: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    @State var draft: Automation
    @State private var error = ""
    @State private var saving = false
    /// La liste des appareils montre ce qu'ils font, ou l'état qu'une condition leur demande
    @State private var askingStates = false
    /// Les lumières dont on règle la luminosité au pas à pas (la puce « Luminosité »)
    @State private var steppers: Set<String> = []

    private static let offsets = [-60, -30, -15, 0, 15, 30, 60]
    private static let offAfterChoices = [1, 5, 15, 30]
    private static let dayLetters = ["L", "M", "M", "J", "V", "S", "D"]

    var body: some View {
        let sensors = AutoSensor.all
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(draft.uid != nil ? "Modifier" : draft.isMode ? "Nouveau mode" : "Nouvel horaire").font(.m(24, .bold)).foregroundStyle(pal.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text)
                                .frame(width: 40, height: 40).background(pal.surface, in: Circle())
                        }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Fermer")
                    }
                    .padding(.bottom, 4)

                    label("Nom")
                    TextField("", text: $draft.name, prompt: Text(draft.isMode ? "Départ" : "Pompe de la piscine").foregroundStyle(pal.text3))
                        .font(.m(17, .semibold)).foregroundStyle(pal.text).tint(pal.accent)
                        .autocorrectionDisabled().submitLabel(.done)
                        .padding(.horizontal, 16).frame(height: 52)
                        .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onChange(of: draft.name) { _, new in if new.count > 40 { draft.name = String(new.prefix(40)) } }

                    label("Icône")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 8) {
                        ForEach(AutoIcon.all, id: \.name) { icon in
                            let chosen = draft.icon == icon.name
                            Button { draft.icon = icon.name } label: {
                                Image(systemName: icon.symbol).font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(chosen ? pal.onAccent : pal.text2)
                                    .frame(maxWidth: .infinity).frame(height: 40)
                                    .background(chosen ? pal.accent : pal.surface, in: Circle())
                            }.buttonStyle(PressStyle(scale: 0.9))
                        }
                    }

                    label("Quand")
                    Segmented(items: [("manual", "Bouton", nil), ("time", "Heure", nil), ("sun", "Soleil", nil), ("presence", "Présence", nil)]
                              + (sensors.isEmpty && draft.trigger.kind != "sensor" ? [] : [("sensor", "Capteur", nil)]),
                              selection: kind(sensors))
                    when(sensors)

                    label("Éteindre après")
                    FlowLayout {
                        chip("Jamais", chosen: draft.offAfter == nil) { draft.offAfter = nil }
                        ForEach(Self.offAfterChoices, id: \.self) { m in chip("\(m) min", chosen: draft.offAfter == m) { draft.offAfter = m } }
                    }
                    hint("Les lumières et prises que cette automatisation allume s'éteignent après ce délai.")

                    if !draft.isMode {
                        label("Jours")
                        HStack(spacing: 6) {
                            ForEach(0 ..< 7, id: \.self) { day in
                                let chosen = draft.activeDays.contains(day)
                                Button { draft.toggle(day: day) } label: {
                                    Text(Self.dayLetters[day]).font(.m(14, .bold)).foregroundStyle(chosen ? pal.onAccent : pal.text2)
                                        .frame(maxWidth: .infinity).frame(height: 42)
                                        .background(chosen ? pal.accent : pal.surface, in: Circle())
                                }.buttonStyle(PressStyle(scale: 0.9))
                            }
                        }
                        conditions(sensors) { withAnimation { proxy.scrollTo("devices", anchor: .top) } }
                    }

                    HStack {
                        label(askingStates ? "Seulement si ces appareils sont…" : "Ce que font les appareils")
                        Spacer()
                        if askingStates {
                            Button { askingStates = false } label: {
                                Text("Retour aux actions").font(.m(13, .bold)).foregroundStyle(pal.text)
                                    .padding(.horizontal, 12).frame(height: 32).background(pal.surface, in: Capsule())
                            }.buttonStyle(PressStyle()).padding(.top, 10)
                        }
                    }
                    .id("devices")
                    if askingStates, !sensors.isEmpty {
                        group("Capteurs") { ForEach(sensors) { sensorStateRow($0) } }
                    }
                    ForEach(AutoDevice.groups, id: \.self) { name in
                        let members = AutoDevice.all.filter { $0.group == name && (!askingStates || !$0.states.isEmpty) }
                        if !members.isEmpty {
                            group(name) {
                                ForEach(members) { device in
                                    if askingStates { deviceStateRow(device) } else if device.kind == .climate { climateRow(device) } else { deviceRow(device) }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        // captures : `-editorScroll center` ou `bottom`
        .defaultScrollAnchor(["center": UnitPoint.center, "bottom": .bottom][UserDefaults.standard.string(forKey: "editorScroll") ?? ""] ?? .top)
        .safeAreaInset(edge: .bottom) { footer }
        .onChange(of: draft) { error = "" }   // toute modification répond au dernier message
    }

    // MARK: quand

    private func kind(_ sensors: [AutoSensor]) -> Binding<String> {
        Binding(get: { draft.trigger.kind }, set: { new in
            guard new != draft.trigger.kind else { return }
            switch new {
            case "time": draft.setTrigger(.time(at: "07:00", end: nil))
            case "sun": draft.setTrigger(.sun(event: "sunset", offset: 0))
            case "presence": draft.setTrigger(.presence(event: "everyone_left"))
            case "sensor": draft.setTrigger(.sensor(entity: sensors.first?.entity ?? "", event: "on", delay: 0))
            default: draft.setTrigger(.manual)
            }
        })
    }

    @ViewBuilder private func when(_ sensors: [AutoSensor]) -> some View {
        switch draft.trigger {
        case .manual:
            hint("Un bouton dans l'app : rien ne se passe tant qu'on n'appuie pas.")
        case .time(let at, let end):
            VStack(spacing: 0) {
                HStack {
                    Text("À").font(.m(15, .semibold)).foregroundStyle(pal.text)
                    Spacer()
                    clock(at) { draft.setTrigger(.time(at: $0, end: end)) }
                }
                .frame(height: 52)
                Rectangle().fill(pal.track).frame(height: 1)
                HStack {
                    Text("Jusqu'à").font(.m(15, .semibold)).foregroundStyle(pal.text)
                    Spacer()
                    if let end {
                        clock(end) { draft.setTrigger(.time(at: at, end: $0)) }
                        Button { draft.setTrigger(.time(at: at, end: nil)) } label: {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(pal.text2)
                                .frame(width: 34, height: 34).background(pal.control, in: Circle())
                        }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Retirer l'heure de fin")
                    } else {
                        Button { draft.setTrigger(.time(at: at, end: Self.later(at))) } label: {
                            Text("Ajouter une fin").font(.m(14, .bold)).foregroundStyle(pal.text)
                                .padding(.horizontal, 14).frame(height: 36).background(pal.control, in: Capsule())
                        }.buttonStyle(PressStyle())
                    }
                }
                .frame(height: 52)
            }
            .padding(.horizontal, 16)
            .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            hint(end == nil ? "Ajoute une heure de fin pour une plage : ce qui a été allumé s'éteint à la fin."
                            : "À la fin de la plage, ce qui a été allumé s'éteint (et l'inverse). Les volets ne bougent pas.")
        case .sun(let event, let offset):
            Segmented(items: [("sunrise", "Lever du soleil", nil), ("sunset", "Coucher du soleil", nil)],
                      selection: Binding(get: { event }, set: { draft.setTrigger(.sun(event: $0, offset: offset)) }))
            FlowLayout {
                ForEach(Self.offsets, id: \.self) { minutes in
                    chip(minutes == 0 ? "Pile" : "\(abs(minutes)) min \(minutes < 0 ? "avant" : "après")", chosen: minutes == offset) {
                        draft.setTrigger(.sun(event: event, offset: minutes))
                    }
                }
            }
        case .presence(let event):
            Segmented(items: [("everyone_left", "Tout le monde est parti", nil), ("someone_arrived", "Quelqu'un rentre", nil)],
                      selection: Binding(get: { event }, set: { draft.setTrigger(.presence(event: $0)) }))
        case .sensor(let entity, let event, let delay):
            let listed = sensors.contains { $0.entity == entity } || entity.isEmpty ? sensors : sensors + [AutoSensor(entity: entity, name: "Capteur retiré", symbol: "sensor")]
            FlowLayout {
                ForEach(listed) { s in chip(s.name, chosen: s.entity == entity) { draft.setTrigger(.sensor(entity: s.entity, event: event, delay: delay)) } }
            }
            Segmented(items: [("on", AutoSensor.label(entity, "on"), nil), ("off", AutoSensor.label(entity, "off"), nil)],
                      selection: Binding(get: { event }, set: { draft.setTrigger(.sensor(entity: entity, event: $0, delay: delay)) }))
            label("Depuis")
            FlowLayout {
                ForEach(AutoSensor.delays, id: \.self) { m in
                    chip(m == 0 ? "Aussitôt" : "\(m) min", chosen: m == delay) { draft.setTrigger(.sensor(entity: entity, event: event, delay: m)) }
                }
            }
            hint("Se déclenche quand le capteur passe à cet état et y reste le temps choisi.")
        }
    }

    // MARK: conditions

    @ViewBuilder private func conditions(_ sensors: [AutoSensor], showDevices: @escaping () -> Void) -> some View {
        // la présence se compte sur les personnes de paddock.yaml : sans elles, la condition ne serait jamais vraie
        let kinds = Automation.conditionKinds(draft.trigger).filter { $0 != "presence" || !HomeConfig.people.isEmpty }
        if !kinds.isEmpty {
            let single: [(id: String, label: String, condition: AutoCondition)] = [
                ("nobody_home", "Personne à la maison", .presence("nobody_home")),
                ("someone_home", "Quelqu'un à la maison", .presence("someone_home")),
                ("day", "Il fait jour", .sun("day")),
                ("night", "Il fait nuit", .sun("night")),
                ("time", "Entre deux heures", .time(after: "18:00", before: "23:00")),
            ].filter { kinds.contains($0.condition.kind) }
            label("Seulement si")
            FlowLayout {
                ForEach(single, id: \.id) { c in
                    let current = draft.condition(c.condition.kind)
                    let chosen = current != nil && (c.id == "time" || current == c.condition)
                    chip(c.label, chosen: chosen) { draft.setCondition(kind: c.condition.kind, chosen ? nil : c.condition) }
                }
                ForEach(draft.conditions.filter { $0.entity != nil }, id: \.entity) { c in
                    chip(conditionLabel(c), chosen: true) { draft.setCondition(kind: c.kind, entity: c.entity, nil) }
                }
                chip(sensors.isEmpty ? "État d'un appareil…" : "Appareil ou capteur…", chosen: askingStates) {
                    askingStates.toggle()
                    if askingStates { showDevices() }
                }
            }
            if case .time(let after, let before)? = draft.condition("time") {
                VStack(spacing: 0) {
                    HStack {
                        Text("Entre").font(.m(15, .semibold)).foregroundStyle(pal.text)
                        Spacer()
                        clock(after) { draft.setCondition(kind: "time", .time(after: $0, before: before)) }
                    }.frame(height: 52)
                    Rectangle().fill(pal.track).frame(height: 1)
                    HStack {
                        Text("Et").font(.m(15, .semibold)).foregroundStyle(pal.text)
                        Spacer()
                        clock(before) { draft.setCondition(kind: "time", .time(after: after, before: $0)) }
                    }.frame(height: 52)
                }
                .padding(.horizontal, 16)
                .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            if draft.conditions.count >= 2 {
                Segmented(items: [("all", "Toutes à la fois", nil), ("any", "Au moins une", nil)],
                          selection: Binding(get: { draft.anyCondition ? "any" : "all" }, set: { draft.anyCondition = $0 == "any" }))
            }
            let range: Bool = { if case .time(_, let end) = draft.trigger { return end != nil } else { return false } }()
            hint((draft.conditions.isEmpty ? "Facultatif : sans condition, il agit à chaque fois."
                  : draft.conditions.count == 1 ? "Vérifié au moment où il se déclenche : si ce n'est pas vrai, il ne fait rien."
                  : draft.anyCondition ? "Il suffit qu'une seule soit vraie au moment où il se déclenche."
                  : "Toutes doivent être vraies au moment où il se déclenche, sinon il ne fait rien.")
                 + (!draft.conditions.isEmpty && range ? " Vérifié au début de la plage : si elle ne démarre pas, rien ne se passe non plus à la fin." : ""))
        }
    }

    private func conditionLabel(_ c: AutoCondition) -> String {
        switch c {
        case .device(let e, let s): "\(AutoDevice.all.first { $0.entity == e }?.name ?? "Appareil retiré") : \(AutoDevice.stateLabel(s).lowercased())"
        case .sensor(let e, let s): AutoSensor.text(e, s)
        default: ""
        }
    }

    private func sensorStateRow(_ sensor: AutoSensor) -> some View {
        let current = draft.condition(entity: sensor.entity)
        let state: String? = { if case .sensor(_, let s)? = current { return s } else { return nil } }()
        return row(symbol: sensor.symbol, name: sensor.name, on: current != nil, wide: false) {
            HStack(spacing: 6) {
                ForEach(["on", "off"], id: \.self) { s in
                    chip(sensor.label(s), chosen: state == s) { setAsked(kind: "sensor", entity: sensor.entity, state == s ? nil : .sensor(entity: sensor.entity, state: s)) }
                }
            }
        }
    }

    private func deviceStateRow(_ device: AutoDevice) -> some View {
        let current = draft.condition(entity: device.entity)
        let state: String? = { if case .device(_, let s)? = current { return s } else { return nil } }()
        return row(symbol: device.symbol, name: device.name, on: current != nil, wide: false) {
            HStack(spacing: 6) {
                ForEach(device.states, id: \.self) { s in
                    chip(AutoDevice.stateLabel(s), chosen: state == s) { setAsked(kind: "device", entity: device.entity, state == s ? nil : .device(entity: device.entity, state: s)) }
                }
            }
        }
    }

    /// Au plus huit appareils et huit capteurs ; un second appui sur l'état choisi ne demande plus rien.
    private func setAsked(kind: String, entity: String, _ next: AutoCondition?) {
        let max = kind == "device" ? Automation.maxDeviceConditions : Automation.maxSensorConditions
        if next != nil, draft.condition(entity: entity) == nil, draft.conditions.filter({ $0.kind == kind }).count >= max {
            error = "Huit appareils et huit capteurs au plus dans les conditions."
            return
        }
        draft.setCondition(kind: kind, entity: entity, next)
    }

    // MARK: appareils

    private func deviceRow(_ device: AutoDevice) -> some View {
        let current = draft.action(for: device.entity)
        let dims = current?.kind == "brightness"
        let level = current?.value ?? 50
        // 50 % fixe (le raccourci) n'a pas de réglage ; toute autre valeur en a un, comme la puce « Luminosité »
        let stepping = dims && (steppers.contains(device.entity) || level != 50)
        return row(symbol: device.symbol, name: device.name, on: current != nil, wide: device.choices.count > 2) {
            HStack(spacing: 6) {
                ForEach(device.choices) { choice in
                    let chosen: Bool = {
                        guard let current, current.kind == choice.kind else { return false }
                        if choice.kind == "brightness" { return choice.value == nil ? stepping : !stepping && level == choice.value }
                        return choice.kind != "position" || current.value == choice.value
                    }()
                    chip(choice.label, chosen: chosen) {
                        if choice.kind == "brightness", choice.value == nil {
                            if stepping { steppers.remove(device.entity); draft.set(device.entity, nil); return }
                            steppers.insert(device.entity)
                            if !dims { draft.set(device.entity, (kind: "brightness", value: 50)) }
                            return
                        }
                        steppers.remove(device.entity)
                        // un second appui sur le choix en cours laisse l'appareil tranquille
                        draft.set(device.entity, chosen ? nil : (kind: choice.kind, value: choice.value))
                    }
                }
            }
            if stepping {
                stepper("Luminosité", "\(Int(level)) %", less: "Moins lumineux", more: "Plus lumineux") { dir in
                    draft.set(device.entity, (kind: "brightness", value: min(100, max(5, level + Double(dir) * 5))))
                }
            }
        }
    }

    /// Le chauffage : seulement les modes qu'il a ; « Chauffer » avec un réglage (confort, éco…) ou une température.
    private func climateRow(_ device: AutoDevice) -> some View {
        let e = store.e(device.entity)
        let available = e?.available ?? false
        let modes = available ? e!.strings("hvac_modes") : []
        let choices = device.choices.filter { $0.kind == "off" || modes.isEmpty || modes.contains($0.kind) }
        let setsTemperature = available && ((e?.int("supported_features") ?? 0) & 1) != 0
        let presets = available && !setsTemperature ? AutoDevice.presetOrder.filter { e!.strings("preset_modes").contains($0) } : []
        let current = draft.action(for: device.entity)
        let heats = current?.kind == "heat"
        // un réglage choisi plus tôt reste proposé, même si le thermostat ne dit plus l'avoir
        let offered = presets + (heats && current?.preset != nil && !presets.contains(current!.preset!) ? [current!.preset!] : [])
        let lo = max(5, e?.double("min_temp") ?? 5), hi = min(35, e?.double("max_temp") ?? 35)
        func clamp(_ v: Double) -> Double { min(hi, max(lo, (v * 2).rounded() / 2)) }
        return row(symbol: device.symbol, name: device.name, on: current != nil, wide: true) {
            HStack(spacing: 6) {
                ForEach(choices) { choice in
                    let chosen = current?.kind == choice.kind
                    chip(choice.label, chosen: chosen) {
                        if chosen { draft.set(device.entity, nil); return }
                        if choice.kind != "heat" { draft.set(device.entity, (kind: choice.kind, value: nil)); return }
                        // chauffer commence avec un réglage : confort quand il en a, sinon la température qu'il a
                        let preset = presets.contains("comfort") ? "comfort" : presets.first
                        draft.set(device.entity, (kind: "heat", value: preset == nil && setsTemperature ? clamp(e?.double("temperature") ?? 20) : nil), preset: preset)
                    }
                }
            }
            if heats, !offered.isEmpty {
                Text("Réglage").font(.m(13, .bold)).foregroundStyle(pal.text3)
                FlowLayout {
                    ForEach(offered, id: \.self) { p in
                        // un second appui laisse le chauffage sur le réglage qu'il a
                        chip(AutoDevice.presetLabel(p), chosen: current?.preset == p) {
                            draft.set(device.entity, (kind: "heat", value: nil), preset: current?.preset == p ? nil : p)
                        }
                    }
                }
            } else if heats, setsTemperature || current?.value != nil {
                let asked = current?.value
                stepper("Température", asked.map(AutoDevice.degrees) ?? "Inchangée", less: "Moins chaud", more: "Plus chaud") { dir in
                    let from = asked ?? e?.double("temperature") ?? 20
                    draft.set(device.entity, (kind: "heat", value: clamp(asked == nil ? from : from + Double(dir) * 0.5)))
                }
            }
        }
    }

    // MARK: pied

    private var footer: some View {
        VStack(spacing: 8) {
            if !error.isEmpty { Text(error).font(.m(13, .semibold)).foregroundStyle(pal.coralText).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(spacing: 10) {
                if draft.uid != nil {
                    Button { store.deleteAutomation(draft); dismiss() } label: {
                        HStack(spacing: 6) { Image(systemName: "trash").font(.system(size: 14, weight: .bold)); Text("Supprimer").font(.m(15, .bold)) }
                            .foregroundStyle(pal.coralText).padding(.horizontal, 18).frame(height: 54).background(pal.surface, in: Capsule())
                    }.buttonStyle(PressStyle())
                }
                Button { save() } label: {
                    Text(draft.actions.isEmpty ? "Enregistrer" : "Enregistrer · \(Fmt.plural(draft.actions.count, "appareil", "appareils"))")
                        .font(.m(16, .bold)).foregroundStyle(pal.onAccent).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).frame(height: 54).background(pal.accent, in: Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.98)).disabled(saving).opacity(saving ? 0.6 : 1)
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
        .background(pal.bg)
    }

    private func save() {
        if let problem = draft.problem { error = problem; return }
        saving = true
        Task {
            let refused = await store.saveAutomation(draft)
            saving = false
            guard let refused else { dismiss(); return }
            let usesSensor = draft.trigger.kind == "sensor" || draft.conditions.contains { $0.kind == "sensor" }
            let heating = draft.actions.contains { $0.entity == HomeConfig.climate }
            error = refused.contains("device") && heating ? "Le chauffage demande l'intégration Paddock 0.8.0. Mets-la à jour puis redémarre Home Assistant."
                : usesSensor && (refused.contains("trigger") || refused.contains("conditions")) ? "Les capteurs demandent l'intégration Paddock 0.7.0. Mets-la à jour puis redémarre Home Assistant."
                : refused.contains("sensor") ? "Ce capteur n'est plus dans paddock.yaml."
                : "Home Assistant l'a refusée (\(refused))."
        }
    }

    // MARK: petits éléments

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.m(15, .bold)).foregroundStyle(pal.text).padding(.leading, 4).padding(.top, 4)
            content()
        }
    }

    /// Une ligne d'appareil : l'icône, le nom, ses choix (dessous quand ils ne tiennent pas à côté).
    private func row<Content: View>(symbol: String, name: String, on: Bool, wide: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        let title = HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(on ? pal.accentText : pal.text2).frame(width: 24)
            Text(name).font(.m(15, .semibold)).foregroundStyle(on ? pal.text : pal.text2).lineLimit(1).minimumScaleFactor(0.85)
        }
        return Group {
            if wide {
                VStack(alignment: .leading, spacing: 10) { title; content() }
            } else {
                HStack { title; Spacer(minLength: 8); VStack(alignment: .trailing, spacing: 10) { content() } }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(on ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func stepper(_ title: String, _ value: String, less: String, more: String, _ step: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.m(13, .bold)).foregroundStyle(pal.text3)
            Spacer()
            stepButton("minus", less) { step(-1) }
            Text(value).font(.m(16, .bold)).foregroundStyle(pal.text).tnum().frame(minWidth: 84)
            stepButton("plus", more) { step(1) }
        }
    }
    private func stepButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 38, height: 38).background(pal.control, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel(label)
    }

    /// Une heure « HH:mm » réglée avec la roue du système.
    private func clock(_ value: String, _ set: @escaping (String) -> Void) -> some View {
        DatePicker("", selection: Binding(get: { Self.date(value) }, set: { set(Self.text($0)) }), displayedComponents: .hourAndMinute)
            .labelsHidden().tint(pal.accent)
            .environment(\.locale, Locale(identifier: "fr_FR"))
    }

    private static func date(_ clock: String) -> Date {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: parts.first ?? 7, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
    }
    private static func text(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    /// Une heure plus tard, pour proposer une fin.
    private static func later(_ clock: String) -> String { text(date(clock).addingTimeInterval(3600)) }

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
