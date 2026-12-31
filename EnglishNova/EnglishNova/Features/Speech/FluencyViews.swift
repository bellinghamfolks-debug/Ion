import AVFoundation
import SwiftUI

/// Speak for one minute without stopping. Speed and pauses are measured from the recording itself.
struct OneMinuteTalkView: View {
    /// A set topic instead of a random one, and who to tell when it is done.
    var fixedTopic: String?
    var onDone: ((FreeTalkReport) -> Void)?

    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var container: AppContainer
    @StateObject private var recorder = VoiceRecorder()
    @State private var topic = ""
    @State private var report: FreeTalkReport?
    @State private var problem: String?
    @State private var busy = false
    @State private var history = TalkHistory.all()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("تكلّم دقيقة كاملة دون توقف. إن نسيت كلمة فصفها بكلمات أخرى وأكمل.", "Talk for a full minute without stopping. If you forget a word, describe it and go on."))
                InfoCard(title: LE("موضوعك", "Your topic"), systemImage: "text.bubble.fill") {
                    SpokenEnglish(topic).font(.title3.bold())
                    if fixedTopic == nil { Button(LE("موضوع آخر", "Another topic")) { pick() }.disabled(recorder.isRecording) }
                }
                RecordButton(recorder: recorder, limit: 60, isBusy: busy, startTitle: LE("ابدأ الدقيقة", "Start the minute")) { recording in Task { await send(recording) } }
                if let problem { Text(problem) }
                if let report { result(report) }
                if history.count > 1 {
                    InfoCard(title: LE("سرعتك مع الوقت", "Your speed over time"), systemImage: "chart.line.uptrend.xyaxis") {
                        ForEach(history.prefix(10)) { item in
                            Text("\(item.date.formatted(date: .abbreviated, time: .omitted)): " + LfE("%@ كلمة في الدقيقة، صمت %@٪", "%@ words a minute, %@% silent", "\(item.wordsPerMinute)", "\(item.silencePercent)"))
                        }
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("OneMinute")
        .navigationTitle(LE("دقيقة بلا توقف", "One minute non-stop"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if topic.isEmpty { pick() } }
    }

    private func result(_ report: FreeTalkReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            InfoCard(title: LfE("%@ كلمة في الدقيقة", "%@ words a minute", "\(report.numbers.wordsPerMinute)"), systemImage: "speedometer") {
                Text(LfE("الصمت: %@٪ من الوقت", "Silent: %@% of the time", "\(report.numbers.silencePercent)"))
                Text(LfE("كلمات مختلفة: %@", "Different words: %@", "\(report.numbers.differentWords)"))
                Text(LfE("أصوات التردد مثل um: %@", "Fillers such as um: %@", "\(report.numbers.fillers)"))
                if !report.strength.isEmpty { SpokenEnglish(report.strength) }
            }
            if !report.corrections.isEmpty {
                InfoCard(title: LE("قلها أفضل", "Say it better"), systemImage: "arrow.right.circle.fill") {
                    ForEach(report.corrections, id: \.self) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            SpokenEnglish(LfE("قلت: %@", "You said: %@", item.said))
                            SpokenEnglish(LfE("الأفضل: %@", "Better: %@", item.better)).fontWeight(.semibold)
                            SpokenEnglish(item.why).font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if !report.upgrade.isEmpty {
                InfoCard(title: LE("كلمات أغنى", "Richer words"), systemImage: "sparkles") {
                    ForEach(report.upgrade, id: \.self) { SpokenEnglish("\($0.simple) ← \($0.richer)") }
                }
            }
            if !report.pronunciation.isEmpty {
                InfoCard(title: LE("النطق", "Pronunciation"), systemImage: "waveform.and.mic") {
                    ForEach(report.pronunciation, id: \.self) { WordRow(english: $0.word, arabic: $0.tip) }
                }
            }
            InfoCard(title: LE("خطوتك التالية", "Your next step"), systemImage: "flag.fill") {
                SpokenEnglish(report.nextStep)
                if !report.followUp.isEmpty { SpokenEnglish(report.followUp).fontWeight(.semibold) }
            }
            DisclosureGroup(LE("ما قلته كما سُمع", "What you said, as heard")) { SpokenEnglish(report.transcript).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }

    private func pick() {
        if let fixedTopic { topic = fixedTopic; return }
        let level = session.selectedLevel
        let easy = ["the best meal you ate this month", "your street and who lives on it", "a gift you still remember", "what you do on Friday",
                    "someone who makes you laugh", "a place where you feel calm", "your morning before work or school", "a skill you want to learn"]
        let hard = ["a rule you would change and why", "something people in your city waste", "a decision you nearly got wrong",
                    "whether children need phones", "an invention people take for granted", "what makes a good neighbour",
                    "a job that deserves more respect", "how your town has changed"]
        let list = [.a0, .a1, .a2].contains(level) ? easy : hard
        topic = "Talk about " + (list.filter { !topic.hasSuffix($0) }.randomElement() ?? list[0]) + "."
        report = nil
        problem = nil
    }

    private func send(_ recording: VoiceRecording) async {
        busy = true
        defer { busy = false }
        report = nil
        problem = nil
        switch await LearningService.shared.freeTalk(recording, topic: topic, level: session.selectedLevel) {
        case .success(let value):
            report = value
            onDone?(value)
            TalkHistory.add(value.numbers)
            history = TalkHistory.all()
            for item in value.corrections {
                await container.learningMemoryRepository.recordMistake(LearningMistake(
                    id: UUID().uuidString, category: LE("المحادثة", "Speaking"), source: LE("دقيقة بلا توقف", "One minute non-stop"), prompt: topic, learnerAnswer: item.said,
                    correction: item.better, explanationAr: item.why, createdAt: .now, reviewCount: 0, resolved: false))
            }
            await container.finishedLibrary("one-minute", title: LE("دقيقة بلا توقف", "One minute non-stop"), domain: .speaking, level: session.selectedLevel.rawValue,
                                            score: min(1, Double(value.numbers.wordsPerMinute) / 110), minutes: 2)
            AccessibilityNotification.Announcement(LfE("%@ كلمة في الدقيقة", "%@ words a minute", "\(value.numbers.wordsPerMinute)")).post()
        case .failure(let error):
            problem = error.message
            AccessibilityNotification.Announcement(error.message).post()
        }
    }
}

enum TalkHistory {
    struct Item: Codable, Identifiable { let date: Date; let wordsPerMinute: Int; let silencePercent: Int; var id: Date { date } }
    private static let key = "talk.history"
    static func all() -> [Item] { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Item].self, from: $0) } ?? [] }
    static func add(_ numbers: FreeTalkReport.Numbers) {
        let items = [Item(date: .now, wordsPerMinute: numbers.wordsPerMinute, silencePercent: numbers.silencePercent)] + all()
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(items.prefix(100))), forKey: key)
    }
}

