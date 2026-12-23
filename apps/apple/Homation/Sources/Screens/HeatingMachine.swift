import SwiftUI

/// La machine qui chauffe la maison (`heating.machine`) : sa tuile et son panneau, comme sur la tablette
/// (`apps/tablet/src/widgets/MachineWidgets.tsx`). Les règles sont dans `Shared/HeatingRules.swift`.
@MainActor
struct MachineReader {
    let cfg: PaddockConfig.Heating.Machine
    let store: HomeStore

    var state: MachineState {
        let e = store.e(cfg.mode)
        return MachineState(mode: e?.state, options: e?.strings("options") ?? [], available: e?.available ?? false, stop: cfg.stop, cooling: cfg.cooling)
    }
    var fault: String? { HeatingRules.fault(cfg.error.flatMap(store.e)) }
    var current: String? { cfg.temperature.map { fmtOne(store.e($0)?.number) } }
    var absent: Bool { cfg.absence.map { store.e($0.entity)?.state == "on" } ?? false }
    var back: Date? { HeatingRules.date(cfg.absence?.to.flatMap(store.e)) }
    var values: [(name: String, value: String)] { (cfg.readings ?? []).map { ($0.name, HeatingRules.reading(store.e($0.entity))) } }

    var status: String {
        HeatingRules.status(available: state.available, fault: fault, absent: absent, back: back,
                            caption: cfg.temperatureName, values: values.map(\.value), off: state.off)
    }

    func label(_ option: String) -> String { cfg.labels?[option] ?? option.prefix(1).uppercased() + option.dropFirst() }

    func select(_ option: String) {
        store.optimistic(cfg.mode, state: option)
        store.call(cfg.mode.hasPrefix("input_select.") ? "input_select" : "select", "select_option", ["entity_id": cfg.mode, "option": option])
    }
}

private func fmtOne(_ v: Double?) -> String { v.map { String(format: "%.1f", $0).replacingOccurrences(of: ".", with: ",") } ?? "—" }

/// Envoie une valeur 0,6 s après le dernier appui ; l'écran suit tout de suite.
@MainActor final class HeatingSender {
    static let shared = HeatingSender()
    private var tasks: [String: Task<Void, Never>] = [:]
    func send(_ entity: String, after: Duration = .milliseconds(600), _ action: @escaping @MainActor () -> Void) {
        tasks[entity]?.cancel()
        tasks[entity] = Task {
            try? await Task.sleep(for: after)
            guard !Task.isCancelled else { return }
            action()
        }
    }
    func number(_ entity: String, _ value: Double, store: HomeStore) {
        store.optimistic(entity, state: String(value))
        send(entity) { store.call(HeatingRules.numberDomain(entity), "set_value", ["entity_id": entity, "value": value]) }
    }
}

/// La tuile de la machine : ce qu'elle mesure, ce qu'elle fait, marche / arrêt ; un appui ouvre son panneau.
struct MachineTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let cfg: PaddockConfig.Heating.Machine
    let open: () -> Void
    @AppStorage("paddock.machine.last") private var last = ""
    @State private var stopping = false

    var body: some View {
        let m = MachineReader(cfg: cfg, store: store)
        let state = m.state
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button(action: open) {
                    HStack(spacing: 6) {
                        Image(systemName: Symbols.sf(cfg.icon, "fan.fill")).font(.system(size: 13, weight: .bold)).foregroundStyle(pal.accent)
                        Text(cfg.name).font(.m(14, .bold)).foregroundStyle(pal.text).lineLimit(1)
                        Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .bold)).foregroundStyle(pal.text3)
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(PressStyle(scale: 0.98))
                if state.switchable {
                    // arrêter toute la maison se confirme ; démarrer non
                    Button { if state.off { power(m) } else { stopping = true } } label: {
                        Image(systemName: "power").font(.system(size: 12, weight: .bold)).foregroundStyle(state.off ? pal.text3 : pal.onAccent)
                            .frame(width: 30, height: 30).background(state.off ? pal.control : pal.accent, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Marche / arrêt").disabled(!state.available)
                }
            }
            if let current = m.current {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(current).font(.m(34, .bold)).foregroundStyle(pal.text).tnum()
                    Text("°").font(.m(20, .bold)).foregroundStyle(pal.text2)
                }
            }
            Text(m.status).font(.m(12, .semibold)).foregroundStyle(m.fault != nil ? pal.coralText : pal.text2).lineLimit(2)
            HStack(spacing: 8) {
                ForEach(state.modes, id: \.self) { o in
                    let on = state.mode == o
                    Button {
                        guard !on else { return }
                        last = o
                        m.select(o)
                    } label: {
                        Text(m.label(o)).font(.m(14, .bold)).foregroundStyle(on ? pal.onAccent : pal.text).lineLimit(1)
                            .frame(maxWidth: .infinity).frame(height: 40).background(on ? pal.accent : pal.control, in: Capsule())
                    }.buttonStyle(PressStyle()).disabled(!state.available)
                }
            }
        }
        .padding(12)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .opacity(state.available ? 1 : 0.6)
        // un mode choisi ailleurs : le bouton marche doit redémarrer dans celui-là aussi
        .onChange(of: state.mode, initial: true) { _, mode in if let mode, !state.off { last = mode } }
        .alert("Couper \(cfg.name) ?", isPresented: $stopping) {
            Button("Annuler", role: .cancel) {}
            Button("Couper", role: .destructive) { power(MachineReader(cfg: cfg, store: store)) }
        } message: { Text("Tout le chauffage s’arrête.") }
    }

    private func power(_ m: MachineReader) {
        if !m.state.off, let mode = m.state.mode { last = mode }
        if let option = m.state.powerOption(last: last) { m.select(option) }
    }
}

