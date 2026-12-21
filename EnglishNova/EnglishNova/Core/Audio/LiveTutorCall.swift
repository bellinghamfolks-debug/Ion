import AVFoundation
import Combine
import Foundation

/// A live voice call with the AI tutor.
///
/// Streams the microphone (16 kHz mono PCM) to the EnglishNova server over a
/// WebSocket and plays the tutor's voice (24 kHz mono PCM) as it arrives. The
/// learner can talk over the tutor at any time; the tutor stops and listens.
@MainActor
final class LiveTutorCall: ObservableObject {
    enum Phase: Equatable {
        case idle, connecting, live, ending, ended, failed(String)
    }

    struct Line: Identifiable, Equatable {
        let id = UUID()
        let fromTutor: Bool
        var text: String
    }

    struct Summary: Equatable {
        var text: String
        var wins: [String]
        var toPractise: [String]
        var newWords: [String]
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var lines: [Line] = []
    @Published private(set) var tutorSpeaking = false
    @Published private(set) var status: String?
    @Published private(set) var summary: Summary?
    @Published private(set) var seconds = 0
    @Published var muted = false

    private var socket: URLSessionWebSocketTask?
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var converter: AVAudioConverter?
    private let micFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private let tutorFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24_000, channels: 1, interleaved: false)!
    private var timer: Timer?
    private var pendingAudio = Data()
    private var scheduledBuffers = 0

    // MARK: - Call control

    func start(token: String, language: String, voice: String, context: [String: Any]) {
        guard phase == .idle || phase == .ended || isFailed else { return }
        lines = []
        summary = nil
        seconds = 0
        status = nil
        phase = .connecting
        Task { await connect(token: token, language: language, voice: voice, context: context) }
    }

