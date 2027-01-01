import AVFoundation
import Foundation
import Speech

/// Listens for one short spoken answer without any touch, and ends by itself when the learner stops talking.
/// The caller owns the audio session (recording mode), so earphones, prompts and the microphone stay in one session.
@MainActor
final class VoiceAnswer {
    private let engine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var heard = ""
    private var lastChange = Date()
    private var cancelled = false
    /// One answer. Words that arrive late belong to the one before.
    private var turn = 0

    static func permitted() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
    }

    func hear(expected: String, seconds: Double, locale: String = "en-US") async -> String {
        cancelled = false
        heard = ""
        turn += 1
        let mine = turn
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)), recognizer.isAvailable else { return "" }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.contextualStrings = [expected] + expected.split(separator: " ").map(String.init)
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }  // works offline and with the phone locked
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return "" }
        node.removeTap(onBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        engine.prepare()
        do { try engine.start() } catch { node.removeTap(onBus: 0); return "" }
        self.request = request
        lastChange = Date()
        task = recognizer.recognitionTask(with: request) { [weak self] result, _ in
            guard let text = result?.bestTranscription.formattedString else { return }
            Task { @MainActor in
                guard let self, self.turn == mine, self.heard != text else { return }
                self.heard = text
                self.lastChange = Date()
            }
        }
        let start = Date()
        while !cancelled, Date().timeIntervalSince(start) < seconds {
            if !heard.isEmpty, Date().timeIntervalSince(lastChange) > 1.3 { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        finish()
        turn += 1
        return heard
    }

    func cancel() {
        guard task != nil else { return }
        cancelled = true
        finish()
    }

    private func finish() {
        engine.inputNode.removeTap(onBus: 0)
        if engine.isRunning { engine.stop() }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }
}
