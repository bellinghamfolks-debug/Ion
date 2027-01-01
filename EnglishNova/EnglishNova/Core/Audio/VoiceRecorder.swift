import AVFoundation
import Foundation

struct VoiceRecording: Equatable {
    let data: Data
    let seconds: Double
    /// Seconds spent silent between the first and last sound.
    let silence: Double
}

/// Records one short clip for assessment, timing speech and silence as it goes. Nothing is kept unless a screen keeps it.
@MainActor
final class VoiceRecorder: NSObject, ObservableObject {
    enum Failure: Equatable { case permission, unavailable }

    @Published private(set) var isRecording = false
    @Published private(set) var seconds = 0.0
    @Published private(set) var failure: Failure?

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var holdsAudio = false
    private var levels: [Float] = []
    /// Whether somebody still waits for the recording that is about to begin.
    private var request = 0
    private var limit = 60.0
    private var onLimit: (() -> Void)?
    private var interruption: UUID?
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).m4a")

    /// Starts recording; `onLimit` runs once when `limit` seconds are reached.
    func start(limit: Double, onLimit: (() -> Void)? = nil) async {
        guard !isRecording else { return }
        failure = nil
        request += 1
        let mine = request
        let allowed = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
        // The screen was left while iOS asked: no microphone opens behind the learner's back.
        guard mine == request, !isRecording else { return }
        guard allowed else { failure = .permission; return }
        guard AudioCenter.shared.begin(.recording) else { failure = .unavailable; return }
        holdsAudio = true
        self.limit = limit
        self.onLimit = onLimit
        levels = []
        seconds = 0
        do {
            let recorder = try AVAudioRecorder(url: file, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 24_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 48_000
            ])
            recorder.isMeteringEnabled = true
            guard recorder.record() else { throw CocoaError(.featureUnsupported) }
            self.recorder = recorder
        } catch {
            failure = .unavailable
            release()
            return
        }
        isRecording = true
        FeedbackSoundEngine.shared.play(.recordingStart)
        if interruption == nil {
            interruption = AudioCenter.shared.onInterruption { [weak self] in
                guard let self, self.isRecording else { return }
                self.holdsAudio = false
                self.cancel()
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard isRecording, let recorder else { return }
        recorder.updateMeters()
        levels.append(recorder.averagePower(forChannel: 0))
        seconds = recorder.currentTime
        if seconds >= limit {
            let finished = onLimit
            onLimit = nil
            finished?()
        }
    }

    func stop() -> VoiceRecording? {
        guard isRecording, let recorder else { return nil }
        let length = recorder.currentTime
        recorder.stop()
        FeedbackSoundEngine.shared.play(.recordingStop)
        release()
        defer { try? FileManager.default.removeItem(at: file) }
        guard length >= 0.5, let data = try? Data(contentsOf: file) else { return nil }
        return VoiceRecording(data: data, seconds: length, silence: Self.silence(in: levels, step: 0.1))
    }

    func cancel() {
        request += 1
        recorder?.stop()
        try? FileManager.default.removeItem(at: file)
        release()
    }

    private func release() {
        timer?.invalidate()
        timer = nil
        recorder = nil
        isRecording = false
        if holdsAudio {
            holdsAudio = false
            AudioCenter.shared.end()
        }
    }

    /// Pauses longer than half a second between words, relative to the speaker's own loudness.
    nonisolated static func silence(in levels: [Float], step: Double) -> Double {
        guard levels.count > 5 else { return 0 }
        let loud = levels.sorted()[Int(Double(levels.count) * 0.9)]
        let threshold = max(-50, loud - 22)
        guard let first = levels.firstIndex(where: { $0 > threshold }), let last = levels.lastIndex(where: { $0 > threshold }) else { return 0 }
        var total = 0, run = 0
        for level in levels[first...last] {
            if level > threshold {
                if Double(run) * step >= 0.5 { total += run }
                run = 0
            } else {
                run += 1
            }
        }
        return Double(total) * step
    }
}
