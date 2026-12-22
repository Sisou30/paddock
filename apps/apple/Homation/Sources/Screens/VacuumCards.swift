import SwiftUI

enum VacuumText {
    static func state(_ s: String) -> String {
        ["docked": "À la base", "cleaning": "Nettoyage en cours", "returning": "Retour à la base", "paused": "En pause",
         "idle": "En attente", "error": "Erreur", "unavailable": "Hors ligne"][s] ?? "Indisponible"
    }
}

/// Modes du ROMO S vus comme « quoi × intensité » (voir `HomeConfig.vacuumOptions`).
enum VacuumMode {
    struct Choice: Equatable { var kind: String; var level: String }

    static var preset: Choice { Choice(kind: HomeConfig.vacuumDefault.kind, level: HomeConfig.vacuumDefault.level) }

    /// option du select → choix (nil si l'option n'est pas dans la grille)
    static func choice(of option: String?) -> Choice? {
        guard let option else { return nil }
        for (kind, levels) in HomeConfig.vacuumOptions {
            if let level = levels.first(where: { $0.value == option })?.key { return Choice(kind: kind, level: level) }
        }
        return nil
    }

    /// choix → option du select (nil si la combinaison n'existe pas ou que le robot ne la propose pas)
    static func option(_ c: Choice, offered: [String]) -> String? {
        guard let o = HomeConfig.vacuumOptions[c.kind]?[c.level], offered.isEmpty || offered.contains(o) else { return nil }
        return o
    }

    /// garde un choix valide : intensité par défaut puis la première qui existe pour ce type
    static func fix(_ c: Choice, offered: [String]) -> Choice {
        if option(c, offered: offered) != nil { return c }
        let levels = [HomeConfig.vacuumDefault.level] + HomeConfig.vacuumLevels.map(\.id)
        if let l = levels.first(where: { option(Choice(kind: c.kind, level: $0), offered: offered) != nil }) { return Choice(kind: c.kind, level: l) }
        return c
    }
}

/// Onglet Maison › Ménage : le robot de la maison, et le second s'il y en a un.
struct CleaningScreen: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HouseVacuumCard()
            if !HomeConfig.vacuum.isEmpty { OfficeVacuumCard() }
        }
        .padding(.top, 6)
    }
}

