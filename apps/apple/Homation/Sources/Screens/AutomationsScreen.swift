import SwiftUI

/// Maison › Auto : les modes (un appui règle plusieurs appareils) et les horaires.
struct AutomationsScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        // arrivé depuis la pastille d'un appareil : seulement les siennes
        let shown = store.autoFilter.map { store.automations(for: $0.entity) } ?? store.automations
        let modes = shown.filter(\.isMode), schedules = shown.filter { !$0.isMode }
        Columns {
            if store.autoStatus == .unsupported {
                note("Les automatisations demandent la dernière version de l'intégration Paddock : mettez-la à jour puis redémarrez Home Assistant.")
            } else {
                if let device = store.autoFilter {
                    Button { withAnimation { store.autoFilter = nil } } label: {
                        HStack(spacing: 8) {
                            Text("Automatisations de « \(device.long) »").font(.m(14, .bold)).lineLimit(1)
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(pal.onAccent).padding(.horizontal, 14).frame(height: 38).background(pal.accent, in: Capsule())
                    }.buttonStyle(PressStyle()).frame(maxWidth: .infinity, alignment: .leading).fullWidth()
                }
                // l'alarme est celle de la maison, pas d'un appareil : absente quand on regarde celles d'un appareil
                if store.autoFilter == nil { AlarmSection() }
                VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Modes") { add("Mode") { store.autoEditing = .new(mode: true) } }
                if modes.isEmpty {
                    note(store.autoStatus == .loading ? "Chargement…" : "Un mode règle plusieurs appareils d'un seul appui : « Départ », « Bonne nuit »…")
                } else {
                    LazyVGrid(columns: cols, spacing: 10) { ForEach(modes) { ModeTile(mode: $0) } }
                }
                }
                VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Horaires et déclencheurs") { add("Horaire") { store.autoEditing = .new(mode: false) } }
                if schedules.isEmpty {
                    note(store.autoStatus == .loading ? "Chargement…" : "Un horaire agit tout seul : à heure fixe, au coucher du soleil, ou quand la maison se vide.")
                } else {
                    ForEach(schedules) { ScheduleRow(schedule: $0) }
                }
                }
            }
        }
        .onDisappear { store.autoFilter = nil }
    }

    private func add(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { Image(systemName: "plus").font(.system(size: 12, weight: .bold)); Text(label).font(.m(14, .bold)) }
                .foregroundStyle(pal.text).padding(.horizontal, 14).frame(height: 38).background(pal.surface, in: Capsule())
        }.buttonStyle(PressStyle())
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.m(14, .medium)).foregroundStyle(pal.text2)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(pal.sunk, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Un mode : un appui le lance, le crayon l'ouvre.
struct ModeTile: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let mode: Automation
    @State private var started = false

    var body: some View {
        Button {
            Task {
                guard await store.runAutomation(mode) else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation { started = true }
                try? await Task.sleep(for: .seconds(2.5))
                withAnimation { started = false }
            }
        } label: {
            VStack(alignment: .leading, spacing: 18) {
                IconCircle(symbol: started ? "checkmark" : AutoIcon.symbol(mode.icon), size: 44,
                           bg: started ? pal.green : pal.control, fg: started ? Color(hex: 0x12261C) : pal.text)
                VStack(alignment: .leading, spacing: 1) {
                    Text(mode.name).font(.m(17, .bold)).foregroundStyle(pal.text).lineLimit(1).minimumScaleFactor(0.85)
                    Text(started ? "Lancé" : mode.whatText).font(.m(13, .medium)).foregroundStyle(started ? pal.doneSub : pal.text2).lineLimit(1)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(started ? pal.done : pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .overlay(alignment: .topTrailing) {
            Button { store.autoEditing = mode } label: {
                Image(systemName: "pencil").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text2)
                    .frame(width: 38, height: 38).background(pal.control, in: Circle())
            }
            .buttonStyle(PressStyle(scale: 0.9)).padding(12)
            .accessibilityLabel("Modifier \(mode.name)")
        }
    }
}

/// Un horaire : la ligne l'ouvre, l'interrupteur le met en pause.
struct ScheduleRow: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let schedule: Automation

    var body: some View {
        HStack(spacing: 12) {
            IconCircle(symbol: AutoIcon.symbol(schedule.icon), size: 44, bg: schedule.enabled ? pal.on : pal.control, fg: schedule.enabled ? pal.accentText : pal.text3)
            VStack(alignment: .leading, spacing: 2) {
                Text(schedule.name).font(.m(16, .bold)).foregroundStyle(schedule.enabled ? pal.text : pal.text2).lineLimit(1)
                Text(schedule.whenText).font(.m(13, .semibold)).foregroundStyle(schedule.enabled ? pal.text : pal.text3).lineLimit(1).minimumScaleFactor(0.85)
                if !schedule.conditions.isEmpty {
                    Text(schedule.conditionsText).font(.m(13, .medium)).foregroundStyle(schedule.enabled ? pal.text2 : pal.text3).lineLimit(2)
                }
                Text(schedule.whatText).font(.m(13, .medium)).foregroundStyle(pal.text2).lineLimit(1)
                if let after = schedule.offAfterText {
                    Text(after).font(.m(13, .medium)).foregroundStyle(pal.text3).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button { store.setAutomation(schedule, enabled: !schedule.enabled) } label: {
                PillToggle(on: schedule.enabled).padding(.vertical, 12).padding(.leading, 8).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.94))
            .accessibilityLabel(schedule.enabled ? "Mettre en pause \(schedule.name)" : "Activer \(schedule.name)")
        }
        .padding(12)
        .background(pal.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture { store.autoEditing = schedule }
    }
}

/// Pastille posée sur la carte d'un appareil : des automatisations le pilotent.
/// Une seule : un appui l'ouvre. Plusieurs : leur nombre, un appui les montre dans Maison › Auto.
/// `compact` : l'icône seule (et le nombre) ; sinon le moment, « 06:00 → 08:00 ». Rien si l'appareil n'est dans aucune.
struct AutoBadge: View {
    let entity: String
    var compact = true
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @AppStorage("screen") private var screen: Screen = .home

    var body: some View {
        let mine = store.automations(for: entity)
        if let first = mine.first {
            let paused = mine.allSatisfy { !$0.enabled }
            let label = mine.count > 1 ? (compact ? "\(mine.count)" : "\(mine.count) automatisations") : compact ? "" : first.momentText.isEmpty ? first.name : first.momentText
            Button {
                if mine.count == 1 { store.autoEditing = first } else {
                    store.autoFilter = AutoDevice.all.first { $0.entity == entity }
                    screen = .automations
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock.badge.checkmark.fill").font(.system(size: 12, weight: .bold))
                    if !label.isEmpty { Text(label).font(.m(12, .bold)).tnum().lineLimit(1) }
                }
                .foregroundStyle(paused ? pal.text3 : pal.accentText)
                .padding(.horizontal, label.isEmpty ? 0 : 9)
                .frame(minWidth: 30, minHeight: 30)
                .background(pal.control, in: Capsule())
                .overlay(Capsule().strokeBorder(pal.bg, lineWidth: 2))
                // zone de toucher plus large que la pastille
                .padding(6).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.9))
            .padding(-6)
            .accessibilityLabel("Automatisations : " + mine.map(\.name).joined(separator: ", "))
        }
    }
}
