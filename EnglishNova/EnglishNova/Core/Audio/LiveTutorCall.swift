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

    /// Something the teacher put on the board: a word, a correction or the homework.
    struct Note: Identifiable, Equatable {
        let id = UUID()
        let kind: String
        let text: String
        let arabic: String
    }

    /// The buttons a learner can press instead of saying it.
    enum Control: String, CaseIterable {
        case `repeat`, slower, faster, arabic, hint, example, correct, topic
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var lines: [Line] = []
    @Published private(set) var tutorSpeaking = false
    @Published private(set) var status: String?
    @Published private(set) var summary: CallReport?
    @Published private(set) var notes: [Note] = []
    /// The line dropped and is being restored; the conversation is kept.
    @Published private(set) var reconnecting = false
    @Published private(set) var seconds = 0
    @Published var muted = false

    private var socket: URLSessionWebSocketTask?
    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private var converter: AVAudioConverter?
    private let micFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private let tutorFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24_000, channels: 1, interleaved: false)!
    private var timer: Timer?
    private var pendingAudio = Data()
    private var scheduledBuffers = 0
    private var startMessage: [String: Any] = [:]
    private var reconnectAttempts = 0
    private var droppedAt: Date?

    // MARK: - Call control

    func start(token: String, language: String, voice: String, context: [String: Any]) {
        guard phase == .idle || phase == .ended || isFailed else { return }
        lines = []
        notes = []
        summary = nil
        seconds = 0
        reconnecting = false
        reconnectAttempts = 0
        droppedAt = nil
        status = nil
        recentRestarts = []
        gaveUpRestarting = false
        silentRestarts = 0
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

    func press(_ control: Control) {
        guard phase == .live, !reconnecting else { return }
        silenceTutor()  // the button means "now": the teacher stops and answers it
        send(["type": "control", "action": control.rawValue])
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
        // Without microphone permission the call still works: the learner hears the tutor and types.
        microphoneDenied = !(await Self.microphoneAllowed())
        guard !PaidRequestGuard.blocks("live"), let base = ServerEndpoint.currentURL,
              var components = URLComponents(url: base.appendingPathComponent("live"), resolvingAgainstBaseURL: false) else {
            phase = .failed(LE("تعذر الوصول إلى الخادم.", "The server could not be reached."))
            return
        }
        components.scheme = "wss"
        guard let url = components.url else { return }
        startMessage = ["type": "start", "token": token, "language": language, "voice": voice, "context": context]
        open(url, message: startMessage)
    }

    private func open(_ url: URL, message: [String: Any]) {
        let socket = URLSession.shared.webSocketTask(with: url)
        socket.maximumMessageSize = 4 * 1024 * 1024
        self.socket = socket
        socket.resume()
        send(message)
        receive(from: socket)
    }

    /// The network dropped (a lift, a tunnel, Wi-Fi to mobile data). The microphone and the teacher's voice stay
    /// ready while the line is opened again, and the server gets the last lines so the class goes on where it was.
    private func lineDropped() {
        let first = droppedAt ?? Date()
        droppedAt = first
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        pendingAudio.removeAll()
        guard reconnectAttempts < 8, Date().timeIntervalSince(first) < 120, let url = socketURL else {
            reconnecting = false
            phase = .failed(LE("انقطع الاتصال ولم يعد. ما قلته محفوظ لدى مدرّسك. تحقق من الإنترنت ثم اتصل من جديد.",
                               "The line dropped and did not come back. Your teacher kept what you said. Check your connection and call again."))
            stopAudio()
            timer?.invalidate()
            return
        }
        if !reconnecting {
            reconnecting = true
            status = LE("انقطع الخط. أعيد الاتصال…", "The line dropped. Reconnecting…")
        }
        reconnectAttempts += 1
        let wait = min(12.0, pow(1.7, Double(reconnectAttempts)))
        Task {
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard self.reconnecting, self.phase == .live, self.socket == nil else { return }
            var message = self.startMessage
            var context = message["context"] as? [String: Any] ?? [:]
            context["resumed"] = true
            context["earlierLines"] = self.lines.suffix(20).map {
                ["role": $0.fromTutor ? "tutor" : "learner", "text": String($0.text.prefix(400))]
            }
            message["context"] = context
            self.open(url, message: message)
        }
    }

    private var socketURL: URL? {
        guard let base = ServerEndpoint.currentURL,
              var components = URLComponents(url: base.appendingPathComponent("live"), resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = "wss"
        return components.url
    }

    private func silenceTutor() {
        player.stop()
        scheduledBuffers = 0
        tutorSpeaking = false
        if engine.isRunning { player.play() }
    }

    private func send(_ message: [String: Any]) {
        guard let socket, let data = try? JSONSerialization.data(withJSONObject: message),
              let text = String(data: data, encoding: .utf8) else { return }
        socket.send(.string(text)) { _ in }
    }

    private func receive(from socket: URLSessionWebSocketTask) {
        socket.receive { [weak self] result in
            Task { @MainActor in
                // An older socket may still report its end after a new one opened.
                guard let self, self.socket === socket else { return }
                switch result {
                case .success(let message):
                    switch message {
                    case .string(let text): self.handle(text)
                    case .data(let data): if let text = String(data: data, encoding: .utf8) { self.handle(text) }
                    @unknown default: break
                    }
                    self.receive(from: socket)
                case .failure:
                    switch self.phase {
                    case .live:
                        self.lineDropped()
                    case .connecting:
                        self.phase = .failed(LE("تعذر الاتصال. تحقق من الإنترنت ثم حاول مرة أخرى.",
                                                "Could not connect. Check your internet and try again."))
                        self.stopAudio()
                    case .ending:
                        self.finish(reason: nil)
                    default:
                        break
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
        case "ready" where phase == .live:
            reconnecting = false
            reconnectAttempts = 0
            droppedAt = nil
            status = LE("عاد الاتصال", "Back on the line")
        case "ready" where phase == .ending:
            break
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
            stats["audioChunks", default: 0] += 1
            if !reconnecting, let base64 = message["data"] as? String, let pcm = Data(base64Encoded: base64) { play(pcm) }
        case "transcript":
            let fromTutor = (message["role"] as? String) == "tutor"
            appendTranscript(message["text"] as? String ?? "", fromTutor: fromTutor)
        case "interrupted":
            silenceTutor()
        case "note":
            let text = (message["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, !notes.contains(where: { $0.text == text }) {
                notes.append(Note(kind: message["kind"] as? String ?? "word", text: text, arabic: message["arabic"] as? String ?? ""))
            }
        case "turn_complete":
            status = nil
        case "status":
            status = Self.statusText(message["key"] as? String ?? "")
        case "summary":
            summary = try? JSONDecoder().decode(CallReport.self, from: data)
        case "error" where reconnecting:
            lineDropped()
        case "error":
            phase = .failed(Self.errorText(message["code"] as? String ?? ""))
            stopAudio()
        case "ended" where phase == .live && message["reason"] as? String == "closed":
            lineDropped()  // the server lost the line, not the learner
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
            Task { @MainActor in if self?.reconnecting == false { self?.seconds += 1 } }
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
    private var configObserver: NSObjectProtocol?
    private var watchdog: Timer?
    private var voiceProcessing = true
    private var heldPlayback: [Data] = []
    private var lastMicBuffer = Date()
    private var restarting = false
    private var silentRestarts = 0
    /// When the current engine was built: turning echo cancellation on makes iOS post one
    /// configuration change right after start, which must not trigger another rebuild.
    private var lastBuild = Date.distantPast
    private var recentRestarts: [Date] = []
    private var gaveUpRestarting = false
    private var listenOnly = false
    private var microphoneDenied = false
    /// What really happened during the call, sent to the server for diagnosis.
    private var stats: [String: Int] = ["micBuffers": 0, "sentBytes": 0, "audioChunks": 0, "playedChunks": 0,
                                        "restarts": 0, "startFailures": 0, "noVoiceProcessing": 0]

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
        do {
            try buildAndStartEngine(voiceProcessing: true)
        } catch {
            // Some routes refuse echo cancellation: carry on without it rather than fail the call.
            stats["noVoiceProcessing", default: 0] += 1
            try buildAndStartEngine(voiceProcessing: false)
        }
        lastMicBuffer = Date()
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkAudio() }
        }
    }

    /// A fresh engine with the microphone tap and the tutor's player, started.
    private func buildAndStartEngine(voiceProcessing: Bool) throws {
        tearDownEngine()
        engine = AVAudioEngine()
        player = AVAudioPlayerNode()
        self.voiceProcessing = voiceProcessing
        let input = engine.inputNode
        let hasMicrophone = !microphoneDenied && input.inputFormat(forBus: 0).sampleRate > 0
            && input.inputFormat(forBus: 0).channelCount > 0
        listenOnly = !hasMicrophone
        if voiceProcessing && hasMicrophone {
            // Echo cancellation, so the tutor does not hear itself through the speaker.
            try input.setVoiceProcessingEnabled(true)
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: tutorFormat)
        if hasMicrophone {
            let inputFormat = input.outputFormat(forBus: 0)
            guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else { throw CocoaError(.featureUnsupported) }
            converter = AVAudioConverter(from: inputFormat, to: micFormat)
            input.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
                Task { @MainActor in self?.capture(buffer) }
            }
        } else {
            status = microphoneDenied
                ? LE("الميكروفون غير مسموح للتطبيق: تسمع المدرّس وتكتب له. يمكنك السماح به من الإعدادات.",
                     "Microphone access is off: you can hear your tutor and type. You can allow it in Settings.")
                : LE("لا يتوفر ميكروفون: تسمع المدرّس وتكتب له.", "No microphone available: you can hear your tutor and type to them.")
        }
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            // The route or format changed (speaker, headphones): iOS stopped the engine.
            Task { @MainActor in
                guard let self, Date().timeIntervalSince(self.lastBuild) > 1.5 else { return }
                self.restartEngine()
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            stats["startFailures", default: 0] += 1
            tearDownEngine()
            throw error
        }
        player.play()
        lastBuild = Date()
        let held = heldPlayback
        heldPlayback.removeAll()
        held.forEach(play)
    }

    private func tearDownEngine() {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        if engine.isRunning { engine.stop() }
    }

    /// Brings the audio back after iOS stopped it. Cheap first (start the same engine
    /// again), rebuilding only when that fails, and never more than once every two seconds:
    /// rebuilding on every notification made the engine restart itself in a loop and froze
    /// the screen. If restarts keep coming, echo cancellation is turned off, and after that
    /// the call stops trying and tells the learner.
    private func restartEngine() {
        guard phase == .live, !restarting, !gaveUpRestarting else { return }
        let now = Date()
        recentRestarts = recentRestarts.filter { now.timeIntervalSince($0) < 30 }
        if let last = recentRestarts.last, now.timeIntervalSince(last) < 2 { return }
        restarting = true
        defer { restarting = false }
        recentRestarts.append(now)
        stats["restarts", default: 0] += 1
        if recentRestarts.count >= 5 && voiceProcessing {
            // Echo cancellation is what keeps reconfiguring on this route: carry on without it.
            stats["noVoiceProcessing", default: 0] += 1
            recentRestarts.removeAll()
            try? buildAndStartEngine(voiceProcessing: false)
            lastMicBuffer = Date()
            return
        }
        if recentRestarts.count >= 8 {
            gaveUpRestarting = true
            status = LE("الصوت في جهازك يتغيّر باستمرار. جرّب السماعات أو أعد الاتصال.",
                        "The audio on your device keeps changing. Try earphones or call again.")
            return
        }
        do {
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            if !player.isPlaying { player.play() }
            let held = heldPlayback
            heldPlayback.removeAll()
            held.forEach(play)
        } catch {
            do {
                try buildAndStartEngine(voiceProcessing: voiceProcessing)
            } catch {
                try? buildAndStartEngine(voiceProcessing: false)
            }
        }
        lastMicBuffer = Date()
    }

    /// Every second: the engine must be running and the microphone delivering sound.
    private func checkAudio() {
        guard phase == .live else { return }
        if !engine.isRunning {
            restartEngine()
        } else if !muted && !listenOnly && Date().timeIntervalSince(lastMicBuffer) > 3 {
            silentRestarts += 1
            restartEngine()
            if silentRestarts >= 2 {
                status = LE("لا يصل صوت الميكروفون. تأكد أن الميكروفون غير مغطى، أو جرّب السماعات.",
                            "The microphone isn't picking up sound. Check it isn't covered, or try earphones.")
            }
        } else if Date().timeIntervalSince(lastMicBuffer) < 1 {
            silentRestarts = 0
        }
        if seconds % 5 == 0 { sendStats() }
    }

    private func sendStats() {
        var payload: [String: Any] = stats
        payload["listenOnly"] = listenOnly ? 1 : 0
        payload["engineRunning"] = engine.isRunning ? 1 : 0
        payload["voiceProcessing"] = voiceProcessing ? 1 : 0
        payload["route"] = AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType.rawValue ?? ""
        send(["type": "stats", "stats": payload])
        DiagnosticsCenter.shared.log("call", "حالة صوت المكالمة", payload.mapValues { "\($0)" })
    }

    private func stopAudio() {
        if phase == .live || phase == .ending { sendStats() }
        watchdog?.invalidate()
        watchdog = nil
        tearDownEngine()
        heldPlayback.removeAll()
        tutorSpeaking = false
        if holdsAudio {
            holdsAudio = false
            AudioCenter.shared.end()
        }
    }

    private func capture(_ buffer: AVAudioPCMBuffer) {
        lastMicBuffer = Date()
        stats["micBuffers", default: 0] += 1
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
            stats["sentBytes", default: 0] += pendingAudio.count
            send(["type": "audio", "data": pendingAudio.base64EncodedString()])
            pendingAudio.removeAll(keepingCapacity: true)
        }
    }

    private func play(_ pcm: Data) {
        let frames = pcm.count / 2
        guard frames > 0 else { return }
        guard engine.isRunning else {
            // The engine is restarting: keep the tutor's words and play them as soon as it is back
            // (the once-a-second check brings the engine back; restarting here per chunk caused a loop).
            heldPlayback.append(pcm)
            return
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: tutorFormat, frameCapacity: AVAudioFrameCount(frames)) else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        pcm.withUnsafeBytes { raw in
            let source = raw.bindMemory(to: Int16.self)
            let target = buffer.floatChannelData![0]
            for index in 0..<frames { target[index] = Float(Int16(littleEndian: source[index])) / 32_768 }
        }
        scheduledBuffers += 1
        stats["playedChunks", default: 0] += 1
        tutorSpeaking = true
        if !player.isPlaying { player.play() }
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
        case "save_memory", "send_note": return nil
        case "time_limit": return LE("انتهى الوقت المتاح لهذه المكالمة.", "This call has reached its time limit.")
        default: return nil
        }
    }

    static func errorText(_ code: String) -> String {
        switch code {
        case "invalid_session": return LE("سجّل الدخول من صفحة الحساب لتتصل بالمدرّس.", "Sign in on the Account page to call your tutor.")
        case "call_in_progress": return LE("لديك مكالمة جارية بالفعل.", "You already have a call in progress.")
        case "ai_daily_limit": return LE("انتهى رصيد اليوم من مكالمات المدرّس. يتجدد غدًا.", "Today's tutor calls are used up. They renew tomorrow.")
        case "ai_paused": return LE("المدرّس متوقف مؤقتًا من جهة الخادم. دروسك وتمارينك تعمل كلها، وتستطيع التدرب على الكلام من تبويب «التدريب».",
                                    "The tutor is paused on the server for now. All your lessons and exercises work, and you can practise speaking from the Practice tab.")
        default: return LE("تعذر بدء المكالمة الآن. حاول بعد قليل.", "The call could not start right now. Please try again shortly.")
        }
    }
}
