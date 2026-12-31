import AVFoundation
import Combine
import Foundation
import MediaPlayer

/// Plays long listening (episodes, books, whole audio lessons) with the phone locked, controlled from the lock
/// screen and from earphone buttons:
/// - one press: pause or go on;
/// - next: the following sentence;
/// - previous: repeats the sentence; again within four seconds repeats it slowly; again goes one sentence back.
@MainActor
final class LongPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    static let shared = LongPlayer()

    struct Step: Identifiable, Equatable {
        enum Kind: Equatable {
            case say(text: String, voice: String, style: String)
            /// Time for the learner to repeat or answer.
            case wait(Double)
            /// Hands-free: listens for this answer, then says whether it was right.
            case answer(expected: String)
        }
        let id = UUID()
        let kind: Kind
        /// The line of the piece this step belongs to (for highlighting and bookmarks).
        let line: Int
    }

    enum Noise: String, CaseIterable, Identifiable {
        case off, room, street, people
        var id: String { rawValue }
        var title: String {
            switch self {
            case .off: return LE("بلا ضجيج", "No noise")
            case .room: return LE("غرفة فيها مكيّف", "Room with a fan")
            case .street: return LE("شارع", "Street")
            case .people: return LE("ناس يتحدثون حولك", "People talking around you")
            }
        }
    }

    @Published private(set) var index: Int?
    @Published private(set) var isPlaying = false
    @Published private(set) var isPaused = false
    @Published private(set) var title = ""
    /// Identifies what is loaded, so a screen knows whether the player is playing *its* piece.
    @Published private(set) var sourceID = ""
    @Published private(set) var lastAnswer: (right: Bool, heard: String)?
    @Published var rate: Float = 1 { didSet { clip?.rate = rate * clipSpeed; UserDefaults.standard.set(rate, forKey: "long.rate"); updateNowPlaying() } }
    @Published var noise: Noise = .off { didSet { if isPlaying { startBackground() } } }

    private(set) var steps: [Step] = []
    var currentLine: Int? { index.flatMap { steps.indices.contains($0) ? steps[$0].line : nil } }
    /// Called when everything was heard to the end.
    var onFinish: (() -> Void)?

    /// True while the phone's own voice reads, because no recording could be had.
    @Published private(set) var usesPhoneVoice = false

    private var clip: AVAudioPlayer?
    private var clipSpeed: Float = 1
    private var background: [AVAudioPlayer] = []
    private let synthesizer = AVSpeechSynthesizer()
    private let ears = VoiceAnswer()
    private var continuation: CheckedContinuation<Void, Never>?
    private var run = UUID()
    private var next: Int?
    private var slowOnce = false
    private var lastRepeat = Date.distantPast
    private var repeats = 0
    private var holdsAudio = false
    private var usesMicrophone = false
    private var commandsReady = false
    private var interruption: UUID?
    private var sleepTimer: Task<Void, Never>?
    @Published private(set) var sleepAt: Date?

    private override init() {
        super.init()
        synthesizer.delegate = self
        let saved = UserDefaults.standard.float(forKey: "long.rate")
        if saved >= 0.5, saved <= 1.5 { rate = saved }
    }

    // MARK: - Control

    func play(_ steps: [Step], title: String, sourceID: String, fromLine line: Int = 0) {
        stop()
        guard !steps.isEmpty else { return }
        self.steps = steps
        self.title = title
        self.sourceID = sourceID
        usesMicrophone = steps.contains { if case .answer = $0.kind { return true } else { return false } }
        lastAnswer = nil
        usesPhoneVoice = false
        guard takeAudio() else { return }
        isPlaying = true
        isPaused = false
        prepareCommands()
        startBackground()
        let token = UUID()
        run = token
        let start = steps.firstIndex { $0.line >= line } ?? 0
        Task { await loop(from: start, token: token) }
    }

    func toggle() { isPaused ? resume() : pause() }

    func pause() {
        guard isPlaying, !isPaused else { return }
        isPaused = true
        clip?.pause()
        if synthesizer.isSpeaking { synthesizer.pauseSpeaking(at: .word) }
        background.forEach { $0.pause() }
        updateNowPlaying()
    }

    func resume() {
        guard isPlaying, isPaused else { return }
        guard holdsAudio || takeAudio() else { return }
        isPaused = false
        clip?.play()
        synthesizer.continueSpeaking()
        background.forEach { $0.play() }
        updateNowPlaying()
    }

    func stop() {
        run = UUID()
        clip?.stop()
        clip = nil
        ears.cancel()
        background.forEach { $0.stop() }
        background = []
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        finishStep()
        isPlaying = false
        isPaused = false
        index = nil
        next = nil
        sleepTimer?.cancel()
        sleepAt = nil
        releaseAudio()
        if commandsReady { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
    }

    func nextLine() {
        guard let line = currentLine else { return }
        jump(to: steps.firstIndex { $0.line > line } ?? steps.count)
    }

    func jump(toLine line: Int) { if let target = steps.firstIndex(where: { $0.line >= line }) { jump(to: target) } }

    /// See the type's description: repeat, repeat slowly, then go back.
    func repeatLine() {
        guard let line = currentLine else { return }
        let again = Date().timeIntervalSince(lastRepeat) < 4
        repeats = again ? repeats + 1 : 0
        lastRepeat = Date()
        slowOnce = repeats == 1
        let target = repeats >= 2 ? max(steps.first?.line ?? 0, line - 1) : line
        jump(to: steps.firstIndex { $0.line == target } ?? 0)
    }

    func sleep(after minutes: Int?) {
        sleepTimer?.cancel()
        sleepAt = nil
        guard let minutes else { return }
        sleepAt = Date().addingTimeInterval(Double(minutes) * 60)
        sleepTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(minutes) * 60_000_000_000)
            guard !Task.isCancelled else { return }
            self?.pause()
            self?.sleepAt = nil
        }
    }

    private func jump(to target: Int) {
        next = target
        if isPaused { resume() }
        clip?.stop()
        ears.cancel()
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        finishStep()
    }

    // MARK: - Playing

    private func loop(from start: Int, token: UUID) async {
        var position = start
        while run == token, position < steps.count {
            index = position
            updateNowPlaying()
            fetchAhead(of: position)
            await perform(steps[position])
            while isPaused, run == token, next == nil { try? await Task.sleep(nanoseconds: 150_000_000) }
            guard run == token else { return }
            if let target = next {
                next = nil
                position = target
            } else {
                position += 1
                slowOnce = false
                await rest(0.25)
            }
        }
        guard run == token else { return }
        let finished = onFinish
        stop()
        finished?()
    }

    private func perform(_ step: Step) async {
        switch step.kind {
        case .say(let text, let voice, let style):
            await speak(text, voice: voice, style: style)
        case .wait(let seconds):
            await rest(seconds)
        case .answer(let expected):
            FeedbackSoundEngine.shared.play(.recordingStart)
            let heard = await ears.hear(expected: expected, seconds: min(12, 4 + Double(expected.count) * 0.12))
            guard next == nil, isPlaying else { return }
            let right = StringSimilarity.score(expected, heard) >= 0.75
            lastAnswer = (right, heard)
            FeedbackSoundEngine.shared.play(right ? .correct : .incorrect)
            await rest(0.5)
        }
    }

    private func rest(_ seconds: Double) async {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end, next == nil, isPlaying { try? await Task.sleep(nanoseconds: 50_000_000) }
    }

    private func speak(_ text: String, voice: String, style: String) async {
        var file: NaturalClip?
        if NaturalVoicePreferences.isEnabled {
            file = await NaturalVoiceStore.shared.clipForPlayback(text: text, voice: voice, style: style)
        }
        guard next == nil, isPlaying else { return }
        let speed = slowOnce ? min(rate, 0.75) : rate
        await withCheckedContinuation { (waiting: CheckedContinuation<Void, Never>) in
            continuation = waiting
            if let file, let audio = try? AVAudioPlayer(contentsOf: file.file) {
                usesPhoneVoice = false
                clipSpeed = file.speed
                audio.delegate = self
                audio.enableRate = true
                audio.rate = speed * file.speed
                clip = audio
                if isPaused { audio.prepareToPlay() } else if !audio.play() { finishStep() }
            } else {
                clip = nil
                if NaturalVoicePreferences.isEnabled { usesPhoneVoice = true }
                let utterance = AVSpeechUtterance(string: text)
                utterance.voice = TextToSpeechService.phoneVoice(forServerVoice: voice)
                utterance.rate = min(0.6, max(0.3, (style == "slow" ? 0.38 : 0.47) * speed))
                synthesizer.speak(utterance)
                if isPaused { synthesizer.pauseSpeaking(at: .immediate) }
            }
        }
    }

    private func finishStep() {
        let waiting = continuation
        continuation = nil
        waiting?.resume()
    }

    private func fetchAhead(of position: Int) {
        guard NaturalVoicePreferences.isEnabled else { return }
        let ahead = steps[min(position + 1, steps.count)..<min(position + 6, steps.count)].compactMap { step -> (String, String, String)? in
            if case .say(let text, let voice, let style) = step.kind { return (text, voice, style) } else { return nil }
        }
        Task.detached(priority: .utility) {
            for item in ahead { _ = await NaturalVoiceStore.shared.clip(text: item.0, voice: item.1, style: item.2) }
        }
    }

    // MARK: - Background sound

    /// iOS suspends a locked app the moment nothing plays, so a quiet loop runs through the pauses; with noise
    /// training on, that loop is the noise itself.
    private func startBackground() {
        background.forEach { $0.stop() }
        background = []
        func add(_ player: AVAudioPlayer?, volume: Float) {
            guard let player else { return }
            player.numberOfLoops = -1
            player.volume = volume
            if !isPaused { player.play() }
            background.append(player)
        }
        add(try? AVAudioPlayer(data: NoiseMaker.wav(noise)), volume: noise == .off ? 0.01 : 0.35)
        guard noise == .people else { return }
        let others = steps.compactMap { step -> (String, String, String)? in
            if case .say(let text, let voice, let style) = step.kind, voice != "arabic-guide" { return (text, voice, style) } else { return nil }
        }.shuffled().prefix(3)
        let token = run
        Task {
            for item in others {
                guard let file = await NaturalVoiceStore.shared.localFile(text: item.0, voice: item.1, style: item.2), self.run == token,
                      self.noise == .people else { continue }
                add(try? AVAudioPlayer(contentsOf: file), volume: 0.12)
            }
        }
    }

    // MARK: - Audio session, lock screen and earphones

    private func takeAudio() -> Bool {
        guard AudioCenter.shared.begin(usesMicrophone ? .recording : .longForm) else { return false }
        holdsAudio = true
        if interruption == nil {
            interruption = AudioCenter.shared.onInterruption { [weak self] in
                guard let self, self.isPlaying else { return }
                self.holdsAudio = false  // the center already dropped every owner
                self.pause()
            }
        }
        return true
    }

    private func releaseAudio() {
        guard holdsAudio else { return }
        holdsAudio = false
        AudioCenter.shared.end()
    }

    private func prepareCommands() {
        guard !commandsReady else { return }
        commandsReady = true
        let center = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor (LongPlayer) -> Void) {
            command.isEnabled = true
            command.addTarget { _ in
                Task { @MainActor in if LongPlayer.shared.isPlaying { action(LongPlayer.shared) } }
                return .success
            }
        }
        on(center.playCommand) { $0.resume() }
        on(center.pauseCommand) { $0.pause() }
        on(center.togglePlayPauseCommand) { $0.toggle() }
        on(center.nextTrackCommand) { $0.nextLine() }
        on(center.previousTrackCommand) { $0.repeatLine() }
        center.changePlaybackRateCommand.supportedPlaybackRates = [0.7, 0.85, 1, 1.15, 1.3]
        center.changePlaybackRateCommand.isEnabled = true
        center.changePlaybackRateCommand.addTarget { event in
            guard let event = event as? MPChangePlaybackRateCommandEvent else { return .commandFailed }
            let value = event.playbackRate
            Task { @MainActor in LongPlayer.shared.rate = value }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard commandsReady, isPlaying else { return }
        var info: [String: Any] = [MPMediaItemPropertyTitle: title, MPMediaItemPropertyArtist: "EnglishNova",
                                   MPNowPlayingInfoPropertyPlaybackRate: isPaused ? 0.0 : Double(rate),
                                   MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0]
        if let line = currentLine, let last = steps.last?.line {
            info[MPMediaItemPropertyAlbumTitle] = LfE("الجملة %@ من %@", "Sentence %@ of %@", "\(line + 1)", "\(last + 1)")
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPaused ? .paused : .playing
    }

    // MARK: - Delegates

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in if let clip = self.clip, ObjectIdentifier(clip) == finished { self.finishStep() } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.clip == nil { self.finishStep() } }
    }
}

