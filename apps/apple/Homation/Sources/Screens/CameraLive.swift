import SwiftUI
import WebKit
import AVKit

/// Direct plein écran : WebRTC (go2rtc intégré à Home Assistant, < 1 s) → HLS → image toutes les 2 s.
struct CameraLiveView: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    let camera: String
    enum Mode: Equatable { case rtc, hls(URL), snapshot }
    @State private var mode: Mode = .rtc
    @State private var playing = false
    @State private var muted = false
    @State private var fallbackTask: Task<Void, Never>?
    @State private var talk = TalkSession()
    @Environment(\.scenePhase) private var phase

    /// Hold-to-talk cuts the camera's sound while pressed.
    private var silent: Bool { muted || talk.cutsSound }
    /// Talking needs a live picture: the integration refuses without one.
    private var canTalk: Bool { talk.status != nil && playing && mode != .snapshot }

    private var name: String { HomeConfig.cameras.first { $0.id == camera }?.name ?? store.e(camera)?.name ?? "Caméra" }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            ZStack {
                Color.black.ignoresSafeArea()
                content(wide: wide)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            AppDelegate.allowRotation(true)
            if store.webRTCParams == nil { fallBack() }
            fallbackTask = Task { try? await Task.sleep(for: .seconds(9)); if !Task.isCancelled && !playing { fallBack() } }
        }
        .onDisappear { fallbackTask?.cancel(); talk.stop(); AppDelegate.allowRotation(false) }
        .task(id: store.conn == .connected) { await talk.load(camera, client: store.client) }
        .onChange(of: phase) { _, p in if p != .active { talk.stop() } }
    }

    /// Upright: the name and the buttons above the picture. On its side the picture takes the whole screen
    /// and the buttons sit on it, so that the height is not spent on a header.
    @ViewBuilder private func content(wide: Bool) -> some View {
        if wide {
            picture(wide: true)
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 8) {
                        Circle().fill(playing ? pal.coral : pal.text3).frame(width: 9, height: 9)
                        Text(name).font(.m(16, .bold)).foregroundStyle(.white)
                    }
                    .padding(.horizontal, 14).frame(height: 36).floating(pal, .black.opacity(0.45), in: Capsule()).padding(12)
                }
                .overlay(alignment: .top) {
                    TimelineView(.periodic(from: .now, by: 1)) { t in
                        if let line = talk.line(at: t.date) {
                            Text(line).font(.m(13, .semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).frame(minHeight: 36).floating(pal, .black.opacity(0.6), in: Capsule()).padding(.top, 62)
                        }
                    }
                }
                .overlay(alignment: .topTrailing) { controls.padding(12) }
                .ignoresSafeArea(edges: .horizontal)
        } else {
            VStack(spacing: 14) {
                header
                picture(wide: false)
                if canTalk { TalkButton(talk: talk, wide: false) }
            }
            .padding(.vertical, 8)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if mode != .snapshot {
                Button { muted.toggle() } label: {
                    HStack(spacing: 6) { Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill"); Text(muted ? "Son coupé" : "Son").font(.m(14, .bold)) }
                        .foregroundStyle(muted ? .white : pal.onAccent).padding(.horizontal, 14).frame(height: 44)
                        .background(muted ? Color(hex: 0x332E29) : pal.accent, in: Capsule())
                }.buttonStyle(PressStyle())
            }
            Button { store.liveCamera = nil } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Color(hex: 0x332E29), in: Circle())
            }.buttonStyle(PressStyle())
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Circle().fill(playing ? pal.coral : pal.text3).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.m(22, .bold)).foregroundStyle(.white)
                TimelineView(.periodic(from: .now, by: 1)) { t in
                    Text(talk.line(at: t.date) ?? status).font(.m(13, .semibold)).foregroundStyle(store.ringing && camera == HomeConfig.doorbellCamera ? pal.accent : Color(hex: 0x8C8379))
                }
            }
            Spacer()
            controls
        }
        .padding(.horizontal, 18)
    }

    private func picture(wide: Bool) -> some View {
        ZStack {
            // dernière image en attendant le flux
            RemoteImage(url: store.imageURL(store.e(camera)?.string("entity_picture")), contentMode: .fit)
            switch mode {
            case .rtc:
                if let p = store.webRTCParams {
                    WebRTCPlayer(entity: camera, ws: p.ws, base: p.base, token: p.token, muted: silent) { ev in
                        switch ev {
                        case "playing": playing = true; fallbackTask?.cancel()
                        case "muted": muted = true
                        default: fallBack()
                        }
                    }
                }
            case .hls(let url):
                HLSPlayer(url: url, muted: silent) { ok in if ok { playing = true; fallbackTask?.cancel() } else { mode = .snapshot } }
            case .snapshot:
                SnapshotLoop(camera: camera)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .zoomable()
        .overlay(alignment: .bottom) { bottomBar(wide: wide) }
        .clipShape(RoundedRectangle(cornerRadius: wide ? 0 : 24, style: .continuous))
        .padding(.horizontal, wide ? 0 : 10)
    }

    private var actions: [PaddockConfig.Cameras.Action] { HomeConfig.cameras.first { $0.id == camera }?.actions ?? [] }

    /// The camera's buttons, centred when they all fit, scrolled when they do not. Sideways the microphone
    /// sits in their middle and stays put.
    @ViewBuilder private func bottomBar(wide: Bool) -> some View {
        let mic = wide && canTalk
        if mic || !actions.isEmpty {
            let half = (actions.count + 1) / 2
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    if mic {
                        buttons(Array(actions.prefix(half)))
                        TalkButton(talk: talk, wide: true)
                        buttons(Array(actions.dropFirst(half)))
                    } else {
                        buttons(actions)
                    }
                }
                HStack(spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) { buttons(actions) } }
                    if mic { TalkButton(talk: talk, wide: true) }
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 12)
            .frame(height: 68, alignment: .bottom)
        }
    }

    private func buttons(_ list: [PaddockConfig.Cameras.Action]) -> some View {
        ForEach(list, id: \.entity) { a in actionButton(a) }
    }

    /// Bouton d'une action de la caméra (portail, lumière…) : allumé quand c'est ouvert ou allumé, grisé tant que ça bouge.
    private func actionButton(_ a: PaddockConfig.Cameras.Action) -> some View {
        let state = store.e(a.entity)?.state
        let on = HomeConfig.CameraButton.active(a.entity, state: state)
        let off = !store.avail(a.entity) || HomeConfig.CameraButton.moving(a.entity, state: state)
        return Button {
            if let p = HomeConfig.CameraButton.press(a.entity, state: state) { store.call(p.domain, p.service, ["entity_id": a.entity]) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: Symbols.sf(a.icon, "bolt.fill"))
                Text(a.name).font(.m(15, .bold)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(on ? pal.onAccent : .white).padding(.horizontal, 18).frame(height: 48)
            .floating(pal, on ? pal.accent : Color(hex: 0x332E29), in: Capsule(), tint: on ? pal.accent : nil)
            .opacity(off ? 0.5 : 1)
        }
        .buttonStyle(PressStyle())
        .disabled(off)
    }

    private var status: String {
        let ring = store.ringing && camera == HomeConfig.doorbellCamera ? "On sonne · " : ""
        switch mode {
        case .rtc: return ring + (playing ? "En direct" : "Connexion au direct…")
        case .hls: return ring + (playing ? "En direct · différé de quelques secondes" : "Connexion au direct…")
        case .snapshot: return ring + "Image toutes les 2 s"
        }
    }

    private func fallBack() {
        guard case .rtc = mode else { if case .hls = mode { mode = .snapshot }; return }
        playing = false
        Task {
            if let u = await store.hlsURL(camera) { mode = .hls(u) } else { mode = .snapshot }
            fallbackTask = Task { try? await Task.sleep(for: .seconds(15)); if !Task.isCancelled && !playing { mode = .snapshot } }
        }
    }
}

