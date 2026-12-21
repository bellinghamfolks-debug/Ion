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
    private var synthesizer = AVSpeechSynthesizer()
    private var holdsAudio = false
    private var finishLine: CheckedContinuation<Void, Never>?
    private var run = UUID()

    override init() {
        super.init()
        synthesizer.delegate = self
        AudioCenter.shared.onInterruption { [weak self] in
            guard let self, self.isPlaying else { return }
            self.holdsAudio = false
            self.pause()
        }
        AudioCenter.shared.onReset { [weak self] in
            guard let self else { return }
            self.holdsAudio = false
            self.synthesizer.delegate = nil
            self.synthesizer = AVSpeechSynthesizer()
            self.synthesizer.delegate = self
            self.resumeLine()
        }
    }

    private func holdAudio() -> Bool {
        if !holdsAudio { holdsAudio = AudioCenter.shared.begin(.playback) }
        return holdsAudio
    }

    private func releaseAudio() {
        guard holdsAudio else { return }
        holdsAudio = false
        AudioCenter.shared.end()
    }

    /// Plays all lines from `start`; returns when finished or stopped.
    func play(_ lines: [Line], from start: Int = 0) async {
        stop()
        let token = UUID()
        run = token
        self.lines = lines
        isPlaying = true
        for index in lines.indices where index >= start {
            guard run == token else { return }
            current = index
            // Fetch the next line while this one plays.
            if index + 1 < lines.count {
                let next = lines[index + 1]
                Task.detached(priority: .utility) {
                    _ = await NaturalVoiceStore.shared.clip(text: next.text, voice: next.voice, style: next.style)
                }
            }
            await speak(lines[index])
            while isPaused && run == token { try? await Task.sleep(nanoseconds: 200_000_000) }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        if run == token {
            isPlaying = false
            current = nil
            releaseAudio()
        }
    }

    /// Plays one line and waits for it to end.
    func say(_ text: String, voice: String = "us-female", style: String = "normal") async {
        await speak(Line(speaker: "", voice: voice, style: style, text: text))
        if !isPlaying { releaseAudio() }
    }

    func pause() {
        guard isPlaying else { return }
        isPaused = true
        player?.pause()
        synthesizer.pauseSpeaking(at: .word)
        releaseAudio()  // the learner's own audio may play while paused
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        _ = holdAudio()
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
        releaseAudio()
    }

    private func speak(_ line: Line) async {
        let file: URL?
        if NaturalVoicePreferences.isEnabled {
            file = await NaturalVoiceStore.shared.clip(text: line.text, voice: line.voice, style: line.style)
        } else {
            file = nil
        }
        guard holdAudio() else { return }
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
