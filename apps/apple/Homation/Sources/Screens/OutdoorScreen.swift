import SwiftUI

struct OutdoorScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Binding var sheet: Sheet?

    var body: some View {
        Columns {
            VStack(alignment: .leading, spacing: 10) {
            if !HomeConfig.tempPool.isEmpty {
            SectionHeader(title: "Piscine")
            Button { sheet = .pool } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "figure.pool.swim").foregroundStyle(pal.blue); Text(HomeConfig.poolName).font(.m(14, .bold)).foregroundStyle(pal.poolLabel)
                        Spacer()
                        HStack(spacing: 4) { Text("Historique"); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                            .font(.m(13, .bold)).foregroundStyle(pal.poolLabel)
                    }
                    HStack(alignment: .bottom) {
                        BigNumber(value: store.num(HomeConfig.tempPool), size: 72, color: pal.poolText)
                        Spacer()
                        if let probe = HomeConfig.poolProbe {
                            VStack(alignment: .trailing, spacing: 0) {
                                Text(probe.name).font(.m(12, .bold))
                                Text(store.num(probe.entity).map { $0.formatted(.number.precision(.fractionLength(1))) + "°" } ?? "—").font(.m(24, .medium))
                            }.foregroundStyle(pal.poolText).padding(.bottom, 15)
                        }
                    }
                }
                // no padding below: the big figure's line already leaves as much room under it as there is above the title
                .padding([.horizontal, .top], 18).frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    // ligne d'eau, agitée quand la pompe tourne
                    ZStack { pal.pool; Water(stirred: store.isOn(HomeConfig.poolDevice?.entity ?? "")) }
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
            }.buttonStyle(PressStyle(scale: 0.98))
            }
            if let device = HomeConfig.poolDevice { PoolPumpTile(device: device) }
            ForEach(HomeConfig.poolDevices) { d in row(d) }
            }

            if !HomeConfig.outdoorDevices.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Extérieur")
                // two tiles a row
                let rows = stride(from: 0, to: HomeConfig.outdoorDevices.count, by: 2).map { Array(HomeConfig.outdoorDevices[$0..<min($0 + 2, HomeConfig.outdoorDevices.count)]) }
                ForEach(rows, id: \.first?.entity) { row in
                    HStack(spacing: 10) {
                        ForEach(row) { d in sw(d.icon, d.name, d.entity, on: d.on, off: d.off) }
                        if row.count == 1 { Color.clear.frame(maxWidth: .infinity) }
                    }
                }
                }
            }
        }
    }

    /// A tile of the pool on one line: icon, name and state, switch.
    private func row(_ d: HomeConfig.Device) -> some View {
        let on = store.isOn(d.entity), av = store.avail(d.entity)
        return Button { if av { store.toggleSwitch(d.entity) } } label: {
            HStack(spacing: 12) {
                IconCircle(symbol: d.icon, size: 44, bg: on ? pal.accent : pal.control, fg: on ? pal.onAccent : pal.text)
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.name).font(.m(16, .bold)).foregroundStyle(pal.text).lineLimit(1)
                    Text(!av ? "Hors ligne" : on ? d.on : d.off).font(.m(13, .medium)).foregroundStyle(!av ? pal.coralText : on ? pal.onSub : pal.text2)
                }
                Spacer()
                PillToggle(on: on)
            }
            .padding(12).background(on ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.98))
        .overlay(alignment: .trailing) { AutoBadge(entity: d.entity).padding(.trailing, 12 + 48 + 8) }
    }

    private func sw(_ icon: String, _ name: String, _ id: String, on onTxt: String, off: String) -> some View {
        let on = store.isOn(id), av = store.avail(id)
        return Button { if av { store.toggleSwitch(id) } } label: {
            VStack(alignment: .leading, spacing: 18) {
                HStack { IconCircle(symbol: icon, size: 44, bg: on ? pal.accent : pal.control, fg: on ? pal.onAccent : pal.text); Spacer(); PillToggle(on: on) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.m(15, .bold)).foregroundStyle(pal.text).lineLimit(1).minimumScaleFactor(0.85)
                    Text(!av ? "Hors ligne" : on ? onTxt : off).font(.m(13, .medium)).foregroundStyle(!av ? pal.coralText : on ? pal.onSub : pal.text2)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }.buttonStyle(PressStyle())
        .overlay(alignment: .topTrailing) { AutoBadge(entity: id).padding(.top, 19).padding(.trailing, 12 + 48 + 8) }
    }

}

