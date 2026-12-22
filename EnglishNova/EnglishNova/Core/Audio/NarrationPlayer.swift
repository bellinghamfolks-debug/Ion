import AVFoundation
import Combine
import Foundation

/// Plays spoken lines one after another, each with its own natural voice
/// (stories, the daily episode, audio games). Falls back to the device voice
/// when a natural clip is not available.
@MainActor
final class NarrationPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    struct Line: Equatable, Identifiable {
        let id = UUID()
        let speaker: String
        let voice: String
        let style: String
        let text: String
    }

    @Published private(set) var current: Int?
    @Published private(set) var isPlaying = false
    @Published private(set) var isPaused = false

    private var lines: [Line] = []
    private var player: AVAudioPlayer?
    private let synthesizer = AVSpeechSynthesizer()
    private var finishLine: CheckedContinuation<Void, Never>?
    private var run = UUID()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Plays all lines from `start`; returns when finished or stopped.
    func play(_ lines: [Line], from start: Int = 0) async {
        stop()
        let token = UUID()
        run = token
        self.lines = lines
        isPlaying = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        for index in lines.indices where index >= start {
            guard run == token else { return }
            current = index
            // Fetch the next few lines while this one plays (each takes seconds to make the first time).
            if NaturalVoicePreferences.isEnabled {
                let upcoming = Array(lines[(index + 1)..<min(index + 4, lines.count)])
                Task.detached(priority: .utility) {
                    for next in upcoming {
                        _ = await NaturalVoiceStore.shared.clip(text: next.text, voice: next.voice, style: next.style)
                    }
                }
            }
            await speak(lines[index])
            while isPaused && run == token { try? await Task.sleep(nanoseconds: 200_000_000) }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        if run == token {
            isPlaying = false
            current = nil
        }
    }

    /// Plays one line and waits for it to end.
    func say(_ text: String, voice: String = "us-female", style: String = "normal") async {
        await speak(Line(speaker: "", voice: voice, style: style, text: text))
    }

    func pause() {
        guard isPlaying else { return }
        isPaused = true
        player?.pause()
        synthesizer.pauseSpeaking(at: .word)
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        player?.play()
        synthesizer.continueSpeaking()
    }

    func stop() {
        run = UUID()
        isPaused = false
        player?.stop()
        player = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        isPlaying = false
        current = nil
        resumeLine()
    }

    private func speak(_ line: Line) async {
        var file: URL?
        if NaturalVoicePreferences.isEnabled {
            // Waits long enough for a new clip to be made; the phone's voice is only a last resort.
            file = await NaturalVoiceStore.shared.clipForPlayback(text: line.text, voice: line.voice, style: line.style)
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            finishLine = continuation
            if let file, let audio = try? AVAudioPlayer(contentsOf: file) {
                audio.delegate = self
                player = audio
                if !audio.play() { resumeLine() }
            } else {
                let utterance = AVSpeechUtterance(string: line.text)
                let language = line.voice.hasPrefix("uk") ? "en-GB" : (line.voice == "arabic-guide" ? "ar-SA" : "en-US")
                utterance.voice = TextToSpeechService.preferredVoice(for: language)
                utterance.rate = line.style == "slow" ? 0.38 : 0.47
                synthesizer.speak(utterance)
            }
        }
    }

    private func resumeLine() {
        let continuation = finishLine
        finishLine = nil
        continuation?.resume()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.resumeLine() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.resumeLine() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.resumeLine() }
    }
}
