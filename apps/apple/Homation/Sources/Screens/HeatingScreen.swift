import SwiftUI
import UIKit

/// Énergie › Chauffage : les pièces, le mode de la maison, les boutons et les relevés de `heating` dans paddock.yaml.
/// La même page que sur la tablette (`apps/tablet/src/pages/HeatingPage.tsx`, règles dans `packages/core/src/domain/heating.ts`).
struct HeatingScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @State private var panel: Int?
    @State private var machinePanel = false
    @Environment(\.wide) private var wide

    var body: some View {
        let cfg = HomeConfig.heating
        Columns {
            if let cfg {
                if let machine = cfg.machine { MachineTile(cfg: machine) { machinePanel = true }.fullWidth() }
                LazyVGrid(columns: wide ? [GridItem(.adaptive(minimum: 190), spacing: 10, alignment: .top)] : [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(Array(cfg.zones.enumerated()), id: \.offset) { i, z in ZoneTile(cfg: z) { panel = i } }
                }
                .fullWidth()
                if let mode = cfg.mode, let e = store.e(mode.entity), !e.strings("options").isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: mode.name) { EmptyView() }
                    let options = e.strings("options")
                    FlowLayout {
                        ForEach(options, id: \.self) { o in
                            let on = e.state == o
                            Button {
                                store.optimistic(mode.entity, state: o)
                                store.call(mode.entity.hasPrefix("select.") ? "select" : "input_select", "select_option", ["entity_id": mode.entity, "option": o])
                            } label: {
                                Text(mode.labels?[o] ?? (o.prefix(1).uppercased() + o.dropFirst())).font(.m(14, .bold))
                                    .foregroundStyle(on ? pal.onAccent : pal.text).padding(.horizontal, 16).frame(height: 40)
                                    .background(on ? pal.accent : pal.surface, in: Capsule())
                            }.buttonStyle(PressStyle()).disabled(!e.available)
                        }
                    }
                    }
                }
                if !cfg.actions.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Boutons") { EmptyView() }
                        ForEach(cfg.actions, id: \.entity) { HeatingActionRow(cfg: $0) }
                    }
                }
                if !cfg.readings.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Relevés") { EmptyView() }
                    VStack(spacing: 0) {
                        ForEach(Array(cfg.readings.enumerated()), id: \.offset) { i, r in
                            if i > 0 { Rectangle().fill(pal.track).frame(height: 1) }
                            HStack(spacing: 10) {
                                Image(systemName: Symbols.sf(r.icon, "gauge.medium")).font(.system(size: 14, weight: .semibold)).foregroundStyle(pal.text2).frame(width: 22)
                                Text(r.name).font(.m(15, .semibold)).foregroundStyle(pal.text)
                                Spacer()
                                Text(reading(r.entity)).font(.m(15, .bold)).foregroundStyle(pal.text).tnum()
                            }
                            .frame(height: 50)
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(pal.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                }
            }
        }
        .sheet(isPresented: $machinePanel) {
            if let machine = cfg?.machine {
                MachineSheet(cfg: machine).environment(\.pal, pal).environment(store)
                    .presentationDetents(.page).sheetGround(pal)
            }
        }
        .sheet(item: Binding(get: { panel.map(PanelID.init) }, set: { panel = $0?.id })) { p in
            if let z = cfg?.zones[safe: p.id] {
                ZonePanel(cfg: z).environment(\.pal, pal).environment(store)
                    .presentationDetents(.page).sheetGround(pal)
            }
        }
    }

    private struct PanelID: Identifiable { let id: Int }

    private func reading(_ entity: String) -> String { HeatingRules.reading(store.e(entity)) }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Une pièce, telle que la tablette la calcule (`toZone`).
struct Heating {
    let available: Bool
    let current: Double?
    let humidity: Double?
    let target: Double?
    let off: Bool
    let heating: Bool
    let controllable: Bool
    let adjustable: Bool
    let switchable: Bool
    let step: Double, min: Double, max: Double
    let mode: String
    let modes: [String]
    let fanMode: String?
    let fanModes: [String]
    let preset: String?
    let presets: [String]

