import SwiftUI
import Charts

struct EnergyScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    /// Où est le doigt sur le graphique du jour (comme sur la tablette : la demi-heure et ses deux valeurs)
    @State private var touched: Date?
    /// Le sens de la batterie déduit de son niveau, quand aucun capteur `batteryState` ne le dit
    @State private var guessedFlow = BatteryFlow.idle
    @State private var lastLevel: Double?
    /// Consumers whose line is hidden from the legend (kept while the screen is open).
    @State private var hiddenConsumers: Set<String> = []

    var body: some View {
        let en = store.energy
        VStack(spacing: 10) {
            // seulement ce que la maison a : sans panneaux ni batterie, pas une page de zéros (comme la tablette)
            if !HomeConfig.solar.isEmpty || !HomeConfig.energyAuto.isEmpty || !HomeConfig.energySelf.isEmpty {
                HStack(spacing: 10) {
                    gauge("Autonomie", en?.autonomy ?? store.num(HomeConfig.energyAuto))
                    gauge("Autoconsommation", en?.selfUse ?? store.num(HomeConfig.energySelf))
                }
            }
            if !HomeConfig.battery.isEmpty { battery }
            if HomeConfig.rate != nil { RateCard() }
            if !HomeConfig.solar.isEmpty || !HomeConfig.grid.isEmpty || !HomeConfig.energyPower.isEmpty {
                HStack(spacing: 10) {
                    if !HomeConfig.solar.isEmpty { tile("sun.max.fill", pal.accent, "Solaire", en?.solarTotal, sub: "produits aujourd'hui") }
                    if !HomeConfig.grid.isEmpty || !HomeConfig.energyPower.isEmpty { gridTile(en) }
                }
            }
            if !HomeConfig.gas.isEmpty {
                tile("flame.fill", pal.accent, "Gaz", store.gasDay?.0,
                     sub: store.gasDay.map { "consommés le \(Fmt.dayLong($0.1).lowercased())" } ?? "Pas encore de relevé")
            }
            if !(HomeConfig.solar + HomeConfig.grid + HomeConfig.green + HomeConfig.discharge + HomeConfig.charge).isEmpty || !HomeConfig.consumers.isEmpty { chart(en) }
        }
        .task { await store.loadEnergy() }
    }

    private func gauge(_ title: String, _ v: Double?) -> some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.m(14, .bold)).foregroundStyle(pal.text)
                ZStack {
                    Circle().trim(from: 0, to: 0.75).stroke(pal.track, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(135))
                    Circle().trim(from: 0, to: 0.75 * min(1, max(0, (v ?? 0) / 100))).stroke(pal.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(135))
                    HStack(alignment: .top, spacing: 1) {
                        Text(v.map { "\(Int($0.rounded()))" } ?? "—").font(.m(36, .light)).foregroundStyle(pal.text)
                        Text("%").font(.m(15, .regular)).foregroundStyle(pal.text2).padding(.top, 6)
                    }
                }
                .frame(width: 118, height: 118).frame(maxWidth: .infinity)
                .animation(.easeOut(duration: 0.6), value: v)
            }
        }
    }

    private var battery: some View {
        let b = store.e(HomeConfig.battery)
        let unit = b?.string("unit_of_measurement") ?? "%"
        let v = b?.number
        // the bar is always drawn; a figure in % only when the battery has a real one
        let pct: Double? = unit == "%" ? v : HomeConfig.batteryCapKwh.flatMap { cap in v.map { $0 / cap * 100 } }
        let level = unit == "%" ? v : v.map { BatteryFlow.level(kwh: $0, capacity: HomeConfig.batteryCapKwh, scale: HomeConfig.batteryScaleKwh) }
        // le capteur de paddock.yaml le dit quand il y en a un ; sinon on le déduit des deux dernières lectures du niveau
        let flow = BatteryFlow.from(state: HomeConfig.batteryState.isEmpty ? nil : store.e(HomeConfig.batteryState)?.state) ?? guessedFlow
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "battery.75percent").foregroundStyle(pal.green)
                    Text("Batterie").font(.m(15, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Text(pct.map { "\(Int($0.rounded())) %" } ?? "").font(.m(14, .bold)).foregroundStyle(pal.text)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(v.map { Fmt.n($0) } ?? "—").font(.m(38, .light)).foregroundStyle(pal.text)
                    Text(unit == "%" ? "% de charge" : unit + (HomeConfig.batteryCapKwh.map { " sur \(Fmt.n($0, 0)) kWh" } ?? "")).font(.m(15, .medium)).foregroundStyle(pal.text2)
                }
                FlowBar(value: (level ?? 0) / 100, flow: flow, height: 10)
            }
        }
        .onAppear { lastLevel = v }
        .onChange(of: v) { _, new in
            guard let new else { return }   // pas encore chargée : 0 n'est pas une lecture
            guessedFlow = BatteryFlow.guess(previous: lastLevel, current: new)
            lastLevel = new
        }
        // sans nouvelle lecture pendant un moment, la batterie n'est plus montrée en mouvement ; chaque lecture relance l'attente
        .task(id: HoldKey(flow: guessedFlow, level: v)) {
            guard guessedFlow != .idle else { return }
            try? await Task.sleep(for: .seconds(BatteryFlow.holdSeconds))
            if !Task.isCancelled { guessedFlow = .idle }
        }
    }

    private struct HoldKey: Hashable {
        var moving: Bool
        var level: Double?
        init(flow: BatteryFlow, level: Double?) { moving = flow != .idle; self.level = level }
    }

    /// Le réseau : la puissance du compteur en direct quand il y en a une, et ce qui a été acheté aujourd'hui.
    private func gridTile(_ en: EnergyDay?) -> some View {
        let p = store.e(HomeConfig.energyPower)
        let raw = p.flatMap { $0.available ? Double($0.state) : nil }
        let unit = p?.string("unit_of_measurement")
        let live: (Double, String)? = raw.map { v in unit == "W" ? (v / 1000, "kW") : unit == "VA" ? (v / 1000, "kVA") : (v, unit == "kVA" ? "kVA" : "kW") }
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) { Image(systemName: "bolt.fill").foregroundStyle(pal.blue); Text("Réseau").font(.m(15, .bold)).foregroundStyle(pal.text) }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text((live?.0 ?? en?.gridTotal).map { Fmt.n($0) } ?? "—").font(.m(28, .light)).foregroundStyle(pal.text)
                    Text(live?.1 ?? "kWh").font(.m(13, .medium)).foregroundStyle(pal.text2)
                }
                Text(live != nil ? (en.map { "\(Fmt.n($0.gridTotal)) kWh aujourd'hui" } ?? "en ce moment") : "achetés aujourd'hui")
                    .font(.m(12, .medium)).foregroundStyle(pal.text3)
            }
        }
    }

    private func tile(_ icon: String, _ c: Color, _ t: String, _ kwh: Double?, sub: String) -> some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) { Image(systemName: icon).foregroundStyle(c); Text(t).font(.m(15, .bold)).foregroundStyle(pal.text) }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(kwh.map { Fmt.n($0) } ?? "—").font(.m(28, .light)).foregroundStyle(pal.text)
                    Text("kWh").font(.m(13, .medium)).foregroundStyle(pal.text2)
                }
                Text(sub).font(.m(12, .medium)).foregroundStyle(pal.text3)
            }
        }
    }

    private func chart(_ en: EnergyDay?) -> some View {
        let d0 = Calendar.current.startOfDay(for: .now)
        // up to the last measure: a half hour to come would draw a drop to zero
        let measured = DayCurve.points(upTo: en?.upTo ?? 0)
        let pts = measured.map { p in (d0.addingTimeInterval(p.at), (en?.solar[p.slot] ?? 0) / p.hours, (en?.cons[p.slot] ?? 0) / p.hours) }
        // one line per consumer of energy.consumers, in the tablet's colours (brick red, caramel, then grey)
        let extras = Array(HomeConfig.consumers.enumerated())
        let extraColours = [pal.brick, pal.caramel, pal.text2]
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Text("Aujourd'hui").font(.m(15, .bold)).foregroundStyle(pal.text)
                    HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(pal.accent).frame(width: 10, height: 10); Text("Production") }
                    HStack(spacing: 5) { Capsule().fill(pal.blue).frame(width: 12, height: 3); Text("Conso.") }
                }.font(.m(13, .medium)).foregroundStyle(pal.text2)
                if !extras.isEmpty {
                    HStack(spacing: 14) {
                        ForEach(extras, id: \.offset) { index, consumer in
                            // tap to show or hide this consumer's line (the scale follows the lines that are drawn)
                            let off = hiddenConsumers.contains(consumer.entity)
                            Button {
                                if off { hiddenConsumers.remove(consumer.entity) } else { hiddenConsumers.insert(consumer.entity) }
                            } label: {
                                HStack(spacing: 5) { Capsule().fill(extraColours[index % extraColours.count]).frame(width: 12, height: 3); Text(consumer.name) }
                                    .opacity(off ? 0.4 : 1)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(consumer.name)
                            .accessibilityValue(off ? "masqué" : "affiché")
                        }
                    }.font(.m(12, .medium)).foregroundStyle(pal.text2)
                }
                Chart {
                    ForEach(pts, id: \.0) { p in
                        AreaMark(x: .value("h", p.0), y: .value("kWh", p.1), series: .value("s", "prod"))
                            .foregroundStyle(pal.accent.opacity(0.28)).interpolationMethod(.catmullRom)
                        LineMark(x: .value("h", p.0), y: .value("kWh", p.1), series: .value("s", "prod"))
                            .foregroundStyle(pal.accent).lineStyle(StrokeStyle(lineWidth: 2.5)).interpolationMethod(.catmullRom)
                        LineMark(x: .value("h", p.0), y: .value("kWh", p.2), series: .value("s", "cons"))
                            .foregroundStyle(pal.blue).lineStyle(StrokeStyle(lineWidth: 2)).interpolationMethod(.catmullRom)
                    }
                    ForEach(extras, id: \.offset) { index, consumer in
                        if !hiddenConsumers.contains(consumer.entity) {
                            let kwh = en?.consumers[consumer.entity] ?? []
                            ForEach(measured, id: \.slot) { p in
                                LineMark(x: .value("h", d0.addingTimeInterval(p.at)), y: .value("kWh", (p.slot < kwh.count ? kwh[p.slot] : 0) / p.hours),
                                         series: .value("s", "consumer\(index)"))
                                    .foregroundStyle(extraColours[index % extraColours.count]).lineStyle(StrokeStyle(lineWidth: 1.5)).interpolationMethod(.catmullRom)
                            }
                        }
                    }
                    RuleMark(x: .value("now", Date())).foregroundStyle(pal.text3).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    if let i = slot(touched, from: d0, count: measured.count), let en {
                        let point = measured[i]
                        let at = d0.addingTimeInterval(point.at)
                        RuleMark(x: .value("sel", at))
                            .foregroundStyle(pal.text3.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1))
                            .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) { bubble(en, point, d0) }
                        if !HomeConfig.solar.isEmpty { PointMark(x: .value("h", at), y: .value("kWh", en.solar[i] / point.hours)).foregroundStyle(pal.accent).symbolSize(50) }
                        PointMark(x: .value("h", at), y: .value("kWh", en.cons[i] / point.hours)).foregroundStyle(pal.blue).symbolSize(50)
                    }
                }
                // un doigt posé sur le graphique lit la demi-heure ; le défilement de la page reste vertical
                .chartXSelection(value: $touched)
                .chartXScale(domain: d0...d0.addingTimeInterval(86400))
                .chartXAxis {
                    AxisMarks(values: [0, 6, 12, 18, 24].map { d0.addingTimeInterval(Double($0) * 3600) }) { v in
                        AxisValueLabel { if let d = v.as(Date.self) { Text("\(Int(d.timeIntervalSince(d0) / 3600)) h").font(.m(11, .semibold)).foregroundStyle(pal.text3) } }
                    }
                }
                .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(pal.line) } }
                .frame(height: 180)
                Text("Puissance moyenne en kW par demi-heure").font(.m(11, .medium)).foregroundStyle(pal.text3)
            }
        }
    }

    /// La demi-heure sous le doigt, parmi celles qui ont une mesure ; nil s'il n'y en a aucune.
    private func slot(_ date: Date?, from d0: Date, count: Int) -> Int? {
        guard let date, count > 0 else { return nil }
        return min(max(Int(date.timeIntervalSince(d0) / 1800), 0), count - 1)
    }

    /// La bulle : la demi-heure et ses valeurs, comme sur la tablette (la production seulement si la maison en a).
    private func bubble(_ en: EnergyDay, _ point: DayCurve.Point, _ d0: Date) -> some View {
        let i = point.slot
        let clock = { (n: Int) in d0.addingTimeInterval(Double(n) * 1800).formatted(.dateTime.hour().minute().locale(Fmt.fr)) }
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(clock(i)) – \(clock(i + 1))").font(.m(12, .bold)).foregroundStyle(pal.text)
            if !HomeConfig.solar.isEmpty {
                HStack(spacing: 5) { Circle().fill(pal.accent).frame(width: 8, height: 8); Text("Production \(Fmt.n(en.solar[i] / point.hours)) kW") }
            }
            HStack(spacing: 5) { Circle().fill(pal.blue).frame(width: 8, height: 8); Text("Conso. \(Fmt.n(en.cons[i] / point.hours)) kW") }
            ForEach(HomeConfig.consumers.filter { !hiddenConsumers.contains($0.entity) }, id: \.entity) { consumer in
                if let kwh = en.consumers[consumer.entity], i < kwh.count { Text("\(consumer.name) \(Fmt.n(kwh[i] / point.hours)) kW") }
            }
        }
        .font(.m(12, .semibold)).foregroundStyle(pal.text2)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .floating(pal, pal.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous), interactive: false)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(pal.line, lineWidth: 1))
    }
}