/// Lecteur WebRTC : une petite page embarquée parle à l'API WebSocket de HA (camera/webrtc/offer).
struct WebRTCPlayer: UIViewRepresentable {
    let entity: String, ws: URL, base: URL, token: String
    var muted: Bool
    var onEvent: (String) -> Void

    func makeCoordinator() -> Coord { Coord(onEvent: onEvent) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.userContentController.add(context.coordinator, name: "hm")
        let v = WKWebView(frame: .zero, configuration: cfg)
        v.isOpaque = false; v.backgroundColor = .clear; v.scrollView.isScrollEnabled = false
        v.isUserInteractionEnabled = false
        let args = try? JSONSerialization.data(withJSONObject: [ws.absoluteString, token, entity])
        let html = Self.page.replacingOccurrences(of: "__ARGS__", with: String(decoding: args ?? Data("[]".utf8), as: UTF8.self))
        v.loadHTMLString(html, baseURL: base)
        context.coordinator.web = v
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {
        context.coordinator.onEvent = onEvent
        if context.coordinator.muted != muted {
            context.coordinator.muted = muted
            v.evaluateJavaScript("setMuted(\(muted))")
        }
    }

    static func dismantleUIView(_ v: WKWebView, coordinator: Coord) {
        v.evaluateJavaScript("stop()")
        v.configuration.userContentController.removeScriptMessageHandler(forName: "hm")
    }

    final class Coord: NSObject, WKScriptMessageHandler {
        var onEvent: (String) -> Void
        var muted = false
        weak var web: WKWebView?
        init(onEvent: @escaping (String) -> Void) { self.onEvent = onEvent }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            if let s = m.body as? String { onEvent(s) }
        }
    }