/// Eight-second loops of background sound, made on the device.
enum NoiseMaker {
    private static var made: [LongPlayer.Noise: Data] = [:]

    static func wav(_ noise: LongPlayer.Noise) -> Data {
        if let ready = made[noise] { return ready }
        let rate = 16_000, count = rate * 8
        var random = SeededGenerator(seed: 7)
        var samples = [Double](repeating: 0, count: count)
        if noise != .off {
            var low = 0.0, lower = 0.0
            for i in 0..<count {
                let white = Double(random.next() >> 40) / Double(1 << 24) * 2 - 1
                low += (white - low) * (noise == .street ? 0.05 : 0.18)
                lower += (low - lower) * 0.02
                let t = Double(i) / Double(count)
                switch noise {
                case .street: samples[i] = (low * 1.6 + lower * 3) * (0.6 + 0.4 * sin(2 * .pi * t * 3) * sin(2 * .pi * t))  // passing cars
                case .room: samples[i] = low * 0.8
                default: samples[i] = low * 0.35 * (0.7 + 0.3 * sin(2 * .pi * t * 2))
                }
            }
            // The end fades into the beginning so the loop has no click.
            let fade = rate / 4
            for i in 0..<fade {
                let mix = Double(i) / Double(fade)
                samples[count - fade + i] = samples[count - fade + i] * (1 - mix) + samples[i] * mix
            }
            let peak = samples.map(abs).max() ?? 1
            samples = samples.map { $0 / max(peak, 0.001) * 0.6 }
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8); put(UInt32(36 + count * 2)); data.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: "data".utf8); put(UInt32(count * 2))
        for sample in samples { put(Int16(max(-1, min(1, sample)) * 32_000)) }
        made[noise] = data
        return data
    }
}