/// DJI ROMO S : mode « quoi × intensité », pièces regroupées en zones (détail pièce par pièce sur demande).
struct HouseVacuumCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @State private var rooms: Set<String> = []
    /// mode préparé pour le prochain passage (nil = mode par défaut)
    @State private var next: VacuumMode.Choice?
    @State private var detail = false
    /// a robot without a grid: the kind and fan speed prepared for the next run
    @State private var nextKind: String?
    @State private var nextLevel: String?

    var body: some View {
        let v = store.e(HomeConfig.vacuumHouse)
        let s = v?.state ?? "unavailable"
        let busy = ["cleaning", "returning", "paused"].contains(s)
        let mode = store.e(HomeConfig.vacuumHouseMode)
        let offered = mode?.strings("options") ?? []
        let err = store.e(HomeConfig.vacuumHouseError)?.state
        // en cours de nettoyage : le mode réel du robot ; sinon celui préparé pour le prochain passage
        let choice: VacuumMode.Choice? = busy ? VacuumMode.choice(of: mode?.state) : VacuumMode.fix(next ?? VacuumMode.preset, offered: offered)
        let zone = HomeConfig.vacuumZones.first { Set($0.rooms) == rooms }
        let grid = !HomeConfig.vacuumOptions.isEmpty
        VStack(spacing: 8) {
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        IconCircle(symbol: "fan.fill", size: 50, bg: busy ? pal.accent : pal.control, fg: busy ? pal.onAccent : pal.text)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(HomeConfig.vacuumHouseName).font(.m(13, .medium)).foregroundStyle(pal.text2)
                            Text(s == "docked" && (battery(v) ?? 100) < 100 ? "En charge" : VacuumText.state(s)).font(.m(20, .bold)).foregroundStyle(s == "error" ? pal.coralText : pal.text)
                            if let err, err != "no_error", err != "unknown", err != "unavailable" {
                                Text(err.replacingOccurrences(of: "_", with: " ").capitalizedFirst).font(.m(12, .semibold)).foregroundStyle(pal.coralText)
                            }
                        }
                        Spacer()
                        // as on the tablet: the current preset of `mode`, a tap takes the next one
                        if !grid, let mode, mode.available, !offered.isEmpty {
                            SmallButton(title: HomeConfig.vacuumModes[mode.state] ?? mode.state, symbol: "arrow.triangle.2.circlepath", active: false) {
                                let next = offered[((offered.firstIndex(of: mode.state) ?? -1) + 1) % offered.count]
                                nextKind = nil
                                store.optimistic(HomeConfig.vacuumHouseMode, state: next)
                                store.call("select", "select_option", ["entity_id": HomeConfig.vacuumHouseMode, "option": next])
                            }
                        }
                    }
                    if !grid { readings(v) }
                    if !grid { pickers(v, busy: busy) }
                    // mode de nettoyage : quoi, puis intensité
                    if grid, let mode, mode.available, let choice {
                        VStack(spacing: 6) {
                            ChoiceRow(items: HomeConfig.vacuumKinds.map { ($0.id, $0.label, $0.symbol, true) }, selection: choice.kind) {
                                setMode(VacuumMode.Choice(kind: $0, level: choice.level), busy: busy, offered: offered)
                            }
                            ChoiceRow(items: HomeConfig.vacuumLevels.map { l in
                                (l.id, l.label, l.symbol, VacuumMode.option(VacuumMode.Choice(kind: choice.kind, level: l.id), offered: offered) != nil)
                            }, selection: choice.level) {
                                setMode(VacuumMode.Choice(kind: choice.kind, level: $0), busy: busy, offered: offered)
                            }
                        }
                    }
                    // pièces, regroupées en zones ; sans zones, une à une ; sans pièces, rien
                    if !HomeConfig.vacuumZones.isEmpty {
                        HStack {
                            Text(rooms.isEmpty ? "Toucher une zone pour la choisir" : Fmt.plural(rooms.count, "pièce choisie", "pièces choisies"))
                                .font(.m(13, .bold)).foregroundStyle(pal.text2).lineLimit(1).minimumScaleFactor(0.85)
                            Spacer()
                            if !rooms.isEmpty {
                                SmallButton(title: "Effacer", active: false) { rooms = [] }
                            }
                            SmallButton(title: "Détail", symbol: detail ? "chevron.up" : "chevron.down", active: detail) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { detail.toggle() }
                            }
                        }
                        if detail {
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(HomeConfig.vacuumZones, id: \.id) { z in
                                    VStack(alignment: .leading, spacing: 6) {
                                        ZoneButton(zone: z, rooms: rooms, compact: true) { toggleZone(z.rooms) }
                                        FlowLayout(spacing: 6) {
                                            ForEach(z.rooms, id: \.self) { area in
                                                roomChip(area)
                                            }
                                        }
                                    }
                                }
                            }
                        } else {
                            HStack(spacing: 8) {
                                ForEach(HomeConfig.vacuumZones, id: \.id) { z in
                                    ZoneButton(zone: z, rooms: rooms, compact: false) { toggleZone(z.rooms) }
                                }
                            }
                        }
                    } else if !HomeConfig.vacuumRooms.isEmpty {
                        HStack {
                            Text(rooms.isEmpty ? "Toucher pour choisir les pièces" : Fmt.plural(rooms.count, "pièce choisie", "pièces choisies"))
                                .font(.m(13, .bold)).foregroundStyle(pal.text2)
                            Spacer()
                            if !rooms.isEmpty { SmallButton(title: "Effacer", active: false) { rooms = [] } }
                        }
                        FlowLayout(spacing: 6) {
                            ForEach(HomeConfig.vacuumRooms.map(\.area), id: \.self) { roomChip($0) }
                        }
                    }
                }
            }
            let title = RobotRules.startTitle(selected: rooms.count, zone: zone?.name, paused: s == "paused", hasRooms: !HomeConfig.vacuumRooms.isEmpty)
            let canPause = RobotRules.canPause(supportedFeatures: v?.int("supported_features"))
            VacuumAction(icon: "play.fill", title: title, primary: !rooms.isEmpty || !busy, enabled: s != "unavailable" && (!rooms.isEmpty || s != "cleaning")) {
                let order = HomeConfig.vacuumRooms.map(\.area).filter { rooms.contains($0) }
                let option = busy ? nil : choice.flatMap { VacuumMode.option($0, offered: offered) }
                if grid { store.startHouseVacuum(mode: option, rooms: order) }
                else { store.startGenericVacuum(kind: busy ? nil : nextKind, level: busy ? nil : nextLevel, rooms: order) }
                rooms = []; next = nil; nextKind = nil; nextLevel = nil
            }
            HStack(spacing: 8) {
                VacuumAction(icon: canPause ? "pause.fill" : "stop.fill", title: canPause ? "Pause" : "Stop", primary: false, enabled: s == "cleaning") { store.vacuum(canPause ? "pause" : "stop", HomeConfig.vacuumHouse) }
                VacuumAction(icon: "house.fill", title: "À la base", primary: false, enabled: ["cleaning", "paused", "idle", "error"].contains(s)) { store.vacuum("return_to_base", HomeConfig.vacuumHouse) }
            }
        }
    }

    /// Battery, the room, and while it cleans the progress and area.
    private func readingParts(_ v: HAEntity?) -> [String] {
        let r = HomeConfig.vacuumHouseRobot
        var parts = battery(v).map { ["Batterie \(Int($0)) %"] } ?? []
        let cleaning = v?.state == "cleaning"
        for id in [r?.currentRoom, cleaning ? r?.progress : nil, cleaning ? r?.cleanedArea : nil] {
            let e = id.flatMap { store.e($0) }
            if let text = RobotRules.reading(e?.state, unit: e?.string("unit_of_measurement")) { parts.append(text) }
        }
        return parts
    }

    /// The readings, then the attention sensors that are on.
    @ViewBuilder private func readings(_ v: HAEntity?) -> some View {
        let parts = readingParts(v)
        let alerts = (HomeConfig.vacuumHouseRobot?.alerts ?? []).compactMap { store.e($0) }.filter { $0.state == "on" }.map(\.name)
        if !parts.isEmpty || !alerts.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                if !parts.isEmpty { Text(parts.joined(separator: " · ")).font(.m(13, .semibold)).foregroundStyle(pal.text2) }
                ForEach(alerts, id: \.self) { Text("⚠ \($0)").font(.m(12, .semibold)).foregroundStyle(pal.coralText) }
            }
        }
    }

    /// The kinds of the robot's selector and its fan speeds: its own while it works, else the prepared ones.
    @ViewBuilder private func pickers(_ v: HAEntity?, busy: Bool) -> some View {
        let r = HomeConfig.vacuumHouseRobot
        let labels = HomeConfig.vacuumModes
        let select = r?.kinds.flatMap { store.e($0) }
        let kinds = select?.available == true ? select?.strings("options") ?? [] : []
        let levels = RobotRules.levels(v?.strings("fan_speed_list") ?? [])
        if !kinds.isEmpty {
            chips("Nettoyage", kinds.map { ($0, labels[$0] ?? $0) }, selection: busy ? select?.state : nextKind ?? select?.state) { kind in
                if !busy { nextKind = kind }
                else if let id = r?.kinds { store.call("select", "select_option", ["entity_id": id, "option": kind]) }
            }
        }
        if !levels.isEmpty {
            chips("Intensité", levels.map { ($0, RobotRules.levelLabel($0, labels)) }, selection: busy ? v?.string("fan_speed") : nextLevel ?? v?.string("fan_speed")) { level in
                if !busy { nextLevel = level }
                else { store.call("vacuum", "set_fan_speed", ["entity_id": HomeConfig.vacuumHouse, "fan_speed": level]) }
            }
        }
    }

    private func chips(_ title: String, _ items: [(id: String, label: String)], selection: String?, choose: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.m(13, .bold)).foregroundStyle(pal.text2)
            FlowLayout(spacing: 6) {
                ForEach(items, id: \.id) { it in
                    let on = it.id == selection
                    Button { choose(it.id) } label: {
                        Text(it.label).font(.m(13, .bold)).foregroundStyle(on ? pal.onAccent : pal.text)
                            .padding(.horizontal, 12).frame(height: 36).background(on ? pal.accent : pal.control, in: Capsule())
                    }.buttonStyle(PressStyle(scale: 0.94))
                }
            }
        }
    }

    private func roomChip(_ area: String) -> some View {
        let on = rooms.contains(area)
        return Button { if on { rooms.remove(area) } else { rooms.insert(area) } } label: {
            Text(roomName(area)).font(.m(13, .bold)).foregroundStyle(on ? pal.onAccent : pal.text)
                .padding(.horizontal, 12).frame(height: 36).background(on ? pal.accent : pal.control, in: Capsule())
        }.buttonStyle(PressStyle(scale: 0.94))
    }

    private func battery(_ v: HAEntity?) -> Double? {
        v?.double("battery_level") ?? HomeConfig.vacuumHouseRobot?.battery.flatMap { store.e($0)?.number }
    }

    private func roomName(_ area: String) -> String { HomeConfig.vacuumRooms.first { $0.area == area }?.name ?? area }

    /// toute la zone, ou rien si elle l'était déjà
    private func toggleZone(_ zoneRooms: [String]) {
        if zoneRooms.allSatisfy(rooms.contains) { rooms.subtract(zoneRooms) } else { rooms.formUnion(zoneRooms) }
    }

    /// robot à la base : préparé pour le prochain passage ; en cours : envoyé tout de suite
    private func setMode(_ c: VacuumMode.Choice, busy: Bool, offered: [String]) {
        let fixed = VacuumMode.fix(c, offered: offered)
        guard busy else { next = fixed; return }
        guard let o = VacuumMode.option(fixed, offered: offered), o != store.e(HomeConfig.vacuumHouseMode)?.state else { return }
        store.optimistic(HomeConfig.vacuumHouseMode, state: o)
        store.call("select", "select_option", ["entity_id": HomeConfig.vacuumHouseMode, "option": o])
    }
}

