import AVFoundation

/// The iPhone's microphone as 16 kHz mono 16-bit samples, with the system's echo cancellation.
final class Microphone {
    static let sampleRate = 16_000
    private let engine = AVAudioEngine()
    private(set) var running = false

    enum Failure: Error { case noInput }

    /// `onSamples` is called on the audio thread.
    func start(onSamples: @escaping @Sendable ([Int16]) -> Void) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
        do {
            let input = engine.inputNode
            try input.setVoiceProcessingEnabled(true)
            let from = input.outputFormat(forBus: 0)
            guard from.sampleRate > 0,
                  let to = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(Self.sampleRate), channels: 1, interleaved: true),
                  let converter = AVAudioConverter(from: from, to: to) else { throw Failure.noInput }
            input.installTap(onBus: 0, bufferSize: 1024, format: from) { buffer, _ in
                let capacity = AVAudioFrameCount(Double(buffer.frameLength) * to.sampleRate / from.sampleRate) + 32
                guard let out = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: capacity) else { return }
                var given = false
                converter.convert(to: out, error: nil) { _, status in
                    status.pointee = given ? .noDataNow : .haveData
                    if given { return nil }
                    given = true
                    return buffer
                }
                if let p = out.int16ChannelData { onSamples(Array(UnsafeBufferPointer(start: p[0], count: Int(out.frameLength)))) }
            }
            engine.prepare()
            try engine.start()
            running = true
        } catch {
            restore()
            throw error
        }
    }

    func stop() {
        guard running else { return }
        running = false
        restore()
    }

    private func restore() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
    }
}
