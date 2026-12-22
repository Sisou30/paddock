import AVFoundation
import Observation

/// One live view's microphone: asks what the camera takes, opens a session, sends the voice.
@MainActor @Observable
final class TalkSession {
    enum Phase: Equatable { case idle, starting, talking(since: Date) }
    private(set) var status: TalkStatus?
    private(set) var phase: Phase = .idle
    private(set) var message: String?
    private(set) var denied = AVAudioApplication.shared.recordPermission == .denied

    @ObservationIgnored private var camera = ""
    @ObservationIgnored private weak var client: HAClient?
    @ObservationIgnored private var subscription: Int?
    @ObservationIgnored private var token: String?
    @ObservationIgnored private var framer: PCMFramer?
    @ObservationIgnored private let microphone = Microphone()
    /// grows at each start and stop: what an older press still receives is dropped
    @ObservationIgnored private var run = 0

    var cutsSound: Bool { status?.mode == .half && phase != .idle }

    /// What the screen says about talking; nil: nothing to say.
    func line(at now: Date) -> String? {
        if let message { return message }
        switch phase {
        case .idle: return status?.blocked == nil ? nil : "Haut-parleur ou micro de la caméra éteint"
        case .starting: return "Ouverture du micro…"
        case .talking(let since):
            let what = status?.mode == .half ? "Vous parlez" : "Conversation en cours"
            return "\(what) · \(TalkText.counter(now.timeIntervalSince(since), limit: status?.limit))"
        }
    }

    func load(_ camera: String, client: HAClient) async {
        stop()
        self.camera = camera; self.client = client
        // any other integration, an older one, or the demo home: no answer, no button
        status = TalkStatus(json: try? await client.send(["type": "eufy_home_security/talkback/status", "entity_id": camera]))
    }

    func press() {
        guard phase == .idle, status != nil, let client else { return }
        message = nil
        switch AVAudioApplication.shared.recordPermission {
        case .granted: break
        case .denied:
            denied = true; message = "Autorisez le micro dans Réglages → Paddock"
            return
        default:
            // the first press only asks: the finger has left the button by the time of the answer
            Task { denied = !(await AVAudioApplication.requestRecordPermission()) }
            return
        }
        denied = false
        run += 1
        let mine = run
        phase = .starting
        Task {
            do {
                let id = try await client.subscribe(["type": "eufy_home_security/talkback/start", "entity_id": camera, "sample_rate": Microphone.sampleRate]) { [weak self] json in
                    self?.received(TalkEvent(json: json), run: mine)
                }
                // released while Home Assistant was answering
                if mine == run { subscription = id } else { await client.unsubscribe(id) }
            } catch {
                if mine == run { end(TalkText.stopped(error.localizedDescription)) }
            }
        }
    }

    /// Hold-to-talk ends when the finger lifts; a conversation goes on.
    func release() { if status?.mode == .half { stop() } }

    func stop() { end(nil) }

    private func end(_ why: String?) {
        run += 1
        microphone.stop()
        token = nil; framer = nil; phase = .idle
        if let why { message = why }
        if let id = subscription, let client { Task { await client.unsubscribe(id) } }
        subscription = nil
    }

    private func received(_ event: TalkEvent?, run mine: Int) {
        guard mine == run else { return }
        switch event {
        case .ready(let token, let samples):
            self.token = token
            framer = PCMFramer(samplesPerFrame: samples)
            do {
                try microphone.start { [weak self] pcm in
                    DispatchQueue.main.async { self?.send(pcm, run: mine) }
                }
                phase = .talking(since: .now)
            } catch {
                end("Le micro de l'iPhone n'a pas pu démarrer")
            }
        case .stopped(let error): end(error.map(TalkText.stopped))
        case nil: break
        }
    }

    private func send(_ pcm: [Int16], run mine: Int) {
        guard mine == run, let token, let client else { return }
        for frame in framer?.push(pcm) ?? [] {
            Task {
                do {
                    try await client.send(["type": "eufy_home_security/talkback/audio", "entity_id": camera, "token": token, "pcm": frame.base64EncodedString()], timeout: 5)
                } catch {
                    if mine == run { end("La liaison avec la caméra s'est coupée") }
                }
            }
        }
    }
}