    static let page = """
    <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
    <style>html,body{margin:0;height:100%;background:transparent}video{width:100%;height:100%;object-fit:contain}</style></head>
    <body><video id="v" autoplay playsinline></video><script>
    const [WS, TOKEN, ENT] = __ARGS__;
    const post = s => window.webkit.messageHandlers.hm.postMessage(s);
    const v = document.getElementById('v');
    let ws, pc, id = 1, sid = null, done = false;
    const pend = {}, early = [];
    function setMuted(m) { v.muted = m; if (!m) v.play().catch(() => {}); }
    function stop() { done = true; try { pc && pc.close(); } catch (e) {} try { ws && ws.close(); } catch (e) {} }
    function fail() { if (!done) { done = true; post('error'); } }
    function send(o) { o.id = id++; ws.send(JSON.stringify(o)); return o.id; }
    function cand(c) { send({ type: 'camera/webrtc/candidate', entity_id: ENT, session_id: sid, candidate: c }); }
    v.addEventListener('playing', () => post('playing'));
    ws = new WebSocket(WS);
    ws.onclose = () => { if (!done) fail(); };
    ws.onmessage = async ev => {
      const m = JSON.parse(ev.data);
      if (m.type === 'auth_required') ws.send(JSON.stringify({ type: 'auth', access_token: TOKEN }));
      else if (m.type === 'auth_invalid') fail();
      else if (m.type === 'auth_ok') start();
      else if (m.id && pend[m.id]) pend[m.id](m);
    };
    async function start() {
      let conf = {};
      await new Promise(r => { pend[send({ type: 'camera/webrtc/get_client_config', entity_id: ENT })] = m => { if (m.success && m.result) conf = m.result.configuration || {}; r(); }; });
      pc = new RTCPeerConnection(conf);
      pc.addTransceiver('video', { direction: 'recvonly' }); pc.addTransceiver('audio', { direction: 'recvonly' });
      const ms = new MediaStream(); v.srcObject = ms;
      pc.ontrack = e => { ms.addTrack(e.track); v.play().catch(() => { v.muted = true; post('muted'); v.play().catch(() => {}); }); };
      pc.onconnectionstatechange = () => { if (['failed', 'closed'].includes(pc.connectionState)) fail(); };
      pc.onicecandidate = e => { if (!e.candidate) return; const c = e.candidate.toJSON(); sid ? cand(c) : early.push(c); };
      const offer = await pc.createOffer(); await pc.setLocalDescription(offer);
      const oid = send({ type: 'camera/webrtc/offer', entity_id: ENT, offer: offer.sdp });
      pend[oid] = async m => {
        if (m.type === 'result') { if (!m.success) fail(); return; }
        const e = m.event || {};
        if (e.type === 'session') { sid = e.session_id; early.splice(0).forEach(cand); }
        else if (e.type === 'answer') await pc.setRemoteDescription({ type: 'answer', sdp: e.answer });
        else if (e.type === 'candidate' && e.candidate) { try { await pc.addIceCandidate(typeof e.candidate === 'string' ? { candidate: e.candidate, sdpMLineIndex: 0 } : e.candidate); } catch (x) {} }
        else if (e.type === 'error') fail();
      };
    }
    </script></body></html>
    """
}