/// Le panneau de la machine : absence et ses dates, température d'absence, relevés, erreur.
struct MachineSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    let cfg: PaddockConfig.Heating.Machine

    var body: some View {
        let m = MachineReader(cfg: cfg, store: store)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: Symbols.sf(cfg.icon, "fan.fill")).foregroundStyle(pal.accent)
                    Text(cfg.name).font(.m(24, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text)
                            .frame(width: 40, height: 40).background(pal.surface, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Fermer")
                }
                if let current = m.current {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(current)°").font(.m(44, .bold)).foregroundStyle(pal.text).tnum()
                        Text(cfg.temperatureName ?? "").font(.m(14, .semibold)).foregroundStyle(pal.text2)
                    }
                }
                if let a = cfg.absence {
                    Toggle(isOn: Binding(get: { m.absent }, set: { on in
                        store.optimistic(a.entity, state: on ? "on" : "off")
                        store.call("homeassistant", on ? "turn_on" : "turn_off", ["entity_id": a.entity])
                    })) { Text("Mode absence").font(.m(16, .bold)).foregroundStyle(pal.text) }
                        .tint(pal.accent)
                    if let from = a.from { date("Départ", from) }
                    if let to = a.to { date("Retour", to) }
                    // la température tenue pendant l'absence : celle du froid quand la maison rafraîchit
                    if let id = m.state.cooling ? (a.coolingTemperature ?? a.temperature) : a.temperature {
                        NumberRow(title: "Température d’absence", entity: id, inUse: false)
                    }
                }
                if !m.values.isEmpty || cfg.error != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(m.values.enumerated()), id: \.offset) { _, v in
                            HStack { Text(v.name); Spacer(); Text(v.value).tnum() }.font(.m(15, .semibold)).foregroundStyle(pal.text)
                        }
                        if cfg.error != nil {
                            Text(m.fault.map { "Erreur \($0)" } ?? "Aucune erreur").font(.m(14, .semibold)).foregroundStyle(m.fault != nil ? pal.coralText : pal.text3)
                        }
                    }
                    .padding(14).background(pal.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
            }
            .padding(20)
        }
    }

    private func date(_ title: String, _ entity: String) -> some View {
        let value = HeatingRules.date(store.e(entity))
        return DatePicker(selection: Binding(get: { value ?? Date() }, set: { d in
            let call = HeatingRules.dateCall(entity, d)
            store.optimistic(entity, state: entity.hasPrefix("input_datetime.") ? HeatingRules.local(d) : HADate.iso(d))
            HeatingSender.shared.send(entity, after: .seconds(1)) { store.call(call.domain, call.service, call.data) }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.m(16, .bold)).foregroundStyle(pal.text)
                if value == nil { Text("Non définie").font(.m(12, .semibold)).foregroundStyle(pal.text3) }
            }
        }
    }
}

/// Un réglage de température : son nom, − valeur +.
struct NumberRow: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let title: String
    let entity: String
    let inUse: Bool
    /// ce qui suit la valeur : « ° » pour une température, « h » pour une durée
    var unit = "°"

    var body: some View {
        let n = NumberSetting(store.e(entity))
        HStack(spacing: 10) {
            Text(title).font(.m(15, .bold)).foregroundStyle(pal.text)
            Spacer()
            round("minus", "\(title), moins") { if let v = n.stepped(-1) { HeatingSender.shared.number(entity, v, store: store) } }
            Text(n.value.map { unit == "°" ? "\(fmtOne($0))°" : "\(Heating.decimal($0)) \(unit)" } ?? "—").font(.m(18, .bold)).foregroundStyle(pal.text).tnum().frame(minWidth: 56)
            round("plus", "\(title), plus") { if let v = n.stepped(1) { HeatingSender.shared.number(entity, v, store: store) } }
        }
        .padding(.leading, 16).padding(6)
        .background(pal.surface, in: Capsule())
        .overlay { if inUse { Capsule().strokeBorder(pal.accent, lineWidth: 2) } }
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 40, height: 40).background(pal.control, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel(label)
    }
}

/// Les températures d'une pièce (celles du froid quand la maison rafraîchit) et celle en cours.
@MainActor
func temperaturesInUse(_ cfg: PaddockConfig.Heating.Zone, mode: String, store: HomeStore) -> (items: [(name: String, entity: String, inUse: Bool)], inUse: String?) {
    let house = HomeConfig.heating?.machine
    let cooling = mode == "cool" || (house.map { MachineReader(cfg: $0, store: store).state.cooling } ?? false)
    let profile = (cooling ? cfg.coolingProfile ?? cfg.profile : cfg.profile).flatMap(store.e)?.state
    let items = (cfg.temperatures ?? []).map { t in
        (name: t.name, entity: cooling ? t.cooling ?? t.entity : t.entity, inUse: profile != nil && t.when == profile)
    }
    return (items, items.first(where: \.inUse)?.name)
}