/// Une ligne de choix (icône au-dessus du libellé), pastille jaune sur le choix courant.
struct ChoiceRow: View {
    @Environment(\.pal) private var pal
    let items: [(key: String, label: String, symbol: String, enabled: Bool)]
    let selection: String
    let onSelect: (String) -> Void
    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.key) { it in
                let a = it.key == selection
                Button { onSelect(it.key) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: it.symbol).font(.system(size: 14, weight: .bold))
                        Text(it.label).font(.m(12, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(a ? pal.onAccent : pal.text2)
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .background { if a { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pal.accent) } }
                    .contentShape(Rectangle())
                    .opacity(it.enabled ? 1 : 0.35)
                }
                .buttonStyle(PressStyle())
                .disabled(!it.enabled)
            }
        }
        .padding(4).background(pal.seg, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: selection)
    }
}

/// Zone de pièces : jaune si entière, cerclée si en partie.
struct ZoneButton: View {
    @Environment(\.pal) private var pal
    let zone: (id: String, name: String, symbol: String, rooms: [String])
    let rooms: Set<String>
    let compact: Bool
    let action: () -> Void
    var body: some View {
        let n = zone.rooms.filter(rooms.contains).count
        let all = n == zone.rooms.count, some = n > 0 && !all
        let count = some ? "\(n) sur \(zone.rooms.count)" : Fmt.plural(zone.rooms.count, "pièce", "pièces")
        Button(action: action) {
            Group {
                if compact {
                    HStack(spacing: 10) {
                        IconCircle(symbol: zone.symbol, size: 32, bg: all || some ? (all ? pal.onAccent : pal.accent) : pal.surface, fg: all ? pal.accent : some ? pal.onAccent : pal.text2)
                        Text(zone.name).font(.m(14, .bold))
                        Text(count).font(.m(12, .semibold)).opacity(0.7)
                        Spacer()
                    }
                    .padding(.horizontal, 8).frame(height: 44)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        IconCircle(symbol: zone.symbol, size: 36, bg: all ? pal.onAccent : some ? pal.accent : pal.surface, fg: all ? pal.accent : some ? pal.onAccent : pal.text2)
                        VStack(alignment: .leading, spacing: 1) {
                            // one word shrinks rather than being cut in two
                            Text(zone.name).font(.m(14, .bold)).lineLimit(zone.name.contains(" ") ? 2 : 1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                            Text(count).font(.m(12, .semibold)).foregroundStyle(all ? pal.onAccent.opacity(0.75) : some ? pal.accentText : pal.text3)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10).frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                }
            }
            .foregroundStyle(all ? pal.onAccent : pal.text)
            .background(all ? pal.accent : pal.control, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(some ? pal.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(PressStyle(scale: 0.97))
    }
}

/// Petit bouton pilule (Effacer, Détail).
struct SmallButton: View {
    @Environment(\.pal) private var pal
    let title: String
    var symbol: String? = nil
    let active: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title).font(.m(12, .bold))
                if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            }
            .foregroundStyle(active ? pal.bg : pal.text)
            .padding(.horizontal, 11).frame(height: 30)
            .background(active ? pal.text : pal.control, in: Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94))
    }
}