/// Lecteur HLS natif (AVPlayer) sans commandes.
struct HLSPlayer: UIViewRepresentable {
    let url: URL
    var muted: Bool
    var onReady: (Bool) -> Void

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        var obs: NSKeyValueObservation?
    }

    func makeUIView(context: Context) -> PlayerView {
        let v = PlayerView()
        v.isUserInteractionEnabled = false
        let p = AVPlayer(url: url)
        p.automaticallyWaitsToMinimizeStalling = false
        p.isMuted = muted
        v.playerLayer.player = p
        v.playerLayer.videoGravity = .resizeAspect
        v.obs = p.observe(\.timeControlStatus) { pl, _ in
            if pl.timeControlStatus == .playing { DispatchQueue.main.async { onReady(true) } }
            if pl.currentItem?.status == .failed { DispatchQueue.main.async { onReady(false) } }
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        p.play()
        return v
    }
    func updateUIView(_ v: PlayerView, context: Context) { v.playerLayer.player?.isMuted = muted }
    static func dismantleUIView(_ v: PlayerView, coordinator: ()) { v.playerLayer.player?.pause(); v.obs = nil }
}

/// Dernier recours : l'image de la caméra rafraîchie toutes les 2 s.
struct SnapshotLoop: View {
    @Environment(HomeStore.self) private var store
    let camera: String
    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { ctx in
            let u = store.imageURL(store.e(camera)?.string("entity_picture"))?.busting("\(Int(ctx.date.timeIntervalSince1970))")
            RemoteImage(url: u, contentMode: .fit)
        }
    }
}