/// The same short text once a month, kept on the phone, so the learner hears their own progress.
struct VoiceDiaryView: View {
    @EnvironmentObject private var container: AppContainer
    static let text = "Every Thursday, my brother and I drive three hours to visit our parents. We usually stop for coffee, share a big sandwich, and talk about work. Last week, the bridge was closed, so we took a longer road through the village. Would you like to come with us next time?"

    @StateObject private var recorder = VoiceRecorder()
    @StateObject private var playback = ClipPlayback()
    @State private var entries = VoiceDiary.all()
    @State private var busy = false
    @State private var latest: SpeechAssessment?
    @State private var problem: String?

    var body: some View {
        List {
            Section {
                SpokenEnglish(Self.text)
                ModelVoiceButtons(text: Self.text)
                RecordButton(recorder: recorder, limit: 60, isBusy: busy, startTitle: LE("سجّل هذا الشهر", "Record this month")) { recording in Task { await keep(recording) } }
                if let problem { Text(problem) }
            } footer: {
                Text(LE("النص نفسه كل شهر لتكون المقارنة عادلة. التسجيلات تبقى في هذا الهاتف، وتسجيل جديد في الشهر نفسه يحل محل السابق.",
                        "The same text each month keeps the comparison fair. Recordings stay on this phone; a new one in the same month replaces the earlier one."))
            }
            if entries.count > 1, let first = entries.last, let newest = entries.first {
                Section(LE("اسمع الفرق", "Hear the difference")) {
                    Button(LE("شغّل الأول ثم الأحدث", "Play the first, then the newest"), systemImage: "play.circle.fill") {
                        playback.play([VoiceDiary.file(first), VoiceDiary.file(newest)])
                    }
                    if let old = first.score, let new = newest.score { Text(LfE("النتيجة من %@ إلى %@", "Score from %@ to %@", "\(old)", "\(new)")) }
                }
            }
            if !entries.isEmpty {
                Section(LE("تسجيلاتك", "Your recordings")) {
                    ForEach(entries) { entry in
                        Button { playback.play([VoiceDiary.file(entry)]) } label: {
                            HStack {
                                Image(systemName: "play.fill").accessibilityHidden(true)
                                Text(entry.date.formatted(.dateTime.month(.wide).year()))
                                Spacer()
                                if let score = entry.score { Text(LfE("%@ من 100", "%@ of 100", "\(score)")) }
                            }
                        }
                    }
                    .onDelete { offsets in
                        offsets.forEach { VoiceDiary.remove(entries[$0]) }
                        entries = VoiceDiary.all()
                    }
                }
            }
            if let latest { Section { AssessmentView(assessment: latest) } }
        }
        .diagnosticsScreen("VoiceDiary")
        .navigationTitle(LE("صوتي كل شهر", "My voice each month"))
        .onDisappear { playback.stop() }
    }

