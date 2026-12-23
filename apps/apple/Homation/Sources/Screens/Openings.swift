import SwiftUI

/// The doors and windows of `home.openings`: the header's indicator and its sheet.
struct OpeningItem: Identifiable {
    let id: String
    let name: String
    let window: Bool
    let state: OpeningRules.State
}

extension HomeStore {
    var openings: [OpeningItem] {
        HomeConfig.openings.map { o in
            let entity = e(o.entity)
            return OpeningItem(id: o.entity, name: o.name, window: OpeningRules.isWindow(entity?.string("device_class")),
                               state: OpeningRules.state(entity?.state))
        }
    }

    var nobodyHome: Bool { OpeningRules.nobodyHome(HomeConfig.people.map { e($0.entity)?.state }) }

    /// Names of what is open while nobody is home: for the alert banner.
    var leftOpen: [String] { nobodyHome ? openings.filter { $0.state == .open }.map(\.name) : [] }
}

/// Only when there is something to say: something open while someone is home, or a sensor that does not answer.
struct OpeningsButton: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let open: () -> Void

    var body: some View {
        let all = store.openings
        let count = store.nobodyHome ? 0 : all.filter { $0.state == .open }.count
        let silent = all.filter { $0.state == .unknown }.count
        if store.conn == .connected && (count > 0 || silent > 0) {
            Button(action: open) {
                HStack(spacing: 5) {
                    Image(systemName: count > 0 ? "window.vertical.open" : "questionmark")
                    if count > 0 { Text("\(count)") }
                }
                .font(.m(15, .bold))
                .foregroundStyle(count > 0 ? pal.text : pal.text2)
                .padding(.horizontal, 12).frame(height: 42)
                .background(pal.surface, in: Capsule())
                .overlay(Capsule().stroke(count > 0 ? pal.accent : .clear, lineWidth: 2))
            }
            .buttonStyle(PressStyle(scale: 0.94))
            .accessibilityLabel(count > 0 ? Fmt.plural(count, "ouverture ouverte", "ouvertures ouvertes") : Fmt.plural(silent, "capteur sans réponse", "capteurs sans réponse"))
        }
    }
}

struct OpeningsSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal

    var body: some View {
        let all = store.openings
        let count = all.filter { $0.state == .open }.count
        let silent = all.filter { $0.state == .unknown }.count
        VStack(spacing: 0) {
            SheetHeader(title: "Ouvertures", sub: count > 0 ? Fmt.plural(count, "ouverte", "ouvertes")
                        : silent > 0 ? "\(silent) sans réponse" : "Tout est fermé")
            ScrollView {
                VStack(spacing: 8) {
                    section("Portes", "door.left.hand.closed", all.filter { !$0.window })
                    section("Fenêtres", "window.vertical.closed", all.filter(\.window))
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ icon: String, _ list: [OpeningItem]) -> some View {
        if !list.isEmpty {
            Text(title).font(.m(15, .bold)).foregroundStyle(pal.text2)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            ForEach(list.sorted { $0.state.rawValue < $1.state.rawValue }) { o in
                let isOpen = o.state == .open
                HStack(spacing: 12) {
                    Image(systemName: icon).foregroundStyle(isOpen ? pal.accent : pal.text2).frame(width: 24)
                    Text(o.name).font(.m(16, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Text(isOpen ? "Ouverte" : o.state == .closed ? "Fermée" : "Sans réponse")
                        .font(.m(14, isOpen ? .bold : .medium)).foregroundStyle(isOpen ? pal.accent : pal.text2)
                }
                .padding(.horizontal, 14).frame(height: 50)
                .background(pal.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(isOpen ? pal.accent : .clear, lineWidth: 2))
                .opacity(o.state == .unknown ? 0.6 : 1)
            }
        }
    }
}
