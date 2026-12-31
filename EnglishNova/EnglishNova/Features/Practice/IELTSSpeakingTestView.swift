import SwiftUI

/// A complete IELTS Speaking test in the real order: Part 1 interview questions,
/// Part 2 cue card (one minute to prepare, up to two minutes to speak) and
/// Part 3 discussion. The examiner's questions are spoken by a natural voice;
/// each part is marked on the four public criteria by the examiner on the server.
struct IELTSSpeakingSimulatorView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var speechService: SpeechService
    @EnvironmentObject private var session: UserSession
    @StateObject private var examinerVoice = NarrationPlayer()

    private enum Phase: Equatable {
        case choose
        case part1(Int)
        case prepare
        case talk
        case part3(Int)
        case results
    }

    @State private var setIndex = 0
    @State private var phase: Phase = .choose
    @State private var onlyPart: Int?
    @State private var answers: [String: String] = [:]   // "1-0", "2", "3-1" -> transcript
    @State private var collected = ""                    // Part 2 text gathered across recogniser restarts
    @State private var userStopped = false
    @State private var notes = ""
    @State private var secondsLeft = 0
    @State private var announced: Set<Int> = []
    @State private var talkSeconds = 0
    @State private var reports: [Int: IELTSExaminerReport] = [:]
    @State private var marking: Set<Int> = []
    @State private var markingNote: String?
    @State private var startedAt = Date()
    @State private var recorded = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var sets: [IELTSSpeakingSet] { IELTSObjectiveLibrary.speakingSets }
    private var current: IELTSSpeakingSet { sets[setIndex % sets.count] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch phase {
                case .choose: chooser
                case .part1(let index): questionStep(part: 1, index: index, question: current.part1[index], count: current.part1.count)
                case .prepare: preparation
                case .talk: longTurn
                case .part3(let index): questionStep(part: 3, index: index, question: current.part3[index], count: current.part3.count)
                case .results: results
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle("IELTS Speaking")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(ticker) { _ in tick() }
        .onChange(of: speechService.state) { _, state in continueLongTurnIfNeeded(state) }
        .onDisappear {
            speechService.stop()
            examinerVoice.stop()
        }
    }

    // MARK: - Choose

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("اختبار Speaking كامل")).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text(L("مثل الاختبار الحقيقي: الجزء الأول أسئلة قصيرة عنك، ثم بطاقة الجزء الثاني بدقيقة تحضير ودقيقتين حديث، ثم نقاش الجزء الثالث. يقرأ الممتحن الأسئلة بصوت طبيعي، وتجيب بصوتك."))
                .foregroundStyle(.secondary)
            Picker(LE("الموضوع", "Topic"), selection: $setIndex) {
                ForEach(Array(sets.enumerated()), id: \.offset) { index, item in
                    Text(L(item.themeAr)).tag(index)
                }
            }
            .pickerStyle(.menu)
            InfoCard(title: LfE("الموضوع: %@", "Topic: %@", L(current.themeAr)), systemImage: "quote.bubble.fill") {
                ForEach(current.tipsAr, id: \.self) { Label(L($0), systemImage: "lightbulb") }
            }
            PrimaryButton(title: L("ابدأ الاختبار الكامل (نحو 12 دقيقة)"), systemImage: "play.fill") { begin(only: nil) }
            HStack(spacing: 10) {
                Button(L("الجزء 1 فقط")) { begin(only: 1) }
                Button(L("الجزء 2 فقط")) { begin(only: 2) }
                Button(L("الجزء 3 فقط")) { begin(only: 3) }
            }
            .buttonStyle(.bordered)
            Text(examinerStatus).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var examinerStatus: String {
        IELTSExaminerService.shared.isAvailable
            ? LE("يقيّم المصحّح كل جزء على المعايير الأربعة: الطلاقة والترابط، والمفردات، والقواعد، والنطق. كل جزء يستهلك وحدتين.", "The examiner marks each part on the four criteria: fluency and coherence, vocabulary, grammar and pronunciation. Each part uses two units.")
            : LE("سجّل الدخول ليقيّم المصحّح إجاباتك. بدون تسجيل الدخول تُحفظ إجاباتك دون تقييم.", "Sign in for the examiner to mark your answers. Without signing in, your answers are saved without marking.")
    }

    // MARK: - Part 1 and 3

    private func questionStep(part: Int, index: Int, question: String, count: Int) -> some View {
        let key = "\(part)-\(index)"
        return VStack(alignment: .leading, spacing: 14) {
            AccessibleProgressView(title: LfE("الجزء %@ • السؤال %@ من %@", "Part %@ • Question %@ of %@", "\(part)", "\(index + 1)", "\(count)"),
                                   value: Double(index) / Double(count))
            InfoCard(title: LfE("سؤال الممتحن", "Examiner's question"), systemImage: "person.wave.2.fill") {
                Text(question).font(.title2.bold()).environment(\.layoutDirection, .leftToRight)
                Button(L("أعد السؤال")) { ask(question) }.buttonStyle(.bordered)
            }
            Text(part == 1 ? L("أجب في جملتين إلى أربع جمل: الإجابة، ثم سبب أو مثال.")
                 : L("قدّم رأيًا واضحًا، ثم سببًا ومقارنة أو مثالًا، في نحو دقيقة."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            recorder(key: key)
            PrimaryButton(title: index + 1 < count ? L("السؤال التالي") : L("إنهاء الجزء"), systemImage: "arrow.forward.circle.fill",
                          isDisabled: speechService.state == .listening || (answers[key] ?? "").isEmpty) {
                next(after: part, index: index, count: count)
            }
        }
        .task(id: key) { ask(question) }
    }

    private func recorder(key: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task {
                    if speechService.state == .listening {
                        speechService.stop()
                        answers[key] = speechService.transcript
                    } else {
                        examinerVoice.stop()
                        speechService.resetTranscript()
                        await speechService.start(localeIdentifier: settings.accentVariant.localeIdentifier)
                    }
                }
            } label: {
                Label(speechService.state == .listening ? L("إيقاف الإجابة") : ((answers[key] ?? "").isEmpty ? L("ابدأ الإجابة") : L("أعد الإجابة")),
                      systemImage: speechService.state == .listening ? "stop.circle.fill" : "mic.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            }
            .buttonStyle(.borderedProminent)
            if speechService.state == .listening {
                Text(speechService.transcript.isEmpty ? L("أستمع…") : speechService.transcript)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
            } else if let text = answers[key], !text.isEmpty {
                Text(text).environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel(LfE("إجابتك: %@", "Your answer: %@", text))
            }
        }
        .onChange(of: speechService.transcript) { _, value in
            if speechService.state == .listening { answers[key] = value }
        }
    }

    // MARK: - Part 2

    private var cueCard: some View {
        InfoCard(title: L("بطاقة الجزء الثاني"), systemImage: "rectangle.and.pencil.and.ellipsis") {
            Text(current.cueCard.title).font(.title3.bold()).environment(\.layoutDirection, .leftToRight)
            Text("You should say:").environment(\.layoutDirection, .leftToRight)
            ForEach(current.cueCard.points, id: \.self) { point in
                Text("• \(point)").environment(\.layoutDirection, .leftToRight)
            }
            Text(L(current.cueCard.titleAr)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var preparation: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("الجزء الثاني: دقيقة للتحضير")).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            cueCard
            Text(LfE("بقي %@ ثانية للتحضير", "%@ seconds to prepare", "\(secondsLeft)"))
                .font(.title3.monospacedDigit())
            TextField(L("ملاحظات سريعة (اختياري)"), text: $notes, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...6)
                .environment(\.layoutDirection, .leftToRight)
            PrimaryButton(title: L("أنا جاهز، ابدأ الحديث"), systemImage: "mic.fill") { startTalk() }
        }
    }

    private var longTurn: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("الجزء الثاني: تحدث حتى دقيقتين")).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            cueCard
            Text(LfE("تحدثت %@ ثانية من 120", "%@ of 120 seconds", "\(talkSeconds)"))
                .font(.title3.monospacedDigit())
            if !notes.isEmpty {
                Text(notes).font(.caption).foregroundStyle(.secondary).environment(\.layoutDirection, .leftToRight)
            }
            Text((collected + " " + speechService.transcript).trimmingCharacters(in: .whitespaces))
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
            PrimaryButton(title: L("أنهيت حديثي"), systemImage: "stop.circle.fill") { finishTalk() }
            Text(L("حاول أن تتكلم دقيقة على الأقل. يتوقف التسجيل تلقائيًا عند دقيقتين."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Results

    private var results: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("نتيجة اختبار Speaking")).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if let overall = overallBand {
                Text(String(format: "Band %.1f", overall)).font(.system(size: 44, weight: .bold, design: .rounded))
                Text(L("متوسط الأجزاء المقيّمة، تقدير تدريبي وليس نتيجة رسمية.")).font(.caption).foregroundStyle(.secondary)
            }
            if !marking.isEmpty {
                ProgressView(LE("المصحّح يستمع إلى إجاباتك…", "The examiner is reviewing your answers…"))
            }
            if let markingNote {
                Label(markingNote, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(partsDone, id: \.self) { part in
                if let report = reports[part] {
                    Text(LfE("الجزء %@", "Part %@", "\(part)")).font(.title2.bold())
                    IELTSExaminerReportCard(report: report, isSpeaking: true)
                    if let follow = report.followUp, !follow.isEmpty {
                        Label(LfE("سؤال متابعة للتدرب: %@", "Follow-up to practise: %@", follow), systemImage: "arrow.turn.down.right")
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
            PrimaryButton(title: L("اختبار جديد بموضوع آخر"), systemImage: "arrow.clockwise") {
                setIndex = (setIndex + 1) % sets.count
                reset()
            }
        }
    }

    private var partsDone: [Int] { onlyPart.map { [$0] } ?? [1, 2, 3] }

    private var overallBand: Double? {
        let bands = partsDone.compactMap { reports[$0]?.band }
        guard !bands.isEmpty, marking.isEmpty else { return nil }
        return (bands.reduce(0, +) / Double(bands.count) * 2).rounded(.down) / 2
    }

    // MARK: - Flow

    private func begin(only: Int?) {
        reset()
        onlyPart = only
        startedAt = .now
        switch only {
        case 2: startPreparation()
        case 3: phase = .part3(0)
        default: phase = .part1(0)
        }
    }

    private func reset() {
        speechService.stop()
        examinerVoice.stop()
        answers = [:]
        collected = ""
        notes = ""
        reports = [:]
        marking = []
        markingNote = nil
        recorded = false
        phase = .choose
    }

    private func ask(_ question: String) {
        Task { await examinerVoice.play([.init(speaker: "Examiner", voice: "uk-female", style: "dialogue", text: question)]) }
    }

    private func next(after part: Int, index: Int, count: Int) {
        if index + 1 < count {
            phase = part == 1 ? .part1(index + 1) : .part3(index + 1)
            return
        }
        mark(part: part)
        if part == 1, onlyPart == nil {
            startPreparation()
        } else {
            finishTest()
        }
    }

    private func startPreparation() {
        notes = ""
        secondsLeft = 60
        announced = []
        phase = .prepare
        ask("Now I'm going to give you a topic, and I'd like you to talk about it for one to two minutes. You have one minute to prepare. \(current.cueCard.title)")
    }

    private func startTalk() {
        examinerVoice.stop()
        collected = ""
        userStopped = false
        talkSeconds = 0
        announced = []
        phase = .talk
        Task {
            speechService.resetTranscript()
            await speechService.start(localeIdentifier: settings.accentVariant.localeIdentifier)
        }
    }

    private func finishTalk() {
        userStopped = true
        let last = speechService.transcript
        speechService.stop()
        answers["2"] = (collected + " " + last).trimmingCharacters(in: .whitespaces)
        mark(part: 2)
        if onlyPart == nil {
            phase = .part3(0)
        } else {
            finishTest()
        }
    }

    /// Speech recognition may stop by itself after about a minute; during the long turn it picks up again.
    private func continueLongTurnIfNeeded(_ state: SpeechService.State) {
        guard phase == .talk, !userStopped, state == .idle, talkSeconds < 118 else { return }
        collected = (collected + " " + speechService.transcript).trimmingCharacters(in: .whitespaces)
        Task {
            speechService.resetTranscript()
            await speechService.start(localeIdentifier: settings.accentVariant.localeIdentifier)
        }
    }

    private func tick() {
        switch phase {
        case .prepare:
            secondsLeft = max(0, secondsLeft - 1)
            for point in [30, 10] where secondsLeft == point && !announced.contains(point) {
                announced.insert(point)
                AccessibilityNotification.Announcement(LfE("بقي %@ ثانية", "%@ seconds left", "\(point)")).post()
            }
            if secondsLeft == 0 { startTalk() }
        case .talk:
            talkSeconds += 1
            if talkSeconds == 60 && !announced.contains(60) {
                announced.insert(60)
                AccessibilityNotification.Announcement(LE("مرت دقيقة", "One minute")).post()
            }
            if talkSeconds >= 120 { finishTalk() }
        default:
            break
        }
    }

    private func transcript(for part: Int) -> (question: String, text: String) {
        switch part {
        case 2:
            return (current.cueCard.title + " " + current.cueCard.points.joined(separator: "; "), answers["2"] ?? "")
        default:
            let questions = part == 1 ? current.part1 : current.part3
            let joined = questions.indices.compactMap { index -> String? in
                guard let answer = answers["\(part)-\(index)"], !answer.isEmpty else { return nil }
                return "Q: \(questions[index])\nA: \(answer)"
            }.joined(separator: "\n")
            return (questions.joined(separator: " / "), joined)
        }
    }

    private func mark(part: Int) {
        let (question, text) = transcript(for: part)
        guard IELTSExaminerService.shared.isAvailable, text.split(separator: " ").count >= 8 else {
            if IELTSExaminerService.shared.isAvailable {
                markingNote = L("بعض الإجابات قصيرة جدًا للتقييم. أجب بجمل كاملة.")
            }
            return
        }
        marking.insert(part)
        let seconds = part == 2 ? talkSeconds : 0
        Task {
            switch await IELTSExaminerService.shared.markSpeaking(text, part: part, question: question, seconds: seconds) {
            case .success(let report): reports[part] = report
            case .failure(let error):
                markingNote = error == .limit
                    ? L("بلغت حد التقييم اليوم. إجاباتك محفوظة في التدريب.")
                    : LE("تعذر الوصول إلى المصحّح لبعض الأجزاء.", "The examiner could not be reached for some parts.")
            }
            marking.remove(part)
            if phase == .results { record() }
        }
    }

    private func finishTest() {
        speechService.stop()
        examinerVoice.stop()
        phase = .results
        if marking.isEmpty { record() }
    }

    /// One practice session per test, using the examiner's bands (only once marking has finished).
    private func record() {
        guard !recorded, marking.isEmpty else { return }
        recorded = true
        let bands = partsDone.compactMap { reports[$0]?.band }
        guard !bands.isEmpty else { return }
        let average = bands.reduce(0, +) / Double(bands.count)
        let minutes = min(20, max(1, Int(Date().timeIntervalSince(startedAt) / 60)))
        if let overall = overallBand {
            AccessibilityNotification.Announcement(LfE("تقدير Speaking Band %@", "Speaking band %@", String(format: "%.1f", overall))).post()
        }
        Task {
            await container.progressRepository.recordPracticeSession(.init(
                id: UUID().uuidString,
                domain: .speaking,
                sourceID: "ielts-speaking-\(current.id)-\(onlyPart.map(String.init) ?? "full")",
                titleAr: "IELTS Speaking",
                level: session.selectedLevel,
                score: IELTSBandSixEngine.practicePerformance(forEstimatedBand: average),
                minutes: minutes,
                createdAt: .now,
                details: partsDone.compactMap { reports[$0] }.flatMap(\.priorities).prefix(4).map { $0 }
            ))
            await container.learningMemoryRepository.recordExamAttempt(.init(
                id: UUID().uuidString,
                track: .ieltsSpeaking,
                score: IELTSBandSixEngine.practicePerformance(forEstimatedBand: average),
                answered: partsDone.count,
                correct: bands.filter { $0 >= 6 }.count,
                createdAt: .now,
                notesAr: [String(format: "Band %.1f", average)]
            ))
        }
    }
}