    private func keep(_ recording: VoiceRecording) async {
        busy = true
        defer { busy = false }
        problem = nil
        latest = nil
        var score: Int?
        switch await LearningService.shared.assess(recording, text: Self.text) {
        case .success(let value) where value.usable: score = value.score; latest = value
        case .success: problem = LE("لم يكن الصوت واضحًا، فحُفظ التسجيل دون نتيجة.", "The sound wasn't clear, so it was saved without a score.")
        case .failure(let error): problem = LfE("حُفظ التسجيل دون نتيجة. %@", "Saved without a score. %@", error.message)
        }
        VoiceDiary.save(recording.data, score: score)
        await container.practiced("voice-diary", title: LE("صوتي كل شهر", "My voice each month"), domain: .speaking, score: score.map { Double($0) / 100 }, minutes: 3)
        entries = VoiceDiary.all()
        FeedbackSoundEngine.shared.play(.saved)
        AccessibilityNotification.Announcement(problem ?? LE("حُفظ تسجيل هذا الشهر", "This month's recording is saved")).post()
    }
}

enum VoiceDiary {
    struct Entry: Codable, Identifiable { let month: String; let date: Date; let score: Int?; var id: String { month } }

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("EnglishNova/voice-diary", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
    private static var index: URL { folder.appendingPathComponent("index.json") }
    static func file(_ entry: Entry) -> URL { folder.appendingPathComponent(entry.month + ".m4a") }

    static func all() -> [Entry] {
        ((try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: index))) ?? []).sorted { $0.month > $1.month }
    }
    static func save(_ data: Data, score: Int?, date: Date = .now) {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        let entry = Entry(month: String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0), date: date, score: score)
        do { try data.write(to: file(entry), options: [.atomic, .completeFileProtection]) } catch { return }
        write([entry] + all().filter { $0.month != entry.month })
    }
    static func remove(_ entry: Entry) {
        try? FileManager.default.removeItem(at: file(entry))
        write(all().filter { $0.month != entry.month })
    }
    private static func write(_ entries: [Entry]) { try? JSONEncoder().encode(entries).write(to: index, options: .atomic) }
}

/// Plays the learner's own recordings one after another.
@MainActor
final class ClipPlayback: NSObject, ObservableObject, AVAudioPlayerDelegate {
    private var queue: [URL] = []
    private var player: AVAudioPlayer?

    func play(_ files: [URL]) {
        stop()
        queue = files
        next()
    }

    func stop() {
        queue = []
        guard player != nil else { return }
        player?.stop()
        player = nil
        AudioCenter.shared.end()
    }