    init(_ cfg: PaddockConfig.Heating.Zone, store: HomeStore) {
        let climate = cfg.entity.flatMap(store.e)
        let temperature = cfg.temperature.flatMap(store.e), setpoint = cfg.setpoint.flatMap(store.e)
        func num(_ e: HAEntity?) -> Double? { e.flatMap { $0.available ? Double($0.state) : nil } }
        current = num(temperature) ?? climate?.double("current_temperature")
        humidity = num(cfg.humidity.flatMap(store.e))
        off = climate == nil || climate?.state == "off"
        target = num(setpoint) ?? climate?.double("temperature")
        controllable = cfg.entity != nil && cfg.readOnly != true && cfg.setpoint == nil
        adjustable = controllable && climate?.double("temperature") != nil
        let ownModes = climate?.strings("hvac_modes") ?? []
        switchable = controllable && ownModes.contains("off")
        let s = climate?.double("target_temp_step") ?? 0
        step = s > 0 ? s : 0.5
        min = climate?.double("min_temp") ?? 5
        max = climate?.double("max_temp") ?? 30
        let up = climate?.available ?? false
        available = cfg.entity != nil ? up : (temperature?.available ?? false)
        mode = up ? climate!.state : ""
        modes = cfg.modes.map { m in ownModes.filter(m.contains) } ?? ownModes
        fanMode = climate?.string("fan_mode")
        preset = climate?.string("preset_mode")
        presets = climate?.strings("preset_modes") ?? []
        let ownFans = climate?.strings("fan_modes") ?? []
        fanModes = cfg.fanModes.map { f in f.keys.filter(ownFans.contains).sorted { (ownFans.firstIndex(of: $0) ?? 0) < (ownFans.firstIndex(of: $1) ?? 0) } } ?? ownFans
        let action = climate?.string("hvac_action")
        if let climate, up, !off {
            heating = action.map { $0 == "heating" } ?? (climate.state == "heat" && (current ?? 99) < (target ?? 0) - 0.05)
        } else { heating = false }
    }

    /// Le panneau vaut la peine : autre chose à choisir que marche / arrêt et la consigne.
    var hasPanel: Bool { controllable && (modes.filter { $0 != "off" }.count > 1 || fanModes.count > 1 || presets.count > 1) }

    func stepped(_ dir: Double, from: Double? = nil) -> Double? {
        guard adjustable, let t = from ?? target else { return nil }
        let next = ((t + dir * step) / step).rounded() * step
        let clamped = Swift.max(min, Swift.min(max, (next * 100).rounded() / 100))
        return clamped == t ? nil : clamped
    }

    static func decimal(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }
    static func presetSymbol(_ p: String) -> String {
        ["away": "snowflake", "eco": "leaf.fill", "comfort": "sun.max.fill", "boost": "bolt.fill", "home": "house.fill",
         "sleep": "moon.fill", "activity": "figure.walk", "prog": "calendar", "none": "nosign"][p] ?? "thermometer.medium"
    }
    static func modeName(_ m: String) -> String {
        ["off": "Arrêt", "heat": "Chauffage", "cool": "Froid", "auto": "Auto", "heat_cool": "Chaud / froid", "dry": "Déshum.", "fan_only": "Ventilation"][m] ?? m
    }
    static func modeSymbol(_ m: String) -> String {
        ["off": "power", "heat": "flame.fill", "cool": "snowflake", "auto": "a.circle.fill", "heat_cool": "thermometer.variable", "dry": "drop.fill", "fan_only": "fan.fill"][m] ?? "thermometer.medium"
    }

    func status(_ cfg: PaddockConfig.Heating.Zone) -> String {
        if !available { return cfg.entity != nil ? "Thermostat hors ligne" : "Sonde hors ligne" }
        if cfg.entity == nil { return "Température" }
        if off { return "Arrêté" }
        if heating { return "Chauffe en cours" }
        if !mode.isEmpty, mode != "heat" { return Self.modeName(mode) }
        return "Consigne atteinte"
    }
}

