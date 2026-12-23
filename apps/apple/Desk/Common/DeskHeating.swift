import SwiftUI

/// Envoie une valeur 0,6 s après le dernier appui ; l'écran suit tout de suite.
@MainActor private final class DeskSender {
    static let shared = DeskSender()
    private var tasks: [String: Task<Void, Never>] = [:]
    func send(_ key: String, after: Duration = .milliseconds(600), _ action: @escaping @MainActor () -> Void) {
        tasks[key]?.cancel()
        tasks[key] = Task {
            try? await Task.sleep(for: after)
            guard !Task.isCancelled else { return }
            action()
        }
    }
}

private func oneDecimal(_ v: Double?) -> String { v.map { String(format: "%.1f", $0).replacingOccurrences(of: ".", with: ",") } ?? "—" }

/// Le chauffage de `paddock.yaml` sur grand écran : la machine qui chauffe la maison, puis les pièces.
struct HeatingDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m

    var body: some View {
        DeskPage {
            Text("Chauffage").font(.m(m.title, .bold)).foregroundStyle(pal.text)
            if let cfg = HomeConfig.heating {
                TileGrid(minWidth: m.camMin, spacing: m.gap) {
                    if let machine = cfg.machine { MachineCard(cfg: machine) }
                    ForEach(Array(cfg.zones.enumerated()), id: \.offset) { _, zone in ZoneCard(cfg: zone) }
                }
            }
        }
    }
}

/// Le fond commun d'une carte : icône, nom, marche / arrêt, puis son contenu.
private struct HeatingCard<Content: View>: View {
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let icon: String
    let name: String
    /// nil : pas de bouton marche / arrêt
    var on: Bool?
    var power: () -> Void = {}
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: m.gap * 0.6) {
            HStack {
                Label(name, systemImage: icon).font(.m(m.h2, .bold)).foregroundStyle(pal.text).lineLimit(1)
                Spacer()
                if let on { Pill(icon: "power", title: on ? "Allumé" : "Éteint", accent: on, action: power) }
            }
            content
        }
        .padding(m.gap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: m.corner, style: .continuous))
    }
}

/// − valeur +
private struct StepRow: View {
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let title: String
    let value: String
    var highlighted = false
    let step: (Double) -> Void

    var body: some View {
        HStack(spacing: m.gap * 0.5) {
            Text(title).font(.m(m.body, .bold)).foregroundStyle(highlighted ? pal.accentText : pal.text2)
            Spacer()
            round("minus", "\(title), moins") { step(-1) }
            Text(value).font(.m(m.h2, .bold)).foregroundStyle(pal.text).tnum().frame(minWidth: m.body * 4)
            round("plus", "\(title), plus") { step(1) }
        }
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: m.body, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: m.body * 2.4, height: m.body * 2.4).background(pal.control, in: Circle())
        }
        .deskButton().accessibilityLabel(label)
    }
}

/// Un réglage `number` / `input_number`.
private struct NumberStep: View {
    @Environment(DeskStore.self) private var store
    let title: String
    let entity: String
    var highlighted = false

    var body: some View {
        let n = NumberSetting(store.e(entity))
        StepRow(title: title, value: n.value.map { "\(oneDecimal($0))°" } ?? "—", highlighted: highlighted) { direction in
            guard let v = n.stepped(direction) else { return }
            store.optimistic(entity, state: String(v))
            DeskSender.shared.send(entity) { store.call(HeatingRules.numberDomain(entity), "set_value", ["entity_id": entity, "value": v]) }
        }
    }
}