    private func next() {
        if player != nil {
            player = nil
            AudioCenter.shared.end()
        }
        guard !queue.isEmpty, let audio = try? AVAudioPlayer(contentsOf: queue.removeFirst()), AudioCenter.shared.begin(.playback) else { return }
        audio.delegate = self
        player = audio
        audio.play()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.next() } }
}

/// Speak along with the model at the same moment. Needs earphones, so the microphone hears only the learner.
struct EchoShadowingView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @StateObject private var recorder = VoiceRecorder()
    @State private var lines: [LibraryLine] = []
    @State private var index = 0
    @State private var model: AVAudioPlayer?
    @State private var busy = false
    @State private var slow = true
    @State private var assessment: SpeechAssessment?
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("ضع السماعة، ثم تكلّم مع الصوت في اللحظة نفسها، لا بعده. يعلّمك هذا إيقاع الجملة وسرعتها.",
                        "Put earphones on, then speak together with the voice, not after it. It teaches you the rhythm and speed."))
                if lines.indices.contains(index) {
                    let line = lines[index]
                    SpokenEnglish(line.text).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(line.ar).foregroundStyle(.secondary)
                    ModelVoiceButtons(text: line.text)
                    Toggle(LE("أبطأ قليلًا", "A little slower"), isOn: $slow)
                    PrimaryButton(title: recorder.isRecording ? LE("تكلّم معه الآن", "Speak with it now") : LE("ابدأ معًا", "Start together"),
                                  systemImage: "person.2.wave.2.fill", isLoading: busy, isDisabled: recorder.isRecording) { Task { await go(line) } }
                    if let problem { Text(problem) }
                    if let assessment { AssessmentView(assessment: assessment) }
                    Button(LE("الجملة التالية", "Next sentence")) { index = (index + 1) % lines.count; assessment = nil; problem = nil }
                        .buttonStyle(.bordered)
                        .disabled(recorder.isRecording || busy)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Echo")
        .navigationTitle(LE("ترديد في اللحظة نفسها", "Speak along"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard lines.isEmpty else { return }
            let level = session.selectedLevel == .a0 ? "A1" : session.selectedLevel.rawValue
            lines = Array(await LibraryStore.shared.podcasts().filter { $0.level == level }.flatMap(\.lines)
                .filter { (6...18).contains($0.text.split(separator: " ").count) }.shuffled().prefix(20))
        }
        .onDisappear { model?.stop(); recorder.cancel() }
    }

    private var hasEarphones: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains {
            [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio].contains($0.portType)
        }
    }

    private func go(_ line: LibraryLine) async {
        assessment = nil
        problem = nil
        busy = true
        let clip = await NaturalVoiceStore.shared.clipForPlayback(text: line.text, voice: line.voice, style: "dialogue")
        busy = false
        guard let clip, let audio = try? AVAudioPlayer(contentsOf: clip) else {
            problem = LE("يحتاج الصوت إلى الإنترنت أول مرة. حاول والاتصال متاح.", "The voice needs the internet the first time. Try again when online.")
            return
        }
        guard hasEarphones else {
            problem = LE("وصّل السماعة أولًا، وإلا سمع الميكروفون صوت النموذج بدل صوتك.", "Connect earphones first, or the microphone hears the model instead of you.")
            return
        }
        audio.enableRate = true
        audio.rate = slow ? 0.85 : 1
        model = audio
        let length = audio.duration / Double(audio.rate)
        await recorder.start(limit: length + 5)
        guard recorder.isRecording else { return }
        audio.play()
        try? await Task.sleep(nanoseconds: UInt64((length + 0.9) * 1_000_000_000))
        guard let recording = recorder.stop() else { return }
        busy = true
        switch await LearningService.shared.assess(recording, text: line.text) {
        case .success(let value):
            assessment = value
            if let score = value.score { await container.practiced("echo", title: LE("ترديد في اللحظة نفسها", "Speak along"), domain: .speaking, score: Double(score) / 100, minutes: 2) }
            AccessibilityNotification.Announcement(value.score.map { LfE("النتيجة %@ من 100", "Score %@ of 100", "\($0)") } ?? LE("لم يكن الصوت واضحًا", "The sound wasn't clear")).post()
        case .failure(let error): problem = error.message
        }
        busy = false
    }
}
