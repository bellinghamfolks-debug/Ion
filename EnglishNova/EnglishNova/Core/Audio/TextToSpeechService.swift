import AVFoundation
import Combine

@MainActor
final class TextToSpeechService: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    @Published private(set) var isSpeaking = false
    /// True while the current sentence is played by a natural server voice.
    @Published private(set) var isNaturalVoice = false
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var request = UUID()
    /// How long to wait for a natural clip that is not on the device yet.
    private let naturalWait: UInt64 = 2_500_000_000

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, language: String = "en-US", rate: Float = 0.45) {
        speakInternal(text, language: language, rate: rate)
    }

    func speak(_ text: String, accent: AccentVariant, rate: Float = 0.45) {
        speakInternal(text, language: accent.localeIdentifier, rate: rate)
    }

    private func speakInternal(_ text: String, language: String, rate: Float) {
        stop()
        let current = UUID()
        request = current
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard NaturalVoicePreferences.isEnabled, language.lowercased().hasPrefix("en"), !trimmed.isEmpty,
              trimmed.count <= 600 else {
            speakWithSystemVoice(text, language: language, rate: rate)
            return
        }
        let voice = NaturalVoicePreferences.voice(for: language)
        let style = NaturalVoicePreferences.style(for: trimmed, rate: rate)
        isSpeaking = true
        Task { [weak self] in
            guard let self else { return }
            let store = NaturalVoiceStore.shared
            var file = await store.localFile(text: trimmed, voice: voice, style: style)
            if file == nil {
                let download = Task { await store.clip(text: trimmed, voice: voice, style: style) }
                let timeout = Task { try? await Task.sleep(nanoseconds: self.naturalWait) }
                file = await withTaskGroup(of: URL?.self) { group in
                    group.addTask { await download.value }
                    group.addTask { await timeout.value; return nil }
                    let first = await group.next() ?? nil
                    group.cancelAll()
                    return first
                }
            }
            guard self.request == current else { return }
            if let file, self.playNatural(file) { return }
            self.speakWithSystemVoice(text, language: language, rate: rate)
        }
    }

    private func playNatural(_ file: URL) -> Bool {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true, options: [])
        guard let player = try? AVAudioPlayer(contentsOf: file) else { return false }
        player.delegate = self
        player.prepareToPlay()
        guard player.play() else { return false }
        self.player = player
        isNaturalVoice = true
        isSpeaking = true
        return true
    }

    /// Downloads the natural voice for these sentences ahead of time.
    func prefetch(_ texts: [String], language: String = "en-US") {
        guard NaturalVoicePreferences.isEnabled else { return }
        let voice = NaturalVoicePreferences.voice(for: language)
        let items = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count <= 600 }
            .map { (text: $0, style: NaturalVoicePreferences.style(for: $0, rate: 0.45)) }
        Task.detached(priority: .utility) { await NaturalVoiceStore.shared.prefetch(items, voice: voice) }
    }

    private func speakWithSystemVoice(_ text: String, language: String, rate: Float) {
        isNaturalVoice = false
        // Re-establish a playback-capable session before every utterance. The
        // mic flow (SpeechService) reconfigures the shared AVAudioSession for
        // recording and then deactivates it; without restoring a playback
        // category here the synthesizer stays muted after the first mic use.
        // .duckOthers lets us speak over other audio; .spokenAudio is tuned for
        // voice and routes correctly to the speaker, receiver, or headphones.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true, options: [])
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.preferredVoice(for: language)
        utterance.rate = min(max(rate, 0.25), 0.58)
        utterance.pitchMultiplier = 1.0
        utterance.postUtteranceDelay = 0.1
        synthesizer.speak(utterance)
    }

    // MARK: - Natural voices

    /// A voice the learner can pick, with its download quality.
    struct VoiceOption: Identifiable, Hashable {
        let id: String
        let name: String
        let language: String
        let quality: AVSpeechSynthesisVoiceQuality

        var qualityRank: Int {
            switch quality {
            case .premium: return 3
            case .enhanced: return 2
            default: return 1
            }
        }
    }

    nonisolated static func preferenceKey(for language: String) -> String { "tts.voice.\(language)" }

    /// English voices for a locale, best quality first. Novelty and Personal
    /// Voices are excluded: they are hard to understand for learners.
    nonisolated static func voices(for language: String) -> [VoiceOption] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == language }
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .map { VoiceOption(id: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality) }
            .sorted { lhs, rhs in
                lhs.qualityRank != rhs.qualityRank ? lhs.qualityRank > rhs.qualityRank : lhs.name < rhs.name
            }
    }

    /// The learner's chosen voice, otherwise the most natural installed one.
    nonisolated static func preferredVoice(for language: String) -> AVSpeechSynthesisVoice? {
        if let identifier = UserDefaults.standard.string(forKey: preferenceKey(for: language)),
           let chosen = AVSpeechSynthesisVoice(identifier: identifier) {
            return chosen
        }
        if let best = voices(for: language).first, let voice = AVSpeechSynthesisVoice(identifier: best.id) {
            return voice
        }
        return AVSpeechSynthesisVoice(language: language)
    }

    /// True when only the basic compact voice is installed for the locale.
    nonisolated static func hasOnlyBasicVoices(for language: String) -> Bool {
        !voices(for: language).contains { $0.qualityRank > 1 }
    }

    func choose(_ option: VoiceOption?, for language: String) {
        if let option {
            UserDefaults.standard.set(option.id, forKey: Self.preferenceKey(for: language))
        } else {
            UserDefaults.standard.removeObject(forKey: Self.preferenceKey(for: language))
        }
        objectWillChange.send()
    }

    func stop() {
        request = UUID()
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        player?.stop()
        player = nil
        isNaturalVoice = false
        isSpeaking = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.player === player {
                self.isSpeaking = false
                self.isNaturalVoice = false
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = true }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
}
