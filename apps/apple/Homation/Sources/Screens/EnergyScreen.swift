import SwiftUI
import Charts

struct EnergyScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        let en = store.energy
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                gauge("Autonomie", en?.autonomy ?? store.num(HomeConfig.energyAuto))
                gauge("Autoconsommation", en?.selfUse ?? store.num(HomeConfig.energySelf))
            }
            battery
            if HomeConfig.rate != nil { RateCard() }
            HStack(spacing: 10) {
                tile("sun.max.fill", pal.accent, "Solaire", en?.solarTotal, sub: "produits aujourd'hui")
                tile("bolt.fill", pal.blue, "Réseau", en?.gridTotal, sub: "achetés aujourd'hui")
            }
            chart(en)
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
        let pct: Double? = unit == "%" ? v : HomeConfig.batteryCapKwh.flatMap { cap in v.map { $0 / cap * 100 } }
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
                Bar(value: (pct ?? 0) / 100, color: pal.green, height: 10)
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
        let pts = (0..<48).map { i in (d0.addingTimeInterval(Double(i) * 1800 + 900), en?.solar[i] ?? 0, en?.cons[i] ?? 0) }
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Text("Aujourd'hui").font(.m(15, .bold)).foregroundStyle(pal.text)
                    HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(pal.accent).frame(width: 10, height: 10); Text("Production") }
                    HStack(spacing: 5) { Capsule().fill(pal.blue).frame(width: 12, height: 3); Text("Conso.") }
                }.font(.m(13, .medium)).foregroundStyle(pal.text2)
                Chart {
                    ForEach(pts, id: \.0) { p in
                        AreaMark(x: .value("h", p.0), y: .value("kWh", p.1 * 2), series: .value("s", "prod"))
                            .foregroundStyle(pal.accent.opacity(0.28)).interpolationMethod(.catmullRom)
                        LineMark(x: .value("h", p.0), y: .value("kWh", p.1 * 2), series: .value("s", "prod"))
                            .foregroundStyle(pal.accent).lineStyle(StrokeStyle(lineWidth: 2.5)).interpolationMethod(.catmullRom)
                        LineMark(x: .value("h", p.0), y: .value("kWh", p.2 * 2), series: .value("s", "cons"))
                            .foregroundStyle(pal.blue).lineStyle(StrokeStyle(lineWidth: 2)).interpolationMethod(.catmullRom)
                    }
                    RuleMark(x: .value("now", Date())).foregroundStyle(pal.text3).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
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
}
