import SwiftUI

struct ThermostatCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.wide) private var wide
    @State private var pendingTarget: Double?
    @State private var commit: Task<Void, Never>?
    @State private var machinePanel = false

    private let modeLabels: [(String, String, String)] = [("heat", "Chauffe", "flame.fill"), ("cool", "Froid", "snowflake"), ("heat_cool", "Chaud/Froid", "thermometer.medium"), ("off", "Arrêt", "power"), ("auto", "Auto", "clock.fill")]
    private let presetLabels: [(String, String)] = [("away", "Hors-gel"), ("eco", "Éco"), ("comfort", "Confort"), ("boost", "Boost")]

    var body: some View {
        if let c = store.e(HomeConfig.climate) {
            let modes = c.strings("hvac_modes")
            let target = pendingTarget ?? c.double("temperature")
            // radiateurs sans sonde (Heatzy) : on affiche la température du bureau
            let current = c.double("current_temperature") ?? store.num(HomeConfig.tempBureau)
            let heating = HeatingRules.isHeating(mode: c.state, action: c.string("hvac_action"), current: current, target: target)
            let cooling = c.string("hvac_action") == "cooling"
            // ce que le chauffage de paddock.yaml sait de ce thermostat
            let zone = HomeConfig.heating?.zones.first { $0.entity == HomeConfig.climate }
            let inUse = zone.flatMap { temperaturesInUse($0, mode: c.state, store: store).inUse }
            let shown = HeatingRules.thermostatModes(modes)
            let usesTemp = c.double("temperature") != nil || ((c.int("supported_features") ?? 0) & 1) == 1
            Card(bg: heating ? pal.heat : nil, padding: 16) {
                VStack(spacing: 14) {
                    HStack {
                        Text(HomeConfig.climateName.isEmpty ? c.name : HomeConfig.climateName).font(.m(16, .bold)).foregroundStyle(pal.text)
                        Spacer()
                        HStack(spacing: 5) {
                            Image(systemName: heating ? "flame.fill" : cooling ? "snowflake" : c.state == "off" ? "power" : "pause.circle")
                                .symbolEffect(.pulse, options: .repeating, isActive: heating)
                            Text(heating ? "Chauffe en cours" : cooling ? "Refroidit" : c.state == "off" ? "Arrêté" : "Au repos")
                        }
                        .font(.m(13, .semibold)).foregroundStyle(heating ? pal.coralText : pal.text2)
                    }
                    // modes
                    HStack(spacing: 4) {
                        ForEach(modeLabels.filter { shown.contains($0.0) }, id: \.0) { m in
                            let a = c.state == m.0
                            Button { store.climate(hvac: m.0) } label: {
                                HStack(spacing: 6) { Image(systemName: m.2).font(.system(size: 12, weight: .bold)); Text(m.1).font(.m(15, .bold)) }
                                    // as on the tablet: the mode that costs has the colour of the fire, Off stays neutral
                                    .foregroundStyle(!a ? pal.text2 : m.0 == "heat" ? Color(hex: 0x2A1206) : m.0 == "off" ? pal.text : pal.onAccent)
                                    .frame(maxWidth: .infinity).frame(height: 40)
                                    .background(!a ? .clear : m.0 == "heat" ? pal.coral : m.0 == "off" ? pal.track : pal.accent, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }
                    .padding(4).background(pal.seg, in: Capsule())

                    if usesTemp {
                        HStack(alignment: .center) {
                            // a column of the iPad is narrower than a phone
                            BigNumber(value: current, size: wide ? 50 : 62)
                            Spacer(minLength: 4)
                            HStack(spacing: wide ? 6 : 10) {
                                SquareButton(symbol: "minus", size: 46, bg: pal.control) { bump(-0.5, from: target) }.clipShape(Circle())
                                VStack(spacing: 0) {
                                    Text(target.map { Fmt.n($0) + "°" } ?? "—").font(.m(22, .bold)).foregroundStyle(pal.text).tnum().lineLimit(1).fixedSize()
                                    Text("consigne").font(.m(12, .medium)).foregroundStyle(pal.text3).lineLimit(1).fixedSize()
                                    // la température en cours, sur sa ligne : la tuile n'est pas assez large pour les deux
                                    if c.state != "off", let inUse {
                                        Text(inUse).font(.m(12, .bold)).foregroundStyle(pal.accentText).lineLimit(1)
                                    }
                                }
                                SquareButton(symbol: "plus", size: 46, bg: pal.control) { bump(0.5, from: target) }.clipShape(Circle())
                            }
                        }
                        notice(zone)
                        Ruler(current: current, target: target)
                    } else {
                        HStack(alignment: .center) {
                            BigNumber(value: current, size: 54)
                            Spacer()
                        }
                        notice(zone)
                        let presets = c.strings("preset_modes")
                        HStack(spacing: 6) {
                            ForEach(presetLabels.filter { presets.contains($0.0) }, id: \.0) { p in
                                let a = c.string("preset_mode") == p.0
                                Button { store.climate(preset: p.0) } label: {
                                    Text(p.1).font(.m(14, .bold)).foregroundStyle(a ? pal.onAccent : pal.text)
                                        .frame(maxWidth: .infinity).frame(height: 40)
                                        .background(a ? pal.accent : pal.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }.buttonStyle(PressStyle())
                            }
                        }
                    }
                }
                // le feu, derrière le contenu ; plus haut quand les boutons de préréglage couvrent le bas
                .background {
                    Flames(active: heating, height: usesTemp ? 0.36 : 0.5)
                        .padding(-16)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
            }
            .overlay {
                if heating { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(pal.heatLine, lineWidth: 2) }
            }
            .animation(.easeOut(duration: 0.4), value: heating)
            .sheet(isPresented: $machinePanel) {
                if let machine = HomeConfig.heating?.machine {
                    MachineSheet(cfg: machine).environment(\.pal, pal).environment(store)
                }
            }
        }
    }

    /// L'absence de la maison, sinon la dérogation de la pièce ; rien le reste du temps.
    @ViewBuilder private func notice(_ zone: PaddockConfig.Heating.Zone?) -> some View {
        let house = HomeConfig.heating?.machine.map { MachineReader(cfg: $0, store: store) }
        let forced = zone?.override.map { store.e($0.entity)?.state == "on" } ?? false
        switch HeatingRules.homeNotice(absent: house?.absent ?? false, forced: forced) {
        case .absence:
            Button { machinePanel = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "suitcase.fill")
                    Text(house?.back.map { "Absence jusqu’au \($0.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))" } ?? "Absence")
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(pal.text3)
                }
                .font(.m(14, .bold)).foregroundStyle(pal.text)
                .padding(.horizontal, 16).frame(height: 48).background(pal.seg, in: Capsule())
            }.buttonStyle(PressStyle())
        case .override:
            if let o = zone?.override {
                let left = o.remaining.flatMap(store.e)
                let text = "Dérogation" + (left.map { $0.available ? " · \(HeatingRules.reading($0)) restant" : "" } ?? "")
                let words = Text(text).font(.m(14, .bold)).foregroundStyle(pal.text).lineLimit(1).fixedSize()
                let back = Button {
                    store.optimistic(o.entity, state: "off")
                    store.call("homeassistant", "turn_off", ["entity_id": o.entity])
                } label: {
                    HStack(spacing: 6) { Image(systemName: "arrow.uturn.backward"); Text("Revenir au programme") }
                        .font(.m(14, .bold)).foregroundStyle(pal.onAccent).fixedSize()
                        .padding(.horizontal, 16).frame(height: 40).background(pal.coral, in: Capsule())
                }.buttonStyle(PressStyle())
                // sur une ligne quand elle tient, sinon le bouton passe dessous
                ViewThatFits(in: .horizontal) {
                    HStack { words; Spacer(); back }.padding(.leading, 16).padding(4).background(pal.seg, in: Capsule())
                    VStack(spacing: 8) { words; back }.frame(maxWidth: .infinity).padding(10).background(pal.seg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
            }
        case nil:
            EmptyView()
        }
    }

    private func bump(_ d: Double, from t: Double?) {
        let c = store.e(HomeConfig.climate)
        let lo = c?.double("min_temp") ?? 7, hi = c?.double("max_temp") ?? 30
        let v = min(hi, max(lo, (t ?? 20) + d))
        pendingTarget = v
        commit?.cancel()
        commit = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            store.climate(target: v)
            try? await Task.sleep(for: .seconds(3))
            pendingTarget = nil
        }
    }
}

/// Règle 16 → 26 °C de la maquette : graduations dorées jusqu'à la consigne, point = température actuelle.
struct Ruler: View {
    @Environment(\.pal) private var pal
    let current: Double?
    let target: Double?
    private let lo = 16.0, hi = 26.0
    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                let n = Int((hi - lo) / 0.5)
                let x: (Double) -> CGFloat = { CGFloat(($0 - lo) / (hi - lo)) * g.size.width }
                ZStack(alignment: .topLeading) {
                    ForEach(0...n, id: \.self) { i in
                        let v = lo + Double(i) * 0.5
                        let major = i % 2 == 0
                        Capsule().fill(target.map { v <= $0 } == true ? pal.accent : pal.tickOff)
                            .frame(width: 2, height: major ? 36 : 24)
                            .position(x: x(v), y: 26)
                    }
                    if let t = target {
                        Capsule().fill(pal.accent).frame(width: 4, height: 46).position(x: x(min(hi, max(lo, t))), y: 31)
                    }
                    if let c = current {
                        Circle().fill(pal.text).frame(width: 9, height: 9).position(x: x(min(hi, max(lo, c))), y: 2)
                    }
                }
            }
            .frame(height: 56)
            HStack {
                ForEach([16, 18, 20, 22, 24, 26], id: \.self) { v in
                    Text("\(v)°").font(.m(11, .semibold)).foregroundStyle(pal.text3)
                    if v != 26 { Spacer() }
                }
            }
        }
        .animation(.easeOut(duration: 0.25), value: target)
    }
}

