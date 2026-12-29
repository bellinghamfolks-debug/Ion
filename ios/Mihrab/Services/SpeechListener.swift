import SwiftUI
import AVFoundation
import Foundation
import Observation
import Speech
import UIKit

/// Listens through the microphone and gives the words heard. Used for spoken commands, counting
/// dhikr and rounds, and checking a recitation. Nothing is recorded or kept; when the device can
/// recognise the language by itself the sound never leaves it.
@MainActor
@Observable
final class SpeechListener {
    enum Problem: Equatable { case microphoneDenied, speechDenied, unavailable, failed }

    private(set) var isListening = false
    private(set) var problem: Problem?
    /// The text of the current segment, as heard so far.
    private(set) var transcript = ""

    private let engine = AVAudioEngine()
    private let sink = AudioSink()
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var hints: [String] = []
    private var onDevice = false
    private var attempt = 0
    private var segment = 0
    private var restarts = 0
    private var onText: ((String, Bool) -> Void)?
    private var interruption: NSObjectProtocol?

    /// True when speech in this language is recognised on the device itself.
    /// The system answers through another process and can take seconds, so it is never asked on the
    /// main thread; `knownOnDevice` keeps the answer.
    static func isOnDevice(_ language: String) async -> Bool {
        if let known = knownOnDevice[language] { return known }
        let answer = await Task.detached(priority: .userInitiated) {
            SFSpeechRecognizer(locale: Locale(identifier: language))?.supportsOnDeviceRecognition ?? false
        }.value
        // A "no" is asked again next time: the language may have been downloaded since.
        if answer { knownOnDevice[language] = true }
        return answer
    }

    private(set) static var knownOnDevice: [String: Bool] = [:]

    /// - Parameters:
    ///   - hints: words that are likely to be said.
    ///   - onText: the current segment's text, and whether the segment has ended. A new segment
    ///     starts by itself after a pause, until `stop()`.
    func start(language: String, hints: [String] = [], onText: @escaping (String, Bool) -> Void) async {
        guard !isListening else { return }
        attempt += 1
        let mine = attempt
        problem = nil
        transcript = ""
        guard await Self.askSpeech() else { problem = .speechDenied; return }
        guard await AVAudioApplication.requestRecordPermission() else { problem = .microphoneDenied; return }
        let onDevice = await Self.isOnDevice(language)
        // The screen was left, or the button tapped again, while waiting for the answers above.
        guard mine == attempt, !isListening else { return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)), recognizer.isAvailable else {
            problem = .unavailable
            return
        }
        self.recognizer = recognizer
        self.onDevice = onDevice
        self.hints = Array(hints.prefix(100))
        self.onText = onText
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { problem = .failed; return }
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format, block: Self.tap(into: sink))
            engine.prepare()
            try engine.start()
        } catch {
            DiagnosticLog.shared.record("speech", "start failed: \((error as NSError).domain) \((error as NSError).code)")
            problem = .failed
            endAudio()
            return
        }
        isListening = true
        restarts = 0
        UIApplication.shared.isIdleTimerDisabled = true
        observeInterruptions()
        beginSegment()
    }

    func stop() {
        attempt += 1
        guard isListening else { return }
        isListening = false
        UIApplication.shared.isIdleTimerDisabled = false
        segment += 1
        sink.request?.endAudio()
        sink.request = nil
        task?.cancel()
        task = nil
        onText = nil
        if let interruption { NotificationCenter.default.removeObserver(interruption) }
        interruption = nil
        endAudio()
    }

    private func beginSegment() {
        guard isListening, let recognizer else { return }
        segment += 1
        let mine = segment
        transcript = ""
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.contextualStrings = hints
        request.addsPunctuation = false
        request.requiresOnDeviceRecognition = onDevice
        sink.request = request
        task = recognizer.recognitionTask(with: request, resultHandler: Self.handler { [weak self] text, isFinal, failed in
            self?.received(text: text, isFinal: isFinal, failed: failed, segment: mine)
        })
    }

    private func received(text: String?, isFinal: Bool, failed: Bool, segment mine: Int) {
        guard isListening, mine == segment else { return }
        if let text {
            if !text.isEmpty { restarts = 0 }
            transcript = text
            onText?(text, isFinal)
        }
        guard isFinal || failed else { return }
        if failed, text == nil { onText?(transcript, true) }
        // A pause or the recogniser's own time limit ends a segment; go on with a fresh one.
        restarts += 1
        guard restarts < 12 else { problem = .failed; stop(); return }
        let wait = failed ? 300 : 20
        segment += 1
        let next = segment
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(wait))
            guard let self, self.isListening, self.segment == next else { return }
            self.beginSegment()
        }
    }

    private func endAudio() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    private func observeInterruptions() {
        interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.stop() }
        }
    }

    // MARK: Work done off the main actor

    /// Hands audio buffers from the audio thread to whichever request is current.
    private final class AudioSink: @unchecked Sendable {
        private let lock = NSLock()
        private var current: SFSpeechAudioBufferRecognitionRequest?
        var request: SFSpeechAudioBufferRecognitionRequest? {
            get { lock.withLock { current } }
            set { lock.withLock { current = newValue } }
        }
    }

    private nonisolated static func tap(into sink: AudioSink) -> AVAudioNodeTapBlock {
        { buffer, _ in sink.request?.append(buffer) }
    }

    private nonisolated static func handler(_ deliver: @escaping @MainActor (String?, Bool, Bool) -> Void) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            let text = result?.bestTranscription.formattedString, isFinal = result?.isFinal ?? false, failed = error != nil
            Task { @MainActor in deliver(text, isFinal, failed) }
        }
    }

    private nonisolated static func askSpeech() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .authorized { return true }
        return await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }
}

/// What stopped listening, in words, with the way to fix it.
struct ListeningProblemView: View {
    let problem: SpeechListener.Problem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(text, systemImage: "exclamationmark.triangle").font(.callout)
            if problem == .microphoneDenied || problem == .speechDenied {
                Button("notifications.openSettings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(PillButtonStyle())
            }
        }
        .onAppear { if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(L10n.t(key)) } }
    }

    private var key: String {
        switch problem {
        case .microphoneDenied: return "voice.problem.microphone"
        case .speechDenied: return "voice.problem.speech"
        case .unavailable: return "voice.problem.unavailable"
        case .failed: return "voice.problem.failed"
        }
    }
    private var text: LocalizedStringKey { LocalizedStringKey(key) }
}

/// Where the sound goes, said before anyone speaks.
struct ListeningPrivacyNote: View {
    let language: String
    @State private var onDevice = false
    var body: some View {
        // Until the system answers, the note says the less private of the two.
        Label(onDevice || SpeechListener.knownOnDevice[language] == true ? "voice.onDevice" : "voice.appleService", systemImage: "hand.raised")
            .font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
            .task(id: language) { onDevice = await SpeechListener.isOnDevice(language) }
    }
}
