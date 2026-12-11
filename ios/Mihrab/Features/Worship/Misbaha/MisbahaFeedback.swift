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
    private var clickBuffer: AVAudioPCMBuffer?
    private var chimeBuffer: AVAudioPCMBuffer?

    var hapticsOn = true
    var soundOn = false { didSet { if soundOn { prepareAudio() } } }

    private init() {
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            engine?.resetHandler = { [weak self] in Task { @MainActor in try? self?.engine?.start() } }
            try? engine?.start()
        }
        fallbackLight.prepare()
    }

    // MARK: Haptics

    func bead() {
        guard hapticsOn, Haptics.enabled else { return }
        play([event(0, intensity: 0.55, sharpness: 0.75)]) { fallbackLight.impactOccurred(intensity: 0.7) }
        if soundOn { playClick() }
    }

    func roundComplete() {
        guard hapticsOn, Haptics.enabled else { return }
        play([event(0, intensity: 1, sharpness: 0.5), event(0.09, intensity: 0.6, sharpness: 0.3)]) {
            fallbackSuccess.notificationOccurred(.success)
        }
        if soundOn { playChime() }
    }

    func goalComplete() {
        guard hapticsOn, Haptics.enabled else { return }
        play([event(0, intensity: 0.5, sharpness: 0.4), event(0.12, intensity: 0.75, sharpness: 0.5),
              event(0.24, intensity: 1, sharpness: 0.6),
              CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.35),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15)], relativeTime: 0.3, duration: 0.35)]) {
            fallbackSuccess.notificationOccurred(.success)
        }
        if soundOn { playChime() }
    }

    func undo() {
        guard hapticsOn, Haptics.enabled else { return }
        play([event(0, intensity: 0.35, sharpness: 0.2)]) { fallbackLight.impactOccurred(intensity: 0.4) }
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

    private func prepareAudio() {
        guard audio == nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        let engine = AVAudioEngine()
        let node = AVAudioPlayerNode()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        clickBuffer = Self.synthesizeClick(format: format)
        chimeBuffer = Self.synthesizeChime(format: format)
        do { try engine.start() } catch { return }
        audio = engine; player = node
    }

    private func playClick() {
        guard let player, let clickBuffer, audio?.isRunning == true else { return }
        player.scheduleBuffer(clickBuffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    private func playChime() {
        guard let player, let chimeBuffer, audio?.isRunning == true else { return }
        player.scheduleBuffer(chimeBuffer, at: nil, options: .interrupts)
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

    /// A soft two-note bell for the end of a round.
    private static func synthesizeChime(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let frames = AVAudioFrameCount(rate * 1.2)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            func bell(_ start: Double, _ f: Double) -> Double {
                let u = t - start
                guard u >= 0 else { return 0 }
                return exp(-u * 3.2) * (sin(2 * .pi * f * u) + 0.4 * sin(2 * .pi * f * 2.0 * u) + 0.18 * sin(2 * .pi * f * 3.01 * u))
            }
            data[i] = Float((bell(0, 880) * 0.18 + bell(0.14, 1318.5) * 0.14) * min(1, t * 200))
        }
        return buffer
    }
}