/// One garage door or gate: its name, what it shows, and the button that opens or closes it.
struct GateCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let gate: HomeConfig.GateSpec
    @State private var asking = false
    private var holds: [(id: String, label: String, symbol: String)] {
        [(gate.hold, "Portail entier", "door.sliding.right.hand.open"), (gate.pedestrianHold, "Piéton seulement", "figure.walk")]
            .compactMap { id, label, symbol in
                guard let id, store.e(id)?.available == true else { return nil }
                return (id, label, symbol)
            }
    }
    private func detail(_ g: HomeStore.GateState, _ label: String) -> String {
        if let held = g.held { return held == gate.pedestrianHold ? "Piéton maintenu" : "Maintenu ouvert" }
        if g.state == "closed" { return "\(gate.name) fermé" }
        return g.state == "open" ? "\(gate.name) ouvert" : label
    }
    var body: some View {
        // a timed gate (no cover, no sensor) goes back to closed by itself: the card looks again every few seconds
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let g = store.gateState(gate, now: context.date)
            let open = g.state == "open"
            let moving = g.state == "opening" || g.state == "closing"
            let resting = g.held == nil && store.gateResting(gate, now: context.date)
            let busy = resting || (moving && !g.stoppable) || (!gate.isCover && gate.sensor == nil && open)
            let label = !g.available ? "Hors ligne" : ["open": "Ouvert", "closed": "Fermé", "opening": "Ouverture…", "closing": "Fermeture…"][g.state] ?? g.state
            let symbol = gate.type == "portail" ? (open ? "door.sliding.right.hand.open" : "door.sliding.right.hand.closed") : (open ? "door.garage.open" : "door.garage.closed")
            // on a gate with a padlock, the coloured card means "held": open for a passage looks as usual
            Card(bg: g.held != nil ? pal.coral.opacity(0.3) : moving && holds.isEmpty ? pal.gateMoving : nil, padding: 14) {
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        IconCircle(symbol: symbol, size: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(gate.name).font(.m(16, .bold)).foregroundStyle(pal.text)
                            Text(g.held == nil && !open && store.pedestrianOpen(gate, now: context.date) ? "Piéton ouvert" : detail(g, label)).font(.m(13, .medium)).foregroundStyle(pal.text2)
                        }
                        Spacer()
                        Text(label).font(.m(28, .regular)).foregroundStyle(moving && holds.isEmpty ? pal.coralText : pal.text)
                        if !holds.isEmpty {
                            Button {
                                if let id = g.held { store.gateHold(id, on: false) } else { asking = true }
                            } label: {
                                Image(systemName: g.held == nil ? "lock.open" : "lock.fill").font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(g.held == nil ? pal.text : pal.coralText).frame(width: 42, height: 42).background(pal.control, in: Circle())
                            }
                            .buttonStyle(PressStyle(scale: 0.94))
                            .accessibilityLabel(g.held == nil ? "Maintenir ouvert" : "Lever le maintien")
                        }
                    }
                    HStack(spacing: 8) {
                        Button { store.gatePress(gate) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: symbol)
                                Text(g.stoppable ? "Arrêter" : busy ? "Patientez…" : open ? "Fermer" : "Ouvrir").font(.m(16, .bold))
                            }
                            .foregroundStyle(pal.text).frame(maxWidth: .infinity).frame(height: 54)
                            .background(pal.control, in: Capsule())
                        }.buttonStyle(PressStyle(scale: 0.98)).disabled(busy || !g.available || g.held != nil)
                        if gate.pedestrian != nil {
                            Button { store.gatePedestrian(gate) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "figure.walk")
                                    Text(store.pedestrianOpen(gate, now: context.date) || resting ? "Patientez…" : "Piéton").font(.m(16, .bold))
                                }
                                .foregroundStyle(pal.text).frame(maxWidth: .infinity).frame(height: 54)
                                .background(pal.control, in: Capsule())
                            }.buttonStyle(PressStyle(scale: 0.98)).disabled(resting || g.state != "closed" || !g.available || g.held != nil)
                        }
                    }
                }
            }
            .confirmationDialog("Laisser ouvert ?", isPresented: $asking, titleVisibility: .visible) {
                ForEach(holds, id: \.id) { h in Button(h.label) { store.gateHold(h.id, on: true) } }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Il reste ouvert tant que le cadenas est fermé.")
            }
        }
    }
}