/// Xiaomi du bureau (simple : démarrer, pause, base).
struct OfficeVacuumCard: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    var body: some View {
        let v = store.e(HomeConfig.vacuum)
        let s = v?.state ?? "unavailable"
        let batt = v?.double("battery_level") ?? store.e(HomeConfig.vacuumBattery)?.number
        // Xiaomi Home n'expose pas « pause » pour ce modèle : on arrête à la place
        let canPause = ((v?.int("supported_features") ?? 0) & 4) != 0
        VStack(spacing: 8) {
            Card(padding: 14) {
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        IconCircle(symbol: "fan.fill", size: 50, bg: s == "cleaning" ? pal.accent : pal.control, fg: s == "cleaning" ? pal.onAccent : pal.text)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(HomeConfig.vacuumName).font(.m(13, .medium)).foregroundStyle(pal.text2)
                            Text(VacuumText.state(s)).font(.m(20, .bold)).foregroundStyle(s == "error" || s == "unavailable" ? pal.coralText : pal.text)
                        }
                        Spacer()
                    }
                    if let batt {
                        VStack(spacing: 6) {
                            HStack { Text("Batterie"); Spacer(); Text("\(Int(batt)) %").font(.m(13, .bold)).foregroundStyle(pal.text) }
                                .font(.m(13, .medium)).foregroundStyle(pal.text2)
                            Bar(value: batt / 100, color: pal.green, height: 10)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                VacuumAction(icon: "play.fill", title: "Démarrer", primary: s != "cleaning", enabled: s != "cleaning" && s != "unavailable") { store.vacuum("start") }
                VacuumAction(icon: canPause ? "pause.fill" : "stop.fill", title: canPause ? "Pause" : "Stop", primary: false, enabled: s == "cleaning") { store.vacuum(canPause ? "pause" : "stop") }
                VacuumAction(icon: "house.fill", title: "Base", primary: false, enabled: s != "docked" && s != "unavailable") { store.vacuum("return_to_base") }
            }
        }
    }
}

struct VacuumAction: View {
    @Environment(\.pal) private var pal
    let icon: String, title: String
    let primary: Bool, enabled: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) { Image(systemName: icon).font(.system(size: 13, weight: .bold)); Text(title).font(.m(15, .bold)).lineLimit(1).minimumScaleFactor(0.8) }
                .foregroundStyle(primary ? pal.bg : pal.text)
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(primary ? pal.text : pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .disabled(!enabled)
    }
}
