import SwiftUI

struct OutdoorScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Binding var sheet: Sheet?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !HomeConfig.tempPool.isEmpty {
            SectionHeader(title: "Piscine")
            Button { sheet = .pool } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) { Image(systemName: "figure.pool.swim").foregroundStyle(pal.blue); Text("Eau").font(.m(14, .bold)).foregroundStyle(pal.poolLabel) }
                    HStack(alignment: .bottom) {
                        BigNumber(value: store.num(HomeConfig.tempPool), size: 72, color: pal.poolText)
                        Spacer()
                        HStack(spacing: 4) { Text("Historique"); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                            .font(.m(13, .bold)).foregroundStyle(pal.poolLabel).padding(.bottom, 12)
                    }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    // ligne d'eau, agitée quand la pompe tourne
                    ZStack { pal.pool; Water(stirred: store.isOn(HomeConfig.pump)) }
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
            }.buttonStyle(PressStyle(scale: 0.98))
            }
            if let device = HomeConfig.poolDevice {
                let pump = store.isOn(device.entity)
                Button { store.toggleSwitch(device.entity) } label: {
                    HStack(spacing: 12) {
                        IconCircle(symbol: device.icon, size: 44, bg: pump ? pal.accent : pal.control, fg: pump ? pal.onAccent : pal.text)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(device.name).font(.m(16, .bold)).foregroundStyle(pal.text)
                            Text(pump ? device.on : device.off).font(.m(13, .medium)).foregroundStyle(pump ? pal.onSub : pal.text2)
                            // la place de la pastille (posée par-dessus, pour recevoir son propre appui)
                            AutoBadge(entity: device.entity, compact: false).hidden().allowsHitTesting(false).padding(.top, 5)
                        }
                        Spacer(); PillToggle(on: pump)
                    }
                    .padding(12).background(pump ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }.buttonStyle(PressStyle(scale: 0.98))
                .overlay(alignment: .bottomLeading) { AutoBadge(entity: device.entity, compact: false).padding(.leading, 12 + 44 + 12).padding(.bottom, 12) }
            }

            if !HomeConfig.outdoorDevices.isEmpty {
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
