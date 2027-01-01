import AVFoundation
import Speech
import Combine

@MainActor
final class SpeechService: ObservableObject {
    enum State: Equatable {
        case idle
        case requestingPermission
        case listening
        case processing
        case failed(String)
    }

    /// The app's own voice and the learner's microphone are never open at the same time: what the app says would be written down as theirs.
    private(set) static weak var current: SpeechService?
    static func closeMicrophone() { if let current, current.state == .listening { current.stop() } }

    @Published private(set) var state: State = .idle
    @Published private(set) var transcript = ""
    @Published private(set) var segments: [SpeechSegmentSnapshot] = []
    @Published private(set) var elapsedTime: TimeInterval = 0
    @Published private(set) var activeLocaleIdentifier = "en-US"

    private var recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var startedAt: Date?
    /// One recording. Words that arrive for an older one belong to an older question, and are dropped.
    private(set) var session = 0
    private var hasTap = false
    private var holdsAudio = false

    init() { Self.current = self }

    func requestPermissions() async -> Bool {
        state = .requestingPermission
        let before = session
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        let microphone = await MicrophonePermission.request()
        let granted = speech == .authorized && microphone
        // Something newer already owns the microphone.
        guard before == session else { return granted }
        state = granted ? .idle : .failed("يلزم السماح بالميكروفون والتعرف على الكلام.")
        if !granted { FeedbackSoundEngine.shared.play(.failure) }
        return granted
    }

    func start(localeIdentifier: String = "en-US") async {
        let before = session
        guard await requestPermissions() else { return }
        // The learner went on to something else while iOS was asking for permission.
        guard before == session else { return }
        finishRecognition(playFeedback: false)
        transcript = ""
        segments = []
        elapsedTime = 0
        activeLocaleIdentifier = localeIdentifier
        recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier))

        guard recognizer?.isAvailable == true else {
            state = .failed("التعرف على الكلام غير متاح حاليًا لهذه اللكنة.")
            FeedbackSoundEngine.shared.play(.failure)
            return
        }

        let audioSession = AVAudioSession.sharedInstance()
        holdsAudio = true
        do {
            // .playAndRecord (not .record) keeps the output path alive so the
            // tutor's TTS can still be heard while the mic is capturing. .record
            // tears playback down entirely, which is why the speaker went silent
            // the moment the mic turned on — even through headphones.
            try audioSession.setCategory(.playAndRecord,
                                         mode: .default,
                                         options: [.duckOthers, .defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if #available(iOS 16.0, *) {
                request.addsPunctuation = true
            }
            self.request = request
            let node = engine.inputNode
            let format = node.inputFormat(forBus: 0)
            // A zero sample-rate / zero-channel format means the microphone input
            // isn't ready (no permission yet, mic in use, or the Simulator).
            // Installing a tap with it triggers an AVAudioEngine assertion that
            // crashes the app, so bail out gracefully instead of tapping.
            guard format.sampleRate > 0, format.channelCount > 0 else {
                request.endAudio()
                self.request = nil
                state = .failed("الميكروفون غير متاح حاليًا. أغلق أي تطبيق يستخدمه ثم حاول مرة أخرى.")
                FeedbackSoundEngine.shared.play(.failure)
                return
            }
            node.removeTap(onBus: 0)
            node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            hasTap = true
            engine.prepare()
            try engine.start()
            let mine = open()
            FeedbackSoundEngine.shared.play(.recordingStart)
            task = recognizer?.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    let segments = result?.bestTranscription.segments.map {
                        SpeechSegmentSnapshot(
                            text: $0.substring,
                            timestamp: $0.timestamp,
                            duration: $0.duration,
                            confidence: $0.confidence
                        )
                    }
                    self?.heard(result?.bestTranscription.formattedString, segments ?? [], isOver: error != nil || result?.isFinal == true, in: mine)
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
            FeedbackSoundEngine.shared.play(.failure)
        }
    }

    /// A new recording begins. Returns its number.
    func open() -> Int {
        session += 1
        startedAt = .now
        state = .listening
        return session
    }

    func heard(_ text: String?, _ segments: [SpeechSegmentSnapshot], isOver: Bool, in recording: Int) {
        guard recording == session else { return }
        if let text {
            transcript = text
            self.segments = segments
        }
        if isOver { finishRecognition(playFeedback: true) }
    }

    func stop() {
        finishRecognition(playFeedback: true)
    }

    /// Nothing heard so far counts any more. A microphone that is still open is closed: otherwise it would go on adding to the old words.
    func resetTranscript() {
        if state == .listening || state == .requestingPermission { finishRecognition(playFeedback: false) }
        transcript = ""
        segments = []
        elapsedTime = 0
    }

    private func finishRecognition(playFeedback: Bool) {
        let wasListening = state == .listening
        session += 1
        if let startedAt {
            elapsedTime = max(elapsedTime, Date().timeIntervalSince(startedAt))
        }
        startedAt = nil
        if engine.isRunning { engine.stop() }
        if hasTap { engine.inputNode.removeTap(onBus: 0) }
        hasTap = false
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        // Only what was taken is given back: a voice that is speaking isn't cut off by a microphone that was never open.
        if holdsAudio { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        holdsAudio = false
        if case .failed = state {} else { state = .idle }
        if playFeedback && wasListening {
            FeedbackSoundEngine.shared.play(.recordingStop)
        }
    }
}

private enum MicrophonePermission {
    static func request() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
        }
    }
}