/// Lecture d'un événement enregistré (vidéo si disponible, sinon image).
struct EventPlayer: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    let event: CamEvent
    /// the recording of this detection is still expected
    var waiting = false
    @State private var player: AVPlayer?
    @State private var image: URL?

    private var title: String { "\(event.kindLabel) · \(event.cameraName)" }

    /// Upright: the sheet. Sideways: the picture or the video takes the whole screen.
    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            VStack(spacing: 0) {
                if !wide {
                    SheetHeader(title: title,
                                sub: event.date.formatted(.dateTime.weekday(.wide).day().month().hour().minute().locale(Fmt.fr)).capitalizedFirst)
                }
                // the same view in both layouts: turning the phone does not restart the video
                ZStack {
                    RoundedRectangle(cornerRadius: wide ? 0 : 24, style: .continuous).fill(Color.black)
                    if let player { VideoPlayer(player: player) }
                    else if let image { RemoteImage(url: image, contentMode: .fit) }
                    else { ProgressView().tint(pal.text2) }
                }
                .zoomable()
                // a height of its own: with no ratio asked, SwiftUI takes the picture's, and the view sat on the left
                .frame(height: wide ? geo.size.height : (geo.size.width - 32) * 10 / 16)
                .clipShape(RoundedRectangle(cornerRadius: wide ? 0 : 24, style: .continuous))
                .padding(wide ? 0 : 16)
                if !wide {
                    if event.video == nil {
                        Text(waiting ? "Vidéo en cours d'enregistrement…" : "Pas de vidéo enregistrée pour cette détection").font(.m(13, .medium)).foregroundStyle(pal.text2)
                    }
                    if let camera = store.camera(ofFolder: event.dir) {
                        Button { watchLive(camera) } label: {
                            HStack(spacing: 8) { Image(systemName: "video.fill"); Text("Voir en direct").font(.m(15, .bold)) }
                                .foregroundStyle(pal.text).frame(maxWidth: .infinity).frame(height: 52)
                                .background(pal.surface, in: Capsule())
                        }
                        .buttonStyle(PressStyle()).padding(16)
                    }
                    Spacer()
                }
            }
            // the whole screen, so that the picture is centred and the button sits in the real corner
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .overlay(alignment: .topTrailing) {
                if wide {
                    Button { dismiss() } label: {
                        // the size of the video's own buttons, on a grey that still shows over the black bars
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 38, height: 38).floating(pal, Color(hex: 0x332E29).opacity(0.9), in: Circle())
                            .frame(width: 44, height: 44).contentShape(Circle())
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel("Fermer")
                    // over a video: right of its top right button, in the margin of the rounded screen;
                    // without such a margin (no notch), just below that button
                    .padding(.top, player == nil ? 12 : geo.safeAreaInsets.trailing >= 50 ? 5 : 52)
                    .padding(.trailing, player == nil ? 12 : geo.safeAreaInsets.trailing >= 50 ? 18 - geo.safeAreaInsets.trailing : 5)
                }
            }
        }
        .background { GeometryReader { g in if g.size.width > g.size.height { Color.black.ignoresSafeArea() } } .ignoresSafeArea() }
        // again when the recording arrives
        .task(id: event.video) {
            if let i = event.image { image = await store.resolveMedia(i) }
            if let v = event.video, let u = await store.resolveMedia(v) {
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                let p = AVPlayer(url: u); player = p; p.play()
            }
        }
        .onAppear { AppDelegate.allowRotation(true) }
        .onDisappear { player?.pause(); AppDelegate.allowRotation(false) }
    }

    /// The sheet closes first: two presentations at once would lose one.
    private func watchLive(_ camera: String) {
        dismiss()
        Task { try? await Task.sleep(for: .milliseconds(450)); store.liveCamera = camera }
    }
}

/// The detection a notification spoke of: looked for, shown, and completed with its video when it arrives.
/// Nothing found: the live view, as a tap on a notification always did.
struct NotifiedEventView: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.dismiss) private var dismiss
    let request: EventRequest
    @State private var event: CamEvent?
    @State private var waiting = true

    var body: some View {
        // a ZStack, not a Group: the search belongs to the sheet, not to whichever of the two is shown
        ZStack {
            if let event {
                EventPlayer(event: event, waiting: waiting)
            } else {
                VStack(spacing: 14) {
                    SheetHeader(title: store.folderNames(request.camera).first ?? "Caméra", sub: "Recherche de l'événement…")
                    ProgressView().tint(pal.text2).padding(.top, 40)
                    Spacer()
                }
            }
        }
        .task { await search() }
    }

    private func search() async {
        let start = Date()
        // a notification can start the app: Home Assistant answers a moment later
        while store.conn != .connected && Date().timeIntervalSince(start) < 20 { try? await Task.sleep(for: .milliseconds(300)) }
        // the pictures come within seconds, a recording once it is over
        while !Task.isCancelled && Date().timeIntervalSince(start) < 90 {
            await store.loadCamEvents(force: true)
            let names = store.folderNames(request.camera)
            let mine = store.camEvents.filter { EventMatch.sameCamera(folder: $0.dir, names: names) }
            if let i = EventMatch.nearest(mine.map(\.date), to: request.sent) { event = mine[i] }
            if event?.video != nil { break }
            if event == nil && Date().timeIntervalSince(start) > 20 { break }
            try? await Task.sleep(for: .seconds(5))
        }
        guard !Task.isCancelled else { return }
        waiting = false
        if event == nil {
            let camera = request.camera, store = store
            dismiss()
            Task { try? await Task.sleep(for: .milliseconds(450)); store.liveCamera = camera }
        }
    }
}
