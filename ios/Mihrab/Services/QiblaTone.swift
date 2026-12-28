import AVFoundation
import Foundation

/// Guides to the Qibla by sound alone: pulses that quicken as the phone nears it, lower on the
/// left side and higher on the right, and a steady chord when it points there.
@MainActor
final class QiblaTone {
    private var engine: AVAudioEngine?
    private let node = AVAudioPlayerNode()
    private var left: AVAudioPCMBuffer?, right: AVAudioPCMBuffer?, chord: AVAudioPCMBuffer?
    private var loop: Task<Void, Never>?
    /// Signed degrees to turn: negative is left.
    var offset: Double?

    func start() {
        guard loop == nil else { return }
        let engine = AVAudioEngine()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
        // Heard even with the silent switch on: the user turned this guidance on to be led by it.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers, .duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        left = Self.tone([392], length: 0.09, format: format)
        right = Self.tone([659.3], length: 0.09, format: format)
        chord = Self.tone([523.3, 659.3, 784], length: 0.5, format: format)
        guard (try? engine.start()) != nil else { return }
        self.engine = engine
        node.play()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let wait = self.pulse()
                try? await Task.sleep(for: .milliseconds(wait))
            }
        }
    }

    func stop() {
        guard loop != nil else { return }
        loop?.cancel()
        loop = nil
        node.stop()
        engine?.stop()
        engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    /// Plays one pulse and returns the pause until the next, in milliseconds.
    private func pulse() -> Int {
        guard let offset, engine?.isRunning == true else { return 300 }
        let away = abs(offset)
        if away <= 3 {
            if let chord { node.scheduleBuffer(chord, at: nil, options: .interrupts) }
            return 480
        }
        if let buffer = offset < 0 ? left : right { node.scheduleBuffer(buffer, at: nil, options: .interrupts) }
        return Int(120 + min(180, away) / 180 * 1100)
    }

    private static func tone(_ notes: [Double], length: Double, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(length * format.sampleRate)
        guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let d = b.floatChannelData?[0] else { return nil }
        b.frameLength = frames
        for i in 0..<Int(frames) {
            let t = Double(i) / format.sampleRate
            // Soft edges, so pulses do not click.
            let envelope = min(1, t / 0.008) * min(1, (length - t) / 0.03)
            d[i] = Float(notes.reduce(0) { $0 + sin(2 * .pi * $1 * t) } / Double(notes.count) * 0.4 * envelope)
        }
        return b
    }
}