private struct MachineCard: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let cfg: PaddockConfig.Heating.Machine
    @AppStorage("paddock.machine.last") private var last = ""
    @State private var stopping = false

    private var state: MachineState {
        let e = store.e(cfg.mode)
        return MachineState(mode: e?.state, options: e?.strings("options") ?? [], available: e?.available ?? false, stop: cfg.stop, cooling: cfg.cooling)
    }

    var body: some View {
        let state = state
        let fault = HeatingRules.fault(cfg.error.flatMap(store.e))
        let absent = cfg.absence.map { store.isOn($0.entity) } ?? false
        let back = HeatingRules.date(cfg.absence?.to.flatMap(store.e))
        let values = (cfg.readings ?? []).map { HeatingRules.reading(store.e($0.entity)) }
        HeatingCard(icon: Symbols.sf(cfg.icon, "fan.fill"), name: cfg.name, on: state.switchable ? !state.off : nil,
                    power: { if state.off { power() } else { stopping = true } }) {
            if let sensor = cfg.temperature {
                Text("\(oneDecimal(store.number(sensor)))°").font(.m(m.title * 1.4, .bold)).foregroundStyle(pal.text).tnum()
            }
            Text(HeatingRules.status(available: state.available, fault: fault, absent: absent, back: back,
                                     caption: cfg.temperatureName, values: values, off: state.off))
                .font(.m(m.body, .semibold)).foregroundStyle(fault != nil ? pal.coralText : pal.text2)
            HStack(spacing: m.gap * 0.5) {
                ForEach(state.modes, id: \.self) { o in
                    Pill(icon: o == cfg.cooling ? "snowflake" : "flame.fill",
                         title: cfg.labels?[o] ?? o.prefix(1).uppercased() + o.dropFirst(), accent: state.mode == o) { select(o) }
                }
            }
            if let a = cfg.absence {
                Pill(icon: "suitcase.fill", title: absent ? "Mode absence activé" : "Mode absence", accent: absent) {
                    store.optimistic(a.entity, state: absent ? "off" : "on")
                    store.call("homeassistant", absent ? "turn_off" : "turn_on", ["entity_id": a.entity])
                }
                if let from = a.from { date("Départ", from) }
                if let to = a.to { date("Retour", to) }
                if let id = state.cooling ? (a.coolingTemperature ?? a.temperature) : a.temperature {
                    NumberStep(title: "Température d’absence", entity: id)
                }
            }
        }
        .onChange(of: state.mode, initial: true) { _, mode in if let mode, !state.off { last = mode } }
        .alert("Couper \(cfg.name) ?", isPresented: $stopping) {
            Button("Annuler", role: .cancel) {}
            Button("Couper", role: .destructive) { power() }
        } message: { Text("Tout le chauffage s’arrête.") }
    }

    private func select(_ option: String) {
        guard state.mode != option else { return }
        if option != cfg.stop { last = option }
        store.optimistic(cfg.mode, state: option)
        store.call(cfg.mode.hasPrefix("input_select.") ? "input_select" : "select", "select_option", ["entity_id": cfg.mode, "option": option])
    }

    private func power() {
        if !state.off, let mode = state.mode { last = mode }
        if let option = state.powerOption(last: last) { select(option) }
    }

    /// Sur le Mac la date se choisit ; la télécommande de l'Apple TV n'a pas de sélecteur : elle s'y lit.
    @ViewBuilder private func date(_ title: String, _ entity: String) -> some View {
        let value = HeatingRules.date(store.e(entity))
        #if os(tvOS)
        Text("\(title) · \(value?.formatted(.dateTime.day().month().hour().minute().locale(frLocale)) ?? "non défini")")
            .font(.m(m.body, .semibold)).foregroundStyle(pal.text2)
        #else
        DatePicker(value == nil ? "\(title) (non défini)" : title, selection: Binding(get: { value ?? Date() }, set: { d in
            let call = HeatingRules.dateCall(entity, d)
            store.optimistic(entity, state: entity.hasPrefix("input_datetime.") ? HeatingRules.local(d) : HADate.iso(d))
            DeskSender.shared.send(entity, after: .seconds(1)) { store.call(call.domain, call.service, call.data) }
        }))
        .font(.m(m.body, .semibold))
        #endif
    }
}