/// The pool pump: whether it runs and, when paddock.yaml names them, its mode, the way it is scheduled and its boost.
private struct PoolPumpTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let device: HomeConfig.Device

    var body: some View {
        let running = store.isOn(device.entity)
        let boost = boostState
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconCircle(symbol: device.icon, size: 44, bg: running ? pal.accent : pal.control, fg: running ? pal.onAccent : pal.text)
                VStack(alignment: .leading, spacing: 1) {
                    Text(device.name).font(.m(16, .bold)).foregroundStyle(pal.text)
                    Text(status(running: running, boost: boost?.running)).font(.m(13, .medium)).foregroundStyle(running ? pal.onSub : pal.text2)
                }
                Spacer()
                if device.mode == nil && device.switchable {
                    Button { store.toggleSwitch(device.entity) } label: { PillToggle(on: running) }.buttonStyle(PressStyle())
                }
            }
            if let id = device.mode { choices(id) }
            if device.program != nil || boost != nil {
                HStack(spacing: 8) {
                    if let id = device.program, let entity = store.entities[id] {
                        Menu {
                            ForEach(entity.strings("options"), id: \.self) { option in Button(label(option)) { select(id, option) } }
                        } label: { chip("calendar", label(entity.state)) }
                        .menuStyle(.button).buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                    if let id = device.boost, let boost {
                        if boost.running != nil {
                            Button { select(id, boost.stop) } label: { chip("stop.fill", "Arrêter le boost", strong: true) }.buttonStyle(PressStyle())
                        } else {
                            Menu {
                                ForEach(boost.durations, id: \.self) { duration in Button(label(duration)) { select(id, duration) } }
                            } label: { chip("bolt.fill", "Boost") }
                            .menuStyle(.button).buttonStyle(.plain)
                        }
                    }
                }
            }
            if device.switchable { AutoBadge(entity: device.entity, compact: false) }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(running ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// The option that stops the boost, the durations, and the one running.
    private var boostState: (stop: String, durations: [String], running: String?)? {
        guard let id = device.boost, let entity = store.entities[id] else { return nil }
        let options = entity.strings("options")
        guard let stop = options.first(where: { ["off", "none", "stop", "aucun", "arrêt", "arret", "0"].contains($0.lowercased()) }) else { return nil }
        let durations = options.filter { $0 != stop }
        return durations.isEmpty ? nil : (stop, durations, durations.contains(entity.state) ? entity.state : nil)
    }

    private func label(_ option: String) -> String {
        if let own = device.labels.first(where: { $0.key.lowercased() == option.lowercased() }) { return own.value }
        return option.replacingOccurrences(of: "^([0-9]+)h$", with: "$1 h", options: .regularExpression)
    }

    private func status(running: Bool, boost: String?) -> String {
        var parts = [running ? device.on : device.off]
        if let boost { parts.append("boost " + label(boost)) }
        if let id = device.remaining, let value = store.num(id) {
            let minutes = Int((store.entities[id]?.string("unit_of_measurement") == "h" ? value * 60 : value).rounded())
            if minutes >= 1 {
                let h = minutes / 60, m = minutes % 60
                parts.append((h == 0 ? "\(m) min" : m == 0 ? "\(h) h" : String(format: "%d h %02d", h, m)) + " restant")
            }
        }
        return parts.joined(separator: " · ")
    }

    private func select(_ id: String, _ option: String) {
        store.optimistic(id, state: option)
        store.call(String(id.prefix(while: { $0 != "." })), "select_option", ["entity_id": id, "option": option])
    }

    @ViewBuilder private func choices(_ id: String) -> some View {
        if let entity = store.entities[id], (2...5).contains(entity.strings("options").count) {
            Segmented(items: entity.strings("options").map { (key: $0, label: label($0), symbol: nil) },
                      selection: Binding(get: { entity.state }, set: { select(id, $0) }))
        }
    }

    /// A small button of the second line: what it shows is what is chosen.
    private func chip(_ symbol: String, _ title: String, strong: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold))
            Text(title).font(.m(14, .bold)).lineLimit(1)
        }
        .foregroundStyle(strong ? pal.onAccent : pal.text)
        .padding(.horizontal, 14).frame(height: 36)
        .background(strong ? pal.accent : pal.control, in: Capsule())
    }
}
