import SwiftUI

/// The notifications of the home besides the alarm (doorbell, someone seen, gate left open, low battery),
/// kept by the Paddock integration: the same settings as on the tablet.
struct PaddockNotices: Equatable {
    static let allKinds = ["doorbell", "person", "gate", "battery"]
    var phones: [String] = []
    var kinds: [String] = allKinds
    /// what this home can tell (paddock.yaml)
    var available: [String] = []
    var notifiers: [Notifier] = []

    struct Notifier: Equatable { let service: String; let name: String }

    init() {}
    init?(json: Any?) {
        guard let j = json as? [String: Any], let s = j["settings"] as? [String: Any] else { return nil }
        phones = s["phones"] as? [String] ?? []
        kinds = s["kinds"] as? [String] ?? []
        available = j["kinds"] as? [String] ?? []
        notifiers = (j["notifiers"] as? [[String: Any]] ?? []).compactMap { n in
            guard let service = n["service"] as? String, let name = n["name"] as? String else { return nil }
            return Notifier(service: service, name: name)
        }
    }

    static func kindName(_ k: String) -> String {
        switch k {
        case "doorbell": return "On sonne"
        case "person": return "Une caméra voit quelqu'un"
        case "gate": return "Portail resté ouvert"
        case "battery": return "Pile faible"
        default: return k
        }
    }
}

extension HomeStore {
    /// nil when the integration is older than 0.13.0
    func loadNotices() async -> PaddockNotices? {
        PaddockNotices(json: try? await client.send(["type": "paddock/notices/get"]))
    }
    func saveNotices(_ n: PaddockNotices) async -> String? {
        do { _ = try await client.send(["type": "paddock/notices/save", "settings": ["phones": n.phones, "kinds": n.kinds]]); return nil } catch { return error.localizedDescription }
    }
    func testNotices(_ phones: [String]) async -> String? {
        do { _ = try await client.send(["type": "paddock/notices/test", "phones": phones]); return nil } catch { return error.localizedDescription }
    }
}

struct NoticesSheet: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var notices: PaddockNotices?
    @State private var loading = true
    @State private var error = ""
    @State private var tested = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Notifications").font(.m(24, .bold)).foregroundStyle(pal.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(pal.text)
                            .frame(width: 40, height: 40).background(pal.surface, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel("Fermer")
                }
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                } else if let n = notices {
                    form(n)
                } else {
                    hint("Il faut la version 0.13.0 de l'intégration Paddock dans Home Assistant.").padding(.top, 10)
                }
            }
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            if notices != nil {
                VStack(spacing: 8) {
                    if !error.isEmpty { Text(error).font(.m(13, .semibold)).foregroundStyle(pal.coralText).frame(maxWidth: .infinity, alignment: .leading) }
                    Button { save() } label: {
                        Text("Enregistrer").font(.m(16, .bold)).foregroundStyle(pal.onAccent)
                            .frame(maxWidth: .infinity).frame(height: 54).background(pal.accent, in: Capsule())
                    }.buttonStyle(PressStyle(scale: 0.98))
                }
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8).background(pal.bg)
            }
        }
        .task {
            notices = await store.loadNotices()
            loading = false
        }
    }

    @ViewBuilder private func form(_ n: PaddockNotices) -> some View {
        let kinds = PaddockNotices.allKinds.filter { n.available.contains($0) }
        let gone = n.phones.filter { s in !n.notifiers.contains { $0.service == s } }
        label("Prévenir pour")
        if kinds.isEmpty {
            hint("paddock.yaml ne nomme ni sonnette, ni caméra qui détecte les personnes, ni portail, ni pile à surveiller.")
        } else {
            FlowLayout { ForEach(kinds, id: \.self) { k in chip(PaddockNotices.kindName(k), chosen: n.kinds.contains(k)) { edit { $0.kinds = flip($0.kinds, k) } } } }
        }
        hint("Celles de l'alarme sont dans ses réglages.")

        label("Prévenir ces téléphones")
        if n.notifiers.isEmpty && gone.isEmpty {
            hint("Aucun téléphone : autorise les notifications de Paddock sur un iPhone, ou installe l'application Home Assistant et connecte-la à cette maison.")
        } else {
            FlowLayout {
                ForEach(n.notifiers, id: \.service) { p in chip(p.name, chosen: n.phones.contains(p.service)) { edit { $0.phones = flip($0.phones, p.service) } } }
                ForEach(gone, id: \.self) { s in chip("Téléphone retiré", chosen: true) { edit { $0.phones = flip($0.phones, s) } } }
            }
        }
        hint("Les iPhone de l'app Paddock et les téléphones de l'app Home Assistant. Les messages sont dans la langue de paddock.yaml.")
        if !n.phones.isEmpty {
            FlowLayout {
                chip(tested ? "Essai envoyé" : "Envoyer un essai", chosen: tested) {
                    Task {
                        if let refused = await store.testNotices(n.phones) { error = "Refusé par Home Assistant (\(refused))."; return }
                        tested = true
                        try? await Task.sleep(for: .seconds(2.5))
                        tested = false
                    }
                }
            }
        }
    }

    private func edit(_ change: (inout PaddockNotices) -> Void) {
        guard var n = notices else { return }
        change(&n)
        notices = n
        error = ""
    }

    private func flip(_ list: [String], _ item: String) -> [String] {
        list.contains(item) ? list.filter { $0 != item } : list + [item]
    }

    private func save() {
        guard var n = notices else { return }
        n.phones = n.phones.filter { s in n.notifiers.contains { $0.service == s } }   // a phone gone is left out
        Task {
            if let refused = await store.saveNotices(n) { error = "Refusé par Home Assistant (\(refused))."; return }
            dismiss()
        }
    }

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