    func hangUp() {
        guard phase == .live || phase == .connecting else { return }
        phase = .ending
        send(["type": "end"])
        stopAudio()
        // The server answers with a summary, then closes.
        Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            if self.phase == .ending { self.finish(reason: nil) }
        }
    }

    func sendText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard phase == .live, !trimmed.isEmpty else { return }
        lines.append(Line(fromTutor: false, text: trimmed))
        send(["type": "text", "text": trimmed])
    }

    private var isFailed: Bool {
        if case .failed = phase { return true }
        return false
    }

    // MARK: - Connection

    private func connect(token: String, language: String, voice: String, context: [String: Any]) async {
        guard await Self.microphoneAllowed() else {
            phase = .failed(LE("اسمح للتطبيق باستخدام الميكروفون من الإعدادات لتتحدث مع المدرّس.",
                               "Allow microphone access in Settings to talk with your tutor."))
            return
        }
        guard let base = ServerEndpoint.currentURL,
              var components = URLComponents(url: base.appendingPathComponent("live"), resolvingAgainstBaseURL: false) else {
            phase = .failed(LE("تعذر الوصول إلى الخادم.", "The server could not be reached."))
            return
        }
        components.scheme = "wss"
        guard let url = components.url else { return }
        let socket = URLSession.shared.webSocketTask(with: url)
        socket.maximumMessageSize = 4 * 1024 * 1024
        self.socket = socket
        socket.resume()
        send(["type": "start", "token": token, "language": language, "voice": voice, "context": context])
        receive()
    }

    private func send(_ message: [String: Any]) {
        guard let socket, let data = try? JSONSerialization.data(withJSONObject: message),
              let text = String(data: data, encoding: .utf8) else { return }
        socket.send(.string(text)) { _ in }
    }

    private func receive() {
        socket?.receive { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success(.string(let text)):
                    self.handle(text)
                    self.receive()
                case .success(.data(let data)):
                    if let text = String(data: data, encoding: .utf8) { self.handle(text) }
                    self.receive()
                case .success:
                    self.receive()
                case .failure:
                    if self.phase == .live || self.phase == .connecting {
                        self.phase = .failed(LE("انقطع الاتصال. تحقق من الإنترنت ثم حاول مرة أخرى.",
                                                "The call dropped. Check your connection and try again."))
                        self.stopAudio()
                    } else if self.phase == .ending {
                        self.finish(reason: nil)
                    }
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = message["type"] as? String else { return }
        switch type {
        case "ready":
            do {
                try startAudio()
                phase = .live
                startTimer()
            } catch {
                phase = .failed(LE("تعذر تشغيل الصوت.", "Audio could not start."))
                send(["type": "end"])
            }
        case "audio":
            if let base64 = message["data"] as? String, let pcm = Data(base64Encoded: base64) { play(pcm) }
        case "transcript":
            let fromTutor = (message["role"] as? String) == "tutor"
            appendTranscript(message["text"] as? String ?? "", fromTutor: fromTutor)
        case "interrupted":
            player.stop()
            scheduledBuffers = 0
            tutorSpeaking = false
            if engine.isRunning { player.play() }
        case "turn_complete":
            status = nil
        case "status":
            status = Self.statusText(message["key"] as? String ?? "")
        case "summary":
            summary = Summary(text: message["summary"] as? String ?? "",
                              wins: message["wins"] as? [String] ?? [],
                              toPractise: message["toPractise"] as? [String] ?? [],
                              newWords: message["newWords"] as? [String] ?? [])
        case "error":
            phase = .failed(Self.errorText(message["code"] as? String ?? ""))
            stopAudio()
        case "ended":
            finish(reason: message["reason"] as? String)
        default:
            break
        }
    }

    private func appendTranscript(_ text: String, fromTutor: Bool) {
        guard !text.isEmpty else { return }
        // Transcripts arrive in small pieces; join them into the current line.
        if let last = lines.last, last.fromTutor == fromTutor {
            lines[lines.count - 1].text += text
        } else {
            lines.append(Line(fromTutor: fromTutor, text: text.trimmingCharacters(in: .whitespaces)))
        }
    }

    private func finish(reason: String?) {
        stopAudio()
        timer?.invalidate()
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        if phase != .ended, !isFailed { phase = .ended }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.seconds += 1 }
        }
    }

    // MARK: - Audio

    private static func microphoneAllowed() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
    }

    private var holdsAudio = false
    private var interruptionToken: UUID?

    private func startAudio() throws {
        guard AudioCenter.shared.begin(.call) else { throw CocoaError(.featureUnsupported) }
        holdsAudio = true
        if interruptionToken == nil {
            // A phone call or another app took the audio: end this call cleanly.
            interruptionToken = AudioCenter.shared.onInterruption { [weak self] in
                guard let self, self.phase == .live else { return }
                self.holdsAudio = false
                self.status = LE("قُطعت المكالمة لأن تطبيقًا آخر استخدم الصوت.", "The call stopped because another app used the audio.")
                self.hangUp()
            }
        }

        let input = engine.inputNode
        // Echo cancellation, so the tutor does not hear itself through the speaker.
        try? input.setVoiceProcessingEnabled(true)
        let inputFormat = input.outputFormat(forBus: 0)
        converter = AVAudioConverter(from: inputFormat, to: micFormat)

        if player.engine == nil { engine.attach(player) }
        engine.connect(player, to: engine.mainMixerNode, format: tutorFormat)
        input.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
            Task { @MainActor in self?.capture(buffer) }
        }
        engine.prepare()
        try engine.start()
        player.play()
    }

    private func stopAudio() {
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        if engine.isRunning { engine.stop() }
        tutorSpeaking = false
        if holdsAudio {
            holdsAudio = false
            AudioCenter.shared.end()
        }
    }

    private func capture(_ buffer: AVAudioPCMBuffer) {
        guard phase == .live, !muted, let converter else { return }
        let ratio = micFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: micFormat, frameCapacity: capacity) else { return }
        var supplied = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, output.frameLength > 0, let samples = output.int16ChannelData else { return }
        pendingAudio.append(Data(bytes: samples[0], count: Int(output.frameLength) * 2))
        // About 100 ms per message.
        if pendingAudio.count >= 3_200 {
            send(["type": "audio", "data": pendingAudio.base64EncodedString()])
            pendingAudio.removeAll(keepingCapacity: true)
        }
    }

    private func play(_ pcm: Data) {
        let frames = pcm.count / 2
        guard frames > 0, engine.isRunning,
              let buffer = AVAudioPCMBuffer(pcmFormat: tutorFormat, frameCapacity: AVAudioFrameCount(frames)) else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        pcm.withUnsafeBytes { raw in
            let source = raw.bindMemory(to: Int16.self)
            let target = buffer.floatChannelData![0]
            for index in 0..<frames { target[index] = Float(Int16(littleEndian: source[index])) / 32_768 }
        }
        scheduledBuffers += 1
        tutorSpeaking = true
        player.scheduleBuffer(buffer) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.scheduledBuffers = max(0, self.scheduledBuffers - 1)
                if self.scheduledBuffers == 0 { self.tutorSpeaking = false }
            }
        }
    }

    // MARK: - Words

    static func statusText(_ key: String) -> String? {
        switch key {
        case "get_learner_progress": return LE("يراجع تقدّمك…", "Checking your progress…")
        case "get_coach_analysis": return LE("يقرأ تحليل مدرّبك…", "Reading your coach's analysis…")
        case "get_tutor_memory": return LE("يتذكّر مكالماتكما السابقة…", "Remembering your earlier calls…")
        case "get_lesson_context": return LE("ينظر في درسك الحالي…", "Looking at your current lesson…")
        case "record_mistake": return LE("دوّن ملاحظة لتراجعها لاحقًا", "Noted for your review")
        case "save_memory": return nil
        case "time_limit": return LE("انتهى الوقت المتاح لهذه المكالمة.", "This call has reached its time limit.")
        default: return nil
        }
    }

    static func errorText(_ code: String) -> String {
        switch code {
        case "invalid_session": return LE("سجّل الدخول من صفحة الحساب لتتصل بالمدرّس.", "Sign in on the Account page to call your tutor.")
        case "call_in_progress": return LE("لديك مكالمة جارية بالفعل.", "You already have a call in progress.")
        case "ai_daily_limit": return LE("انتهى رصيد اليوم من مكالمات المدرّس. يتجدد غدًا.", "Today's tutor calls are used up. They renew tomorrow.")
        default: return LE("تعذر بدء المكالمة الآن. حاول بعد قليل.", "The call could not start right now. Please try again shortly.")
        }
    }
}
