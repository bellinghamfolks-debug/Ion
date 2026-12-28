import Foundation
import CoreHaptics
import AVFoundation
import UIKit

/// The misbaha's touch and sound: Core Haptics for a crisp bead click, a fuller pulse at the end
/// of a round and a rising triple pulse when a target or sequence is complete; and an optional
/// click synthesized in code (two short resonant knocks, like beads meeting), played through
/// the ambient session so it follows the silent switch and mixes with other audio.
@MainActor
final class MisbahaFeedback {
    static let shared = MisbahaFeedback()

    private var engine: CHHapticEngine?
    private let fallbackLight = UIImpactFeedbackGenerator(style: .rigid)
    private let fallbackSuccess = UINotificationFeedbackGenerator()
    private var audio: AVAudioEngine?
    private var player: AVAudioPlayerNode?

    var hapticsOn = true
    /// The misbaha's own sound switch (the misbaha's settings).
    var soundOn = true { didSet { if soundOn { prepareAudio() } } }
    /// Sounds elsewhere in the app (adhkar counters, the Qibla, logging a prayer): Settings › Sounds.
    static var appSoundsEnabled: Bool { UserDefaults.standard.object(forKey: "sounds.enabled") as? Bool ?? true }

    private init() {
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            engine?.resetHandler = { [weak self] in Task { @MainActor in try? self?.engine?.start() } }
            try? engine?.start()
        }
        fallbackLight.prepare()
        soundOn = UserDefaults.standard.object(forKey: "misbaha.sound") as? Bool ?? true
    }

    private var hapticsAllowed: Bool { hapticsOn && Haptics.enabled }

    // MARK: Misbaha

    func bead() {
        if hapticsAllowed { play([event(0, intensity: 0.55, sharpness: 0.75)]) { fallbackLight.impactOccurred(intensity: 0.7) } }
        if soundOn { playSound(.click) }
    }

    func roundComplete() {
        if hapticsAllowed {
            play([event(0, intensity: 1, sharpness: 0.5), event(0.09, intensity: 0.6, sharpness: 0.3)]) {
                fallbackSuccess.notificationOccurred(.success)
            }
        }
        if soundOn { playSound(.chime) }
    }

    func goalComplete() {
        if hapticsAllowed {
            play([event(0, intensity: 0.5, sharpness: 0.4), event(0.12, intensity: 0.75, sharpness: 0.5),
                  event(0.24, intensity: 1, sharpness: 0.6),
                  CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.35),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15)], relativeTime: 0.3, duration: 0.35)]) {
                fallbackSuccess.notificationOccurred(.success)
            }
        }
        if soundOn { playSound(.goal) }
    }

    func undo() {
        if hapticsAllowed { play([event(0, intensity: 0.35, sharpness: 0.2)]) { fallbackLight.impactOccurred(intensity: 0.4) } }
        if soundOn { playSound(.soft) }
    }

    func resetDone() {
        if hapticsAllowed { play([event(0, intensity: 0.5, sharpness: 0.2)]) { fallbackLight.impactOccurred(intensity: 0.5) } }
        if soundOn { playSound(.soft) }
    }

    // MARK: Elsewhere in the app

    /// One repetition of a dhikr counted.
    func tick() {
        if Haptics.enabled { fallbackLight.impactOccurred(intensity: 0.6) }
        if Self.appSoundsEnabled { playSound(.click) }
    }

    /// A dhikr's repetitions finished, a prayer logged, a page or khatma marked.
    func done() {
        if Haptics.enabled { fallbackSuccess.notificationOccurred(.success) }
        if Self.appSoundsEnabled { playSound(.chime) }
    }

    /// The phone points at the Qibla.
    func aligned() {
        if hapticsAllowed {
            play([event(0, intensity: 1, sharpness: 0.5), event(0.09, intensity: 0.6, sharpness: 0.3)]) {
                fallbackSuccess.notificationOccurred(.success)
            }
        }
        if Self.appSoundsEnabled { playSound(.goal) }
    }

    private func event(_ t: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)], relativeTime: t)
    }

    private func play(_ events: [CHHapticEvent], fallback: () -> Void) {
        guard let engine else { fallback(); return }
        do {
            try engine.start()
            let player = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch { fallback() }
    }

    // MARK: Sound

    private enum Sound { case click, chime, goal, soft }
    private var buffers: [Sound: AVAudioPCMBuffer] = [:]

    private func prepareAudio() {
        if audio == nil {
            Self.useAmbientSession()
            let engine = AVAudioEngine()
            let node = AVAudioPlayerNode()
            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            buffers[.click] = Self.synthesizeClick(format: format)
            buffers[.chime] = Self.synthesizeChime(format: format, notes: [(0, 880), (0.14, 1318.5)])
            buffers[.goal] = Self.synthesizeChime(format: format, notes: [(0, 784), (0.13, 987.8), (0.26, 1318.5)])
            buffers[.soft] = Self.synthesizeChime(format: format, notes: [(0, 523.3)], length: 0.35, gain: 0.6)
            audio = engine; player = node
        }
        // The engine stops when another app or the adhan takes the audio session; start it again.
        if let audio, !audio.isRunning {
            Self.useAmbientSession()
            try? audio.start()
        }
    }

    /// Ambient mixes with other audio and follows the ring/silent switch, like system sounds.
    /// While the app plays the adhan or a recitation (the playback session), that session stays.
    private static func useAmbientSession() {
        let session = AVAudioSession.sharedInstance()
        // Neither while listening through the microphone: changing the session would cut it off.
        guard session.category != .playback, session.category != .playAndRecord else { return }
        try? session.setCategory(.ambient, options: [.mixWithOthers])
    }

    private func playSound(_ sound: Sound) {
        prepareAudio()
        guard let player, let buffer = buffers[sound], audio?.isRunning == true else { return }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    /// Two short resonant knocks a few milliseconds apart: wood or stone beads meeting.
    private static func synthesizeClick(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let frames = AVAudioFrameCount(rate * 0.07)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var seed: UInt32 = 12345
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            func knock(_ start: Double, _ freq: Double, _ amp: Double) -> Double {
                let u = t - start
                guard u >= 0 else { return 0 }
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = Double(seed % 2000) / 1000 - 1
                let body = sin(2 * .pi * freq * u) * 0.7 + sin(2 * .pi * freq * 2.71 * u) * 0.3
                return amp * exp(-u * 95) * (body * 0.8 + noise * exp(-u * 400) * 0.5)
            }
            data[i] = Float((knock(0, 2350, 0.42) + knock(0.012, 1780, 0.28)) * 0.9)
        }
        return buffer
    }

    /// Soft bell notes (start time, frequency) for the end of a round, a goal or a gentle cue.
    private static func synthesizeChime(format: AVAudioFormat, notes: [(Double, Double)], length: Double = 1.2,
                                        gain: Double = 1) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let frames = AVAudioFrameCount(rate * (length + (notes.last?.0 ?? 0)))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            func bell(_ start: Double, _ f: Double) -> Double {
                let u = t - start
                guard u >= 0 else { return 0 }
                return exp(-u * 3.2) * (sin(2 * .pi * f * u) + 0.4 * sin(2 * .pi * f * 2.0 * u) + 0.18 * sin(2 * .pi * f * 3.01 * u))
            }
            var v = 0.0
            for (k, n) in notes.enumerated() { v += bell(n.0, n.1) * (k == 0 ? 0.18 : 0.14) }
            data[i] = Float(v * gain * min(1, t * 200))
        }
        return buffer
    }
}