/// Une pièce : température, consigne, marche / arrêt, ses réglages de température et sa dérogation.
private struct ZoneCard: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let cfg: PaddockConfig.Heating.Zone

    var body: some View {
        let climate = cfg.entity.flatMap(store.e)
        let off = climate == nil || climate?.state == "off"
        let current = cfg.temperature.flatMap(store.number) ?? climate?.double("current_temperature")
        let target = cfg.setpoint.flatMap(store.number) ?? climate?.double("temperature")
        let controllable = cfg.entity != nil && cfg.readOnly != true && cfg.setpoint == nil
        let switchable = controllable && climate?.strings("hvac_modes").contains("off") == true
        let house = HomeConfig.heating?.machine
        let cooling = climate?.state == "cool" || (house?.cooling != nil && house.flatMap { store.e($0.mode)?.state } == house?.cooling)
        let profile = (cooling ? cfg.coolingProfile ?? cfg.profile : cfg.profile).flatMap(store.e)?.state
        let temperatures = cfg.temperatures ?? []
        let inUse = off || profile == nil ? nil : temperatures.first { $0.when == profile }
        HeatingCard(icon: Symbols.sf(cfg.icon, "thermometer.medium"), name: cfg.name, on: switchable ? !off : nil,
                    power: { power(off: off) }) {
            Text("\(oneDecimal(current))°").font(.m(m.title * 1.4, .bold)).foregroundStyle(pal.text).tnum()
            if let target {
                let caption = "Consigne" + (inUse.map { " · \($0.name)" } ?? "")
                if controllable, climate?.double("temperature") != nil {
                    StepRow(title: caption, value: "\(oneDecimal(target))°") { step(target, $0) }
                } else {
                    Text("\(caption) \(oneDecimal(target))°").font(.m(m.body, .bold)).foregroundStyle(pal.text2)
                }
            }
            ForEach(temperatures, id: \.entity) { t in
                NumberStep(title: t.name, entity: cooling ? t.cooling ?? t.entity : t.entity, highlighted: t.entity == inUse?.entity)
            }
            if let o = cfg.override, store.isOn(o.entity) {
                // comme sur la tablette : durée, temps restant et retour sur une ligne quand elle tient
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: m.gap * 0.7) { overrideDuration(o); overrideLeft(o); Spacer(minLength: 0); overrideBack(o) }
                    VStack(alignment: .leading, spacing: m.gap * 0.5) {
                        overrideDuration(o)
                        HStack { overrideLeft(o); Spacer(minLength: 0); overrideBack(o) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func overrideDuration(_ o: PaddockConfig.Heating.Override) -> some View {
        if let d = o.duration {
            let n = NumberSetting(store.e(d))
            StepRow(title: "Durée de dérogation", value: n.value.map { "\(Int($0)) h" } ?? "—") { direction in
                guard let v = n.stepped(direction) else { return }
                store.optimistic(d, state: String(v))
                DeskSender.shared.send(d) { store.call(HeatingRules.numberDomain(d), "set_value", ["entity_id": d, "value": v]) }
            }
            .padding(.leading, m.gap * 0.8).padding(m.gap * 0.3)
            .background(pal.control.opacity(0.5), in: Capsule())
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder private func overrideLeft(_ o: PaddockConfig.Heating.Override) -> some View {
        if let left = o.remaining.flatMap(store.e), left.available {
            Text("\(HeatingRules.reading(left)) restant").font(.m(m.body, .bold)).foregroundStyle(pal.text3).fixedSize()
        }
    }

    private func overrideBack(_ o: PaddockConfig.Heating.Override) -> some View {
        Pill(icon: "arrow.uturn.backward", title: "Revenir au programme", warm: true) {
            store.optimistic(o.entity, state: "off")
            store.call("homeassistant", "turn_off", ["entity_id": o.entity])
        }
        .fixedSize()
    }

    private func step(_ target: Double, _ direction: Double) {
        guard let entity = cfg.entity, let climate = store.e(entity) else { return }
        let s = climate.double("target_temp_step") ?? 0.5
        let next = Swift.max(climate.double("min_temp") ?? 5, Swift.min(climate.double("max_temp") ?? 30, target + direction * (s > 0 ? s : 0.5)))
        guard next != target else { return }
        store.optimistic(entity, state: climate.state, attrs: ["temperature": next])
        DeskSender.shared.send(entity) { store.call("climate", "set_temperature", ["entity_id": entity, "temperature": next]) }
    }

    private func power(off: Bool) {
        guard let entity = cfg.entity else { return }
        // allumer veut dire chauffer : une clim rallumée dans son dernier mode pourrait refroidir
        if !off {
            store.optimistic(entity, state: "off"); store.call("climate", "turn_off", ["entity_id": entity])
        } else if store.e(entity)?.strings("hvac_modes").contains("heat") == true {
            store.optimistic(entity, state: "heat"); store.call("climate", "set_hvac_mode", ["entity_id": entity, "hvac_mode": "heat"])
        } else {
            store.call("climate", "turn_on", ["entity_id": entity])
        }
    }
}
