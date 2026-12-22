import Foundation

/// Talking through a camera or a doorbell (Anker eufy Home Security, `eufy_home_security/talkback/…`).

/// What the integration says about one camera; nil: no button.
struct TalkStatus: Equatable {
    /// half: held while talking, the camera's sound cut; full: on and off, both ways at once
    enum Mode: String { case half, full }
    let mode: Mode
    let limit: TimeInterval?
    /// the device's switch that keeps talk from working, if one is off
    let blocked: String?
}

extension TalkStatus {
    init?(json: Any?) {
        guard let d = json as? [String: Any], d["available"] as? Bool == true,
              let mode = (d["mode"] as? String).flatMap(Mode.init(rawValue:)) else { return nil }
        self.init(mode: mode, limit: (d["talk_limit"] as? NSNumber)?.doubleValue, blocked: d["blocked"] as? String)
    }
}

/// An event of a running session.
enum TalkEvent: Equatable {
    case ready(token: String, frameSamples: Int)
    case stopped(error: String?)

    init?(json: [String: Any]) {
        switch json["state"] as? String {
        case "ready":
            guard let token = json["token"] as? String, let n = json["frame_samples"] as? Int, n > 0 else { return nil }
            self = .ready(token: token, frameSamples: n)
        case "stopped": self = .stopped(error: json["error"] as? String)
        default: return nil
        }
    }
}

/// Cuts the microphone's samples into frames of the size the camera asks for (16-bit, little-endian).
struct PCMFramer {
    let samplesPerFrame: Int
    private var waiting: [Int16] = []

    init(samplesPerFrame: Int) { self.samplesPerFrame = samplesPerFrame }

    mutating func push(_ samples: [Int16]) -> [Data] {
        waiting += samples
        var frames: [Data] = []
        while waiting.count >= samplesPerFrame {
            frames.append(waiting.prefix(samplesPerFrame).map(\.littleEndian).withUnsafeBufferPointer { Data(buffer: $0) })
            waiting.removeFirst(samplesPerFrame)
        }
        return frames
    }
}

/// The integration's messages are in English; the app says them in its own words.
enum TalkText {
    static func stopped(_ error: String) -> String {
        if error.contains("limit") { return "Limite de durée atteinte : appuyez de nouveau" }
        if error.contains("Someone") || error.contains("in use") { return "La caméra est déjà utilisée pour parler" }
        return "La conversation avec la caméra s'est arrêtée"
    }

    static func counter(_ elapsed: TimeInterval, limit: TimeInterval?) -> String {
        func clock(_ t: TimeInterval) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
        return limit.map { "\(clock(elapsed)) / \(clock($0))" } ?? clock(elapsed)
    }
}
