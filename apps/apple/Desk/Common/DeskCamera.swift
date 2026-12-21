import SwiftUI
import AVKit

/// Direct d'une caméra en plein écran (HLS de Home Assistant) ; image fixe rafraîchie en attendant ou en secours.
/// Ouvert tout seul quand on sonne, refermé au bout de 2 minutes dans ce cas.
struct CameraLiveDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let camera: String
    @State private var player: AVPlayer?
    @State private var failed = false

    private var name: String { HomeConfig.cameras.first { $0.id == camera }?.name ?? camera }
    /// Boutons de cette caméra (portail, lumière…) ; aucun, pas de rangée.
    private var actions: [PaddockConfig.Cameras.Action] { HomeConfig.cameras.first { $0.id == camera }?.actions ?? [] }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player).ignoresSafeArea()
            } else {
                LiveImage(url: store.snapshot(camera)).aspectRatio(16 / 9, contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: m.gap * 0.5) {
                if store.ringing && camera == HomeConfig.doorbellCamera {
                    Label("On sonne", systemImage: "bell.fill").font(.m(m.body, .bold)).foregroundStyle(pal.onAccent)
                        .padding(.horizontal, m.gap * 0.6).padding(.vertical, m.gap * 0.3).background(pal.accent, in: Capsule())
                }
                Text(name).font(.m(m.h2, .bold)).foregroundStyle(.white)
                Text(player == nil ? (failed ? "Image fixe" : "Connexion au direct…") : "En direct").font(.m(m.small, .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                #if os(macOS)
                Button { close() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white).frame(width: 32, height: 32).background(.white.opacity(0.18), in: Circle()) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
                #endif
            }
            .padding(m.pad * 0.6)
            .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            if !actions.isEmpty {
                VStack {
                    Spacer()
                    HStack(spacing: m.gap * 0.5) {
                        ForEach(actions, id: \.entity) { a in
                            let state = store.e(a.entity)?.state
                            let on = HomeConfig.CameraButton.active(a.entity, state: state)
                            let off = !store.avail(a.entity) || HomeConfig.CameraButton.moving(a.entity, state: state)
                            Pill(icon: Symbols.sf(a.icon, "bolt.fill"), title: a.name, accent: on) {
                                if let p = HomeConfig.CameraButton.press(a.entity, state: state) { store.call(p.domain, p.service, ["entity_id": a.entity]) }
                            }
                            .disabled(off).opacity(off ? 0.5 : 1)
                        }
                    }
                    .padding(m.pad * 0.6)
                }
                .frame(maxWidth: .infinity)
            }
        }
        #if os(tvOS)
        .onExitCommand { close() }
        #endif
        .task {
            if let u = await store.hlsURL(camera) {
                let p = AVPlayer(url: u)
                p.isMuted = camera != HomeConfig.doorbellCamera
                player = p; p.play()
            } else { failed = true }
        }
        .task(id: store.ringAt) {
            // sonnette ouverte toute seule : on la referme après 2 minutes
            guard store.ringing, camera == HomeConfig.doorbellCamera else { return }
            try? await Task.sleep(for: .seconds(120))
            if !Task.isCancelled { close() }
        }
        .onDisappear { player?.pause(); player = nil }
    }

    private func close() { player?.pause(); store.liveCamera = nil }
}

/// Connexion : adresse de Home Assistant, puis identifiant et mot de passe (et code si double authentification).
struct LoginDesk: View {
    @Environment(DeskStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.metrics) private var m
    let deviceName: String
    @State private var address = ""
    @State private var flowID: String?
    @State private var fields: [String] = []
    @State private var values: [String: String] = [:]
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: m.gap) {
            Text("Paddock").font(.m(m.title * 1.4, .bold)).foregroundStyle(pal.text)
            Text("Connecte cet appareil à Home Assistant avec ton compte. Le mot de passe n'est pas gardé : un jeton « \(deviceName) » est créé dans ton profil Home Assistant, où tu peux le révoquer.")
                .font(.m(m.body, .medium)).foregroundStyle(pal.text2).fixedSize(horizontal: false, vertical: true)
            if flowID == nil {
                field("Adresse de Home Assistant", text: $address, secure: false)
            } else {
                ForEach(fields, id: \.self) { f in
                    field(HALogin.label(f), text: Binding(get: { values[f] ?? "" }, set: { values[f] = $0 }), secure: f == "password")
                }
            }
            if let error { Label(error, systemImage: "exclamationmark.triangle.fill").font(.m(m.body, .semibold)).foregroundStyle(pal.coralText) }
            HStack(spacing: m.gap) {
                Pill(icon: busy ? "hourglass" : "arrow.right", title: flowID == nil ? "Continuer" : "Se connecter", accent: true) { Task { await next() } }
                    .disabled(busy)
                if flowID != nil { Pill(icon: "arrow.uturn.backward", title: "Changer d'adresse") { flowID = nil; error = nil } }
            }
        }
        .frame(maxWidth: m.tileMin * 4)
        .padding(m.pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(pal.bg.ignoresSafeArea())
        .onAppear { if address.isEmpty { address = store.serverURL } }
    }

    @ViewBuilder private func field(_ label: String, text: Binding<String>, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.m(m.small, .bold)).foregroundStyle(pal.text2)
            Group {
                if secure { SecureField(label, text: text) } else { TextField(label, text: text) }
            }
            .font(.m(m.body, .medium))
            .textContentType(secure ? .password : (label == HALogin.label("username") ? .username : nil))
            .autocorrectionDisabled()
            #if os(macOS)
            .textFieldStyle(.roundedBorder)
            #endif
        }
    }

    private func next() async {
        busy = true; error = nil
        defer { busy = false }
        do {
            let login = try HALogin(address)
            let step: HALogin.Step
            if let flowID { step = try await login.submit(flowID, values.filter { fields.contains($0.key) }) }
            else { step = try await login.start() }
            switch step {
            case .form(let id, let f, let err):
                flowID = id; fields = f; error = err
                if f.contains("code") { values["code"] = "" }
            case .done(let code):
                let token = try await login.longLivedToken(code: code, name: deviceName)
                values = [:]
                store.signedIn(url: address, token: token)
            }
        } catch {
            self.error = error.localizedDescription
            if case HALogin.Failure.refused = error { flowID = nil }
        }
    }
}
