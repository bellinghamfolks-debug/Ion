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

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, language: String = "en-US", rate: Float = 0.45) {
        speakInternal(text, language: language, rate: rate)
    }

    func prefetch(_ texts: [String], accent: AccentVariant, rate: Float = 0.45) {
        prefetch(texts, language: accent.localeIdentifier, rate: rate)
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
            let file = await NaturalVoiceStore.shared.clipForPlayback(text: trimmed, voice: voice, style: style)
            guard self.request == current else { return }
            if let file, self.playNatural(file) { return }
            self.speakWithSystemVoice(text, language: language, rate: rate)
        }
    }

    private func playNatural(_ clip: NaturalClip) -> Bool {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true, options: [])
        guard let player = try? AVAudioPlayer(contentsOf: clip.file) else { return false }
        player.delegate = self
        player.enableRate = true
        player.rate = clip.speed
        player.prepareToPlay()
        guard player.play() else { return false }
        self.player = player
        isNaturalVoice = true
        isSpeaking = true
        return true
    }

    /// Downloads the natural voice for these sentences ahead of time.
    /// `rate` must be the rate the sentences will be played at: slow playback uses a different recording.
    func prefetch(_ texts: [String], language: String = "en-US", rate: Float = 0.45) {
        guard NaturalVoicePreferences.isEnabled, language.lowercased().hasPrefix("en") else { return }
        let voice = NaturalVoicePreferences.voice(for: language)
        var seen = Set<String>()
        let items = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count <= 600 && seen.insert($0).inserted }
            .map { (text: $0, style: NaturalVoicePreferences.style(for: $0, rate: rate)) }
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
        var gender: AVSpeechSynthesisVoiceGender = .unspecified

        var qualityRank: Int {
            switch quality {
            case .premium: return 3
            case .enhanced: return 2
            default: return 1
            }
        }
    }

    nonisolated static func preferenceKey(for language: String) -> String { "tts.voice.\(language)" }

    /// English voices for a locale, best quality first.
    nonisolated static func voices(for language: String) -> [VoiceOption] {
        InstalledVoices.shared.all
            .filter { $0.language == language }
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

    /// The phone's voice that stands in for a speaker when no recording can be had: a man stays a man, a woman a woman,
    /// and two speakers in one conversation get two voices when the phone has them.
    nonisolated static func stand(in options: [VoiceOption], for serverVoice: String) -> VoiceOption? {
        let women = ["us-female", "uk-female", "young-female", "au-female", "sc-female"]
        let men = ["us-male", "uk-male", "young-male", "narrator", "au-male", "in-male"]
        let speakers = men.contains(serverVoice) ? men : women
        let locale = NaturalVoicePreferences.locale(forVoice: serverVoice)
        let gender: AVSpeechSynthesisVoiceGender = men.contains(serverVoice) ? .male : .female
        let same = options.filter { $0.gender == gender && $0.language.hasPrefix("en") }
        // A clear voice in another accent is better than a robotic one in the right accent.
        let best = same.map(\.qualityRank).max() ?? 0
        let clear = same.filter { $0.qualityRank == best || ($0.qualityRank > 1 && best > 1) }.sorted { ($0.qualityRank, $1.id) > ($1.qualityRank, $0.id) }
        let local = clear.filter { $0.language == locale }
        let choices = local.isEmpty ? clear : local
        guard !choices.isEmpty else { return nil }
        // Speakers who share an accent take different voices.
        let rivals = local.isEmpty ? speakers : speakers.filter { NaturalVoicePreferences.locale(forVoice: $0) == locale }
        return choices[(rivals.firstIndex(of: serverVoice) ?? 0) % choices.count]
    }

    nonisolated static func phoneVoice(forServerVoice voice: String) -> AVSpeechSynthesisVoice? {
        let locale = NaturalVoicePreferences.locale(forVoice: voice)
        // The learner's own voice follows their choice in Settings.
        if voice != NaturalVoicePreferences.voice(for: locale), voice != "arabic-guide",
           let option = stand(in: InstalledVoices.shared.all, for: voice), let found = AVSpeechSynthesisVoice(identifier: option.id) { return found }
        return preferredVoice(for: locale)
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

/// The phone's voices, read once: asking iOS for the list takes long enough to stop the screen for a moment.
/// Novelty and Personal Voices are excluded: they are hard to understand for learners.
final class InstalledVoices: @unchecked Sendable {
    static let shared = InstalledVoices()
    private let lock = NSLock()
    private var saved: [TextToSpeechService.VoiceOption]?

    private init() {
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            self.saved = nil
            self.lock.unlock()
        }
    }

    var all: [TextToSpeechService.VoiceOption] {
        lock.lock()
        defer { lock.unlock() }
        if let saved { return saved }
        let list = AVSpeechSynthesisVoice.speechVoices()
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .map { TextToSpeechService.VoiceOption(id: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality, gender: $0.gender) }
        // An empty list right after the phone starts is not kept.
        if !list.isEmpty { saved = list }
        return list
    }
}