/// Envoie la consigne 0,6 s après le dernier appui ; la tuile suit tout de suite.
@MainActor private final class SetpointSender {
    static let shared = SetpointSender()
    private var tasks: [String: Task<Void, Never>] = [:]
    func send(_ entity: String, _ value: Double, store: HomeStore) {
        store.optimistic(entity, state: store.e(entity)?.state ?? "heat", attrs: ["temperature": value])
        tasks[entity]?.cancel()
        tasks[entity] = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            store.call("climate", "set_temperature", ["entity_id": entity, "temperature": value])
        }
    }
}

/// Une pièce : sa température, sa consigne (− / +), marche / arrêt ; un appui ouvre ses modes quand elle en a.
struct ZoneTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let cfg: PaddockConfig.Heating.Zone
    var compact = false
    let open: () -> Void

    var body: some View {
        let z = Heating(cfg, store: store)
        let extra = cfg.temperatures?.isEmpty == false || cfg.override != nil
        let inUse = z.off ? nil : temperaturesInUse(cfg, mode: z.mode, store: store).inUse
        Button { if z.hasPanel || extra || (compact && z.adjustable) { open() } } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: Symbols.sf(cfg.icon, "thermometer.medium")).font(.system(size: 13, weight: .bold))
                        .foregroundStyle(z.heating ? pal.coralText : pal.accent)
                    Text(cfg.name).font(.m(14, .bold)).foregroundStyle(pal.text).lineLimit(1)
                    Spacer(minLength: 0)
                    if z.switchable {
                        Button { power(z) } label: {
                            Image(systemName: "power").font(.system(size: 12, weight: .bold)).foregroundStyle(z.off ? pal.text3 : pal.onAccent)
                                .frame(width: 30, height: 30).background(z.off ? pal.control : pal.accent, in: Circle())
                        }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Marche / arrêt")
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(z.current.map(Heating.decimal) ?? "—").font(.m(34, .bold)).foregroundStyle(pal.text).tnum()
                    Text("°").font(.m(20, .bold)).foregroundStyle(pal.text2)
                    if let h = z.humidity { Text("  \(Int(h.rounded())) %").font(.m(13, .semibold)).foregroundStyle(pal.text2) }
                }
                Text(z.status(cfg)).font(.m(12, .semibold)).foregroundStyle(z.heating ? pal.coralText : pal.text2).lineLimit(1)
                if let t = z.target {
                    HStack(spacing: 6) {
                        if z.adjustable && !compact { stepButton("minus") { step(z, -1) } }
                        VStack(spacing: 0) {
                            Text("\(Heating.decimal(t))°").font(.m(16, .bold)).foregroundStyle(z.off ? pal.text3 : pal.text).tnum()
                            // la tuile est étroite : la température en cours prend la place du mot « consigne »
                            Text(inUse ?? (cfg.setpoint != nil ? "calculée" : "consigne")).font(.m(10, .semibold))
                                .foregroundStyle(inUse != nil ? pal.accentText : pal.text3).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        if z.adjustable && !compact { stepButton("plus") { step(z, 1) } }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .opacity(z.available ? 1 : 0.6)
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    private func stepButton(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 36, height: 36).background(pal.control, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel(symbol == "plus" ? "Plus chaud" : "Moins chaud")
    }

    private func step(_ z: Heating, _ dir: Double) {
        guard let entity = cfg.entity, let v = z.stepped(dir) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        SetpointSender.shared.send(entity, v, store: store)
    }

    private func power(_ z: Heating) {
        guard let entity = cfg.entity else { return }
        // allumer veut dire chauffer : une clim rallumée dans son dernier mode pourrait refroidir
        if !z.off {
            store.optimistic(entity, state: "off"); store.call("climate", "turn_off", ["entity_id": entity])
        } else if store.e(entity)?.strings("hvac_modes").contains("heat") == true {
            store.optimistic(entity, state: "heat"); store.call("climate", "set_hvac_mode", ["entity_id": entity, "hvac_mode": "heat"])
        } else {
            store.call("climate", "turn_on", ["entity_id": entity])
        }
    }
}

/// Le panneau d'une pièce : consigne, mode, ventilation.
private struct ZonePanel: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    let cfg: PaddockConfig.Heating.Zone

    var body: some View {
        let z = Heating(cfg, store: store)
        let temps = temperaturesInUse(cfg, mode: z.mode, store: store)
        let forced = cfg.override.flatMap { store.e($0.entity) }?.state == "on"
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: Symbols.sf(cfg.icon, "thermometer.medium")).foregroundStyle(pal.accent)
                    Text(cfg.name).font(.m(24, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text)
                            .frame(width: 40, height: 40).background(pal.surface, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Fermer")
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("\(z.current.map(Heating.decimal) ?? "—")°").font(.m(44, .bold)).foregroundStyle(pal.text).tnum()
                    Text(z.status(cfg)).font(.m(14, .semibold)).foregroundStyle(z.heating ? pal.coralText : pal.text2)
                }
                if let t = z.target, let entity = cfg.entity {
                    HStack(spacing: 12) {
                        round("minus") { if let v = z.stepped(-1) { SetpointSender.shared.send(entity, v, store: store) } }
                        VStack(spacing: 0) {
                            Text("\(Heating.decimal(t))°").font(.m(30, .bold)).foregroundStyle(pal.text).tnum()
                            (Text("consigne").foregroundStyle(pal.text3)
                                + Text(z.off ? "" : temps.inUse.map { " · \($0)" } ?? "").foregroundStyle(pal.accentText))
                                .font(.m(12, .semibold))
                        }.frame(maxWidth: .infinity)
                        round("plus") { if let v = z.stepped(1) { SetpointSender.shared.send(entity, v, store: store) } }
                    }
                    .padding(14).background(pal.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                if !z.modes.isEmpty, let entity = cfg.entity {
                    Text("Mode").font(.m(13, .bold)).foregroundStyle(pal.text3)
                    FlowLayout {
                        ForEach(z.modes, id: \.self) { m in
                            let on = (z.off ? "off" : z.mode) == m
                            Button {
                                guard m != z.mode else { return }
                                store.optimistic(entity, state: m)
                                store.call("climate", "set_hvac_mode", ["entity_id": entity, "hvac_mode": m])
                            } label: {
                                HStack(spacing: 6) { Image(systemName: Heating.modeSymbol(m)).font(.system(size: 12, weight: .bold)); Text(Heating.modeName(m)).font(.m(14, .bold)) }
                                    .foregroundStyle(on ? pal.onAccent : pal.text).padding(.horizontal, 14).frame(height: 40)
                                    .background(on ? pal.accent : pal.control, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
                if !z.presets.isEmpty, z.controllable, let entity = cfg.entity {
                    Text("Préréglage").font(.m(13, .bold)).foregroundStyle(pal.text3)
                    FlowLayout {
                        ForEach(z.presets, id: \.self) { p in
                            let on = z.preset == p
                            Button {
                                guard !on else { return }
                                store.optimistic(entity, state: store.e(entity)?.state ?? "", attrs: ["preset_mode": p])
                                store.call("climate", "set_preset_mode", ["entity_id": entity, "preset_mode": p])
                            } label: {
                                HStack(spacing: 6) { Image(systemName: Heating.presetSymbol(p)).font(.system(size: 12, weight: .bold)); Text(AutoDevice.presetLabel(p)).font(.m(14, .bold)) }
                                    .foregroundStyle(on ? pal.onAccent : pal.text).padding(.horizontal, 14).frame(height: 40)
                                    .background(on ? pal.accent : pal.control, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
                if !z.fanModes.isEmpty, let entity = cfg.entity {
                    Text("Ventilation").font(.m(13, .bold)).foregroundStyle(pal.text3)
                    FlowLayout {
                        ForEach(z.fanModes, id: \.self) { f in
                            let on = z.fanMode == f
                            Button {
                                guard !on else { return }
                                store.optimistic(entity, state: store.e(entity)?.state ?? "", attrs: ["fan_mode": f])
                                store.call("climate", "set_fan_mode", ["entity_id": entity, "fan_mode": f])
                            } label: {
                                Text(cfg.fanModes?[f] ?? f).font(.m(14, .bold)).foregroundStyle(on ? pal.onAccent : pal.text)
                                    .padding(.horizontal, 16).frame(height: 40).background(on ? pal.accent : pal.control, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
                if !temps.items.isEmpty {
                    Text("Températures").font(.m(13, .bold)).foregroundStyle(pal.text3)
                    ForEach(temps.items, id: \.entity) { NumberRow(title: $0.name, entity: $0.entity, inUse: $0.inUse) }
                }
                if let o = cfg.override, forced {
                    // comme sur la tablette : la durée en pastille, puis le temps restant et le retour en couleur chaude
                    if let d = o.duration {
                        NumberRow(title: "Durée de dérogation", entity: d, inUse: false, unit: "h")
                    } else {
                        Text("Dérogation").font(.m(13, .bold)).foregroundStyle(pal.text3)
                    }
                    HStack(spacing: 10) {
                        if let left = o.remaining.flatMap(store.e), left.available {
                            Text("\(HeatingRules.reading(left)) restant").font(.m(14, .bold)).foregroundStyle(pal.text3)
                        }
                        Spacer(minLength: 0)
                        Button {
                            store.optimistic(o.entity, state: "off")
                            store.call("homeassistant", "turn_off", ["entity_id": o.entity])
                        } label: {
                            HStack(spacing: 6) { Image(systemName: "arrow.uturn.backward").font(.system(size: 13, weight: .bold)); Text("Revenir au programme").font(.m(15, .bold)) }
                                .foregroundStyle(pal.onAccent).padding(.horizontal, 18).frame(height: 48).background(pal.coral, in: Capsule())
                        }.buttonStyle(PressStyle())
                    }
                }
            }
            .padding(20)
        }
    }

    private func round(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 52, height: 52).background(pal.control, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9))
    }
}

/// Un bouton du chauffage : un interrupteur (input_boolean, switch…) ou un lancement (script, scène, bouton).
struct HeatingActionRow: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let cfg: PaddockConfig.Heating.Action
    /// a quick action of `home.actions` with a code on the phone: asked before the press
    var code: String? = nil
    @State private var started = false
    @State private var asking = false
    @State private var typed = ""

    private var runs: Bool { ["script", "scene", "button", "input_button"].contains(cfg.entity.split(separator: ".").first.map(String.init) ?? "") }

    var body: some View {
        let e = store.e(cfg.entity)
        let available = e?.available ?? false
        let active = e?.state == "on"
        let detail = !available ? "Indisponible" : !runs ? (cfg.detail ?? (active ? "Activé" : "Désactivé"))
            : started ? "Lancé" : active ? "En cours" : (cfg.detail ?? "Appuyer pour lancer")
        Button { if code != nil { typed = ""; asking = true } else { press(active: active) } } label: {
            HStack(spacing: 12) {
                IconCircle(symbol: started ? "checkmark" : Symbols.sf(cfg.icon, "flame.fill"), size: 44,
                           bg: active || started ? pal.on : pal.control, fg: active || started ? pal.accentText : pal.text)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cfg.name).font(.m(16, .bold)).foregroundStyle(pal.text).lineLimit(1)
                    Text(detail).font(.m(13, .medium)).foregroundStyle(pal.text2).lineLimit(2)
                }
                Spacer(minLength: 4)
                if !runs { PillToggle(on: active) }
            }
            .padding(12)
            .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .opacity(available ? 1 : 0.6)
        }
        .buttonStyle(PressStyle()).disabled(!available)
        .alert(cfg.name, isPresented: $asking) {
            SecureField("Code", text: $typed).keyboardType(.numberPad)
            Button("Annuler", role: .cancel) {}
            Button("OK") { if typed == code { press(active: active) } else { UINotificationFeedbackGenerator().notificationOccurred(.error) } }
        } message: { Text("Tapez le code") }
    }

    private func press(active: Bool) {
        let domain = String(cfg.entity.split(separator: ".").first ?? "")
        if !runs {
            store.optimistic(cfg.entity, state: active ? "off" : "on")
            store.call("homeassistant", active ? "turn_off" : "turn_on", ["entity_id": cfg.entity])
            return
        }
        // un script déjà en cours n'est pas relancé, ni arrêté d'ici
        guard !active else { return }
        store.call(domain, domain.hasSuffix("button") ? "press" : "turn_on", ["entity_id": cfg.entity])
        withAnimation { started = true }
        Task { try? await Task.sleep(for: .seconds(1.8)); withAnimation { started = false } }
    }
}
