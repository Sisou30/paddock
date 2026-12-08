import SwiftUI

/// Créer ou modifier un mode ou un horaire : son nom, quand il agit, ce que fait chaque appareil.
struct AutomationEditor: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    @State var draft: Automation
    @State private var error = ""
    @State private var saving = false

    private static let offsets = [-60, -30, -15, 0, 15, 30, 60]
    private static let dayLetters = ["L", "M", "M", "J", "V", "S", "D"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(draft.uid != nil ? "Modifier" : draft.isMode ? "Nouveau mode" : "Nouvel horaire").font(.m(24, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text)
                            .frame(width: 40, height: 40).background(pal.surface, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Fermer")
                }
                .padding(.bottom, 4)

                label("Nom")
                TextField("", text: $draft.name, prompt: Text(draft.isMode ? "Départ" : "Pompe de la piscine").foregroundStyle(pal.text3))
                    .font(.m(17, .semibold)).foregroundStyle(pal.text).tint(pal.accent)
                    .autocorrectionDisabled().submitLabel(.done)
                    .padding(.horizontal, 16).frame(height: 52)
                    .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .onChange(of: draft.name) { _, new in if new.count > 40 { draft.name = String(new.prefix(40)) } }

                label("Icône")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                    ForEach(AutoIcon.all, id: \.name) { icon in
                        let chosen = draft.icon == icon.name
                        Button { draft.icon = icon.name } label: {
                            Image(systemName: icon.symbol).font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(chosen ? pal.onAccent : pal.text2)
                                .frame(maxWidth: .infinity).frame(height: 42)
                                .background(chosen ? pal.accent : pal.surface, in: Circle())
                        }.buttonStyle(PressStyle(scale: 0.9))
                    }
                }

                label("Quand")
                Segmented(items: [("manual", "Bouton", nil), ("time", "Heure", nil), ("sun", "Soleil", nil), ("presence", "Présence", nil)], selection: kind)
                when

                if !draft.isMode {
                    label("Jours")
                    HStack(spacing: 6) {
                        ForEach(0 ..< 7, id: \.self) { day in
                            let chosen = draft.activeDays.contains(day)
                            Button { draft.toggle(day: day) } label: {
                                Text(Self.dayLetters[day]).font(.m(14, .bold)).foregroundStyle(chosen ? pal.onAccent : pal.text2)
                                    .frame(maxWidth: .infinity).frame(height: 42)
                                    .background(chosen ? pal.accent : pal.surface, in: Circle())
                            }.buttonStyle(PressStyle(scale: 0.9))
                        }
                    }
                }

                label("Ce que font les appareils")
                ForEach(AutoDevice.groups, id: \.self) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group).font(.m(15, .bold)).foregroundStyle(pal.text).padding(.leading, 4).padding(.top, 4)
                        ForEach(AutoDevice.all.filter { $0.group == group }) { device in deviceRow(device) }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { footer }
        .onChange(of: draft) { error = "" }   // toute modification répond au dernier message
    }

    // MARK: quand

    private var kind: Binding<String> {
        Binding(get: { draft.trigger.kind }, set: { new in
            guard new != draft.trigger.kind else { return }
            switch new {
            case "time": draft.trigger = .time(at: "07:00", end: nil)
            case "sun": draft.trigger = .sun(event: "sunset", offset: 0)
            case "presence": draft.trigger = .presence(event: "everyone_left")
            default: draft.trigger = .manual
            }
        })
    }

    @ViewBuilder private var when: some View {
        switch draft.trigger {
        case .manual:
            hint("Un bouton dans l'app : rien ne se passe tant qu'on n'appuie pas.")
        case .time(let at, let end):
            VStack(spacing: 0) {
                HStack {
                    Text("À").font(.m(15, .semibold)).foregroundStyle(pal.text)
                    Spacer()
                    clock(at) { draft.trigger = .time(at: $0, end: end) }
                }
                .frame(height: 52)
                Rectangle().fill(pal.track).frame(height: 1)
                HStack {
                    Text("Jusqu'à").font(.m(15, .semibold)).foregroundStyle(pal.text)
                    Spacer()
                    if let end {
                        clock(end) { draft.trigger = .time(at: at, end: $0) }
                        Button { draft.trigger = .time(at: at, end: nil) } label: {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(pal.text2)
                                .frame(width: 34, height: 34).background(pal.control, in: Circle())
                        }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Retirer l'heure de fin")
                    } else {
                        Button { draft.trigger = .time(at: at, end: Self.later(at)) } label: {
                            Text("Ajouter une fin").font(.m(14, .bold)).foregroundStyle(pal.text)
                                .padding(.horizontal, 14).frame(height: 36).background(pal.control, in: Capsule())
                        }.buttonStyle(PressStyle())
                    }
                }
                .frame(height: 52)
            }
            .padding(.horizontal, 16)
            .background(pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            hint(end == nil ? "Ajoutez une heure de fin pour une plage : ce qui a été allumé s'éteint à la fin."
                            : "À la fin de la plage, ce qui a été allumé s'éteint (et l'inverse). Les volets ne bougent pas.")
        case .sun(let event, let offset):
            Segmented(items: [("sunrise", "Lever du soleil", nil), ("sunset", "Coucher du soleil", nil)],
                      selection: Binding(get: { event }, set: { draft.trigger = .sun(event: $0, offset: offset) }))
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Self.offsets, id: \.self) { minutes in
                        chip(minutes == 0 ? "Pile" : "\(abs(minutes)) min \(minutes < 0 ? "avant" : "après")", chosen: minutes == offset) {
                            draft.trigger = .sun(event: event, offset: minutes)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        case .presence(let event):
            Segmented(items: [("everyone_left", "Tout le monde est parti", nil), ("someone_arrived", "Quelqu'un rentre", nil)],
                      selection: Binding(get: { event }, set: { draft.trigger = .presence(event: $0) }))
        }
    }

    /// Une heure « HH:mm » réglée avec la roue du système.
    private func clock(_ value: String, _ set: @escaping (String) -> Void) -> some View {
        DatePicker("", selection: Binding(get: { Self.date(value) }, set: { set(Self.text($0)) }), displayedComponents: .hourAndMinute)
            .labelsHidden().tint(pal.accent)
            .environment(\.locale, Locale(identifier: "fr_FR"))
    }

    private static func date(_ clock: String) -> Date {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: parts.first ?? 7, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
    }
    private static func text(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    /// Une heure plus tard, pour proposer une fin.
    private static func later(_ clock: String) -> String { text(date(clock).addingTimeInterval(3600)) }

    // MARK: appareils

    private func deviceRow(_ device: AutoDevice) -> some View {
        let current = draft.action(for: device.entity)
        let chips = HStack(spacing: 6) {
            ForEach(device.choices) { choice in
                let chosen = current?.kind == choice.kind && (choice.kind != "position" || current?.value == choice.value)
                // un second appui sur le choix en cours laisse l'appareil tranquille
                chip(choice.label, chosen: chosen) { draft.set(device.entity, chosen ? nil : (kind: choice.kind, value: choice.value)) }
            }
        }
        let title = HStack(spacing: 10) {
            Image(systemName: device.symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(current != nil ? pal.accentText : pal.text2).frame(width: 24)
            Text(device.name).font(.m(15, .semibold)).foregroundStyle(current != nil ? pal.text : pal.text2).lineLimit(1).minimumScaleFactor(0.85)
        }
        return Group {
            // quatre choix ne tiennent pas à côté du nom : ils passent dessous
            if device.choices.count > 2 {
                VStack(alignment: .leading, spacing: 10) { title; chips }
            } else {
                HStack { title; Spacer(minLength: 8); chips }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(current != nil ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: pied

    private var footer: some View {
        VStack(spacing: 8) {
            if !error.isEmpty { Text(error).font(.m(13, .semibold)).foregroundStyle(pal.coralText).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(spacing: 10) {
                if draft.uid != nil {
                    Button { store.deleteAutomation(draft); dismiss() } label: {
                        HStack(spacing: 6) { Image(systemName: "trash").font(.system(size: 14, weight: .bold)); Text("Supprimer").font(.m(15, .bold)) }
                            .foregroundStyle(pal.coralText).padding(.horizontal, 18).frame(height: 54).background(pal.surface, in: Capsule())
                    }.buttonStyle(PressStyle())
                }
                Button { save() } label: {
                    Text(draft.actions.isEmpty ? "Enregistrer" : "Enregistrer · \(Fmt.plural(draft.actions.count, "appareil", "appareils"))")
                        .font(.m(16, .bold)).foregroundStyle(pal.onAccent).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).frame(height: 54).background(pal.accent, in: Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.98)).disabled(saving).opacity(saving ? 0.6 : 1)
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
        .background(pal.bg)
    }

    private func save() {
        if let problem = draft.problem { error = problem; return }
        saving = true
        Task {
            let refused = await store.saveAutomation(draft)
            saving = false
            if let refused { error = "Home Assistant l'a refusée (\(refused))." } else { dismiss() }
        }
    }

    // MARK: petits éléments

    private func label(_ text: String) -> some View {
        Text(text).font(.m(13, .bold)).foregroundStyle(pal.text3).padding(.leading, 4).padding(.top, 10)
    }
    private func hint(_ text: String) -> some View {
        Text(text).font(.m(13, .medium)).foregroundStyle(pal.text3).padding(.horizontal, 4).fixedSize(horizontal: false, vertical: true)
    }
    private func chip(_ text: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.m(13, .bold)).foregroundStyle(chosen ? pal.onAccent : pal.text).lineLimit(1).fixedSize()
                .padding(.horizontal, 12).frame(height: 36).background(chosen ? pal.accent : pal.control, in: Capsule())
        }.buttonStyle(PressStyle(scale: 0.94))
    }
}
