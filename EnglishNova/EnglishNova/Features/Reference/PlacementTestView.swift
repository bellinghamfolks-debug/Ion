import Charts
import SwiftUI

@MainActor
final class AdaptivePlacementViewModel: ObservableObject {
    enum Phase: Equatable { case intro, questions, speaking, writing, results }
    enum SpeakingStage: Equatable { case readAloud, answer, rating, done }

    @Published var phase: Phase = .intro
    @Published var currentQuestion: PlacementQuestion?
    @Published var selectedAnswer = ""
    @Published var answeredCount = 0
    @Published var progress = 0.0
    @Published var playsLeft = 2
    @Published var hasListened = false
    @Published var includeSpeaking = true
    @Published var includeWriting = true

    // Speaking
    @Published var speakingStage: SpeakingStage = .readAloud
    @Published var readAloudScore: Double?
    @Published var speakingResult: PlacementProductiveResult?

    // Writing
    @Published var writingText = ""
    @Published var writingSecondsLeft = 360
    @Published var isRatingWriting = false
    @Published var writingResult: PlacementProductiveResult?
    @Published var productiveError: String?

    // Results
    @Published var result: PlacementResult?
    @Published var report: PlacementReport?
    @Published var reportError: String?
    @Published var isLoadingReport = false
    @Published var saved = false

    private(set) var engine: AdaptivePlacementEngine
    private var startedAt = Date()
    private var readAloudLevel: CEFRLevel?
    private var writingTimer: Timer?
    let startingLevel: CEFRLevel

    init(startingLevel: CEFRLevel = .a1) {
        self.startingLevel = startingLevel
        engine = AdaptivePlacementEngine(questions: PlacementQuestionBank.all, startingLevel: startingLevel)
    }

    var estimatedLevel: CEFRLevel { AdaptivePlacementEngine.level(forAbility: engine.ability) }
    var canRate: Bool { PlacementService.shared.isAvailable }

    // MARK: Multiple choice

    func begin() {
        startedAt = .now
        phase = .questions
        loadNext()
    }

    func answer() {
        guard let question = currentQuestion, !selectedAnswer.isEmpty else { return }
        engine.submit(question: question, selectedAnswer: selectedAnswer)
        advance()
    }

    func dontKnow() {
        guard let question = currentQuestion else { return }
        engine.submitDontKnow(question: question)
        advance()
    }

    func usePlay() -> Bool {
        guard playsLeft > 0 else { return false }
        playsLeft -= 1
        hasListened = true
        return true
    }

    private func advance() {
        answeredCount = engine.responses.count
        progress = engine.progress
        if engine.shouldFinish {
            finishQuestions()
        } else {
            loadNext()
        }
    }

    private func loadNext() {
        selectedAnswer = ""
        playsLeft = 2
        hasListened = false
        currentQuestion = engine.nextQuestion()
        if currentQuestion == nil {
            finishQuestions()
        } else {
            AccessibilityNotification.Announcement(LfE("السؤال %@", "Question %@", "\(engine.responses.count + 1)")).post()
        }
    }

    private func finishQuestions() {
        currentQuestion = nil
        FeedbackSoundEngine.shared.play(.success)
        if includeSpeaking {
            phase = .speaking
        } else if includeWriting && canRate {
            startWriting()
        } else {
            finish()
        }
    }

    // MARK: Speaking

    var speakingTask: PlacementProductiveTasks.Speaking { PlacementProductiveTasks.speaking(for: estimatedLevel) }

    func finishReadAloud(transcript: String, seconds: Double) {
        let outcome = PlacementProductiveTasks.readAloudLevel(target: speakingTask.readAloud, recognised: transcript,
                                                              seconds: seconds, estimated: estimatedLevel)
        readAloudScore = outcome.score
        readAloudLevel = outcome.level
        speakingStage = .answer
    }

    func finishSpokenAnswer(transcript: String) async {
        let fallback = PlacementProductiveResult(
            level: readAloudLevel ?? estimatedLevel, score: readAloudScore ?? 0,
            feedbackAr: LE("قُدّر مستوى التحدّث من القراءة بصوت عالٍ.", "Your speaking level was estimated from reading aloud."),
            detail: ["readAloud": "\(Int(((readAloudScore ?? 0) * 100).rounded()))%"])
        guard canRate, transcript.split(separator: " ").count >= 3 else {
            speakingResult = fallback
            speakingStage = .done
            return
        }
        speakingStage = .rating
        switch await PlacementService.shared.rate(transcript, task: speakingTask.questionEn, spoken: true, estimated: estimatedLevel) {
        case .success(let rating):
            var detail = rating.detail
            detail["readAloud"] = fallback.detail["readAloud"]
            speakingResult = PlacementProductiveResult(level: CEFRLevel(rawValue: rating.level) ?? fallback.level,
                                                      score: rating.score, feedbackAr: rating.feedbackAr, detail: detail)
        case .failure:
            speakingResult = fallback
        }
        speakingStage = .done
        AccessibilityNotification.Announcement(LfE("مستوى التحدّث %@", "Speaking level %@", speakingResult?.level.rawValue ?? "")).post()
    }

    func skipSpeaking() {
        speakingResult = nil
        leaveSpeaking()
    }

    func leaveSpeaking() {
        if includeWriting && canRate { startWriting() } else { finish() }
    }

    // MARK: Writing

    var writingTask: PlacementProductiveTasks.Writing { PlacementProductiveTasks.writing(for: estimatedLevel) }
    var writingWords: Int { writingText.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count }

    private func startWriting() {
        phase = .writing
        writingSecondsLeft = 360
        writingTimer?.invalidate()
        writingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard phase == .writing, !isRatingWriting else { return }
        writingSecondsLeft -= 1
        if [120, 60].contains(writingSecondsLeft) {
            AccessibilityNotification.Announcement(LfE("بقيت %@ دقيقة للكتابة", "%@ minute(s) left to write", "\(writingSecondsLeft / 60)")).post()
        }
        if writingSecondsLeft <= 0 {
            writingTimer?.invalidate()
            AccessibilityNotification.Announcement(LE("انتهى الوقت", "Time is up")).post()
            Task { await submitWriting() }
        }
    }

    func submitWriting() async {
        writingTimer?.invalidate()
        guard !isRatingWriting else { return }
        guard writingWords >= 3 else { finish(); return }
        isRatingWriting = true
        productiveError = nil
        switch await PlacementService.shared.rate(writingText, task: writingTask.taskEn, spoken: false, estimated: estimatedLevel) {
        case .success(let rating):
            writingResult = PlacementProductiveResult(level: CEFRLevel(rawValue: rating.level) ?? estimatedLevel,
                                                     score: rating.score, feedbackAr: rating.feedbackAr, detail: rating.detail)
        case .failure(let error):
            productiveError = CoachService.message(for: error)
        }
        isRatingWriting = false
        finish()
    }

    func skipWriting() {
        writingTimer?.invalidate()
        finish()
    }

    // MARK: Results

    private func finish() {
        guard phase != .results else { return }
        var value = engine.result(startedAt: startedAt)
        value.speaking = speakingResult
        value.writing = writingResult
        result = value
        phase = .results
        AccessibilityNotification.Announcement(LfE("انتهى الاختبار. مستواك المقترح %@", "Test finished. Suggested level %@",
                                                   value.recommendedLevel.rawValue)).post()
        FeedbackSoundEngine.shared.play(.milestone)
    }

    /// Saved as soon as the result appears: the history, the result and the record on the server.
    func save(using container: AppContainer) async {
        guard let result, !saved else { return }
        saved = true
        await container.progressRepository.savePlacementResult(result)
        await PlacementService.shared.record(result)
        if container.accountService.isAuthenticated {
            _ = await container.progressSyncService.push(showFeedback: false)
        }
    }

    func loadReport(goal: String) async {
        guard let result, report == nil, !isLoadingReport, canRate else { return }
        isLoadingReport = true
        switch await PlacementService.shared.report(for: result, goal: goal) {
        case .success(let value): report = value
        case .failure(let error): reportError = CoachService.message(for: error)
        }
        isLoadingReport = false
    }

    struct Mistake: Identifiable {
        let question: PlacementQuestion
        let response: PlacementResponse
        var id: String { question.id }
    }

    var mistakes: [Mistake] {
        let byID = Dictionary(uniqueKeysWithValues: PlacementQuestionBank.all.map { ($0.id, $0) })
        return (result?.responses ?? []).filter { !$0.wasCorrect }.compactMap { response in
            byID[response.questionID].map { Mistake(question: $0, response: response) }
        }
    }
}

struct PlacementTestView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var speech: SpeechService
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: AdaptivePlacementViewModel
    @StateObject private var narrator = NarrationPlayer()
    @State private var history: [PlacementHistoryEntry] = []
    @State private var comparison: ProgressMeasure.Comparison?
    @State private var applied = false
    /// The level the app moved the learner to after this test.
    @State private var movedTo: CEFRLevel?
    @State private var fromPlan = false

    init(startingLevel: CEFRLevel = .a1) {
        _model = StateObject(wrappedValue: AdaptivePlacementViewModel(startingLevel: startingLevel))
    }

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case .questions:
                if let question = model.currentQuestion { questionView(question) } else { ProgressView() }
            case .speaking: speakingView
            case .writing: writingView
            case .results:
                if let result = model.result { resultView(result) }
            }
        }
        .screenBackground()
        .diagnosticsScreen("Placement")
        .navigationTitle(L("اختبار تحديد المستوى"))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { narrator.stop(); speech.stop() }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("اختبار تحديد المستوى", "Placement test")).font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(LE("يتكيّف الاختبار مع إجاباتك: كل إجابة صحيحة تجعل السؤال التالي أصعب، وكل خطأ يجعله أسهل، حتى يتأكد من مستواك. يستغرق عادة من 10 إلى 15 دقيقة.",
                        "The test adapts to you: each right answer makes the next question harder and each wrong one easier, until it is sure of your level. It usually takes 10 to 15 minutes."))
                InfoCard(title: LE("ما يتضمنه", "What it includes"), systemImage: "list.bullet.rectangle") {
                    Label(LE("من 15 إلى 25 سؤالًا في المفردات والقواعد والقراءة والاستماع والتواصل.", "15 to 25 questions on vocabulary, grammar, reading, listening and communication."), systemImage: "checklist")
                    Label(LE("إذا لم تعرف الإجابة فاختر «لا أعرف» بدل التخمين؛ هذا يجعل النتيجة أدق.", "If you don't know, choose “I don't know” instead of guessing; it makes the result more accurate."), systemImage: "questionmark.circle")
                    Label(LE("مقاطع الاستماع تُسمع مرتين كحد أقصى، كما في الاختبارات الحقيقية.", "Listening clips can be played twice at most, as in real exams."), systemImage: "headphones")
                    Label(LE("لن تظهر الإجابات الصحيحة أثناء الاختبار، وستراجعها كلها في النهاية.", "Correct answers are not shown during the test; you review them all at the end."), systemImage: "eye.slash")
                }
                Toggle(LE("قسم التحدّث (دقيقتان تقريبًا)", "Speaking part (about 2 minutes)"), isOn: $model.includeSpeaking)
                Toggle(LE("قسم الكتابة (حتى 6 دقائق)", "Writing part (up to 6 minutes)"), isOn: $model.includeWriting)
                    .disabled(!model.canRate)
                if !model.canRate {
                    Text(LE("قسم الكتابة وتقرير المدرّب يحتاجان تسجيل الدخول.", "The writing part and the coach's report need you to sign in."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text(LfE("سنبدأ قرب مستوى %@ بحسب مستواك الحالي.", "We will start around %@, based on your current level.", model.startingLevel.rawValue))
                    .font(.footnote).foregroundStyle(.secondary)
                PrimaryButton(title: LE("ابدأ الاختبار", "Start the test"), systemImage: "play.fill") { model.begin() }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    // MARK: Questions

    private func questionView(_ question: PlacementQuestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AccessibleProgressView(
                    title: LfE("السؤال %@، والاختبار يتكيّف مع إجاباتك", "Question %@; the test adapts to your answers", "\(model.answeredCount + 1)"),
                    value: model.progress)
                Label(L(question.skill.titleAr), systemImage: question.skill.systemImage)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                if let promptAr = question.promptAr { Text(promptAr).font(.headline) }
                SpokenEnglish(question.prompt)
                    .font(.title2.bold())
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityAddTraits(.isHeader)

                if let speechText = question.speechText {
                    Button {
                        guard model.usePlay() else { return }
                        Task { await narrator.say(speechText, voice: voice(for: question), style: "normal") }
                    } label: {
                        Label(model.playsLeft == 2 ? LE("استمع إلى المقطع", "Play the clip")
                                                   : LfE("استمع مرة أخرى (بقي %@)", "Play again (%@ left)", "\(model.playsLeft)"),
                              systemImage: "speaker.wave.2.fill")
                            .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.playsLeft == 0 || narrator.isPlaying)
                    .accessibilityHint(LE("يمكن تشغيل المقطع مرتين كحد أقصى", "The clip can be played twice at most"))
                    .accessibilityIdentifier("placement.play")
                    if !model.hasListened {
                        Text(LE("استمع أولًا، ثم اختر الإجابة.", "Listen first, then choose an answer."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                ForEach(question.choices, id: \.self) { choice in
                    Button {
                        model.selectedAnswer = choice
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: model.selectedAnswer == choice ? "checkmark.circle.fill" : "circle")
                                .accessibilityHidden(true)
                            Text(choice)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .environment(\.layoutDirection, ArabicText.contains(choice) ? .rightToLeft : .leftToRight)
                        }
                        .padding(.vertical, 8)
                        .frame(minHeight: AppTheme.minimumTapHeight)
                    }
                    .buttonStyle(.bordered)
                    .disabled(question.speechText != nil && !model.hasListened)
                    .accessibilityLabel(choice)
                    .accessibilityAddTraits(model.selectedAnswer == choice ? .isSelected : [])
                    .accessibilityIdentifier("placement.choice")
                }

                PrimaryButton(title: LE("التالي", "Next"), systemImage: "arrow.forward.circle.fill",
                              isDisabled: model.selectedAnswer.isEmpty) { model.answer() }
                Button {
                    model.dontKnow()
                } label: {
                    Label(LE("لا أعرف", "I don't know"), systemImage: "questionmark.circle")
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)
                .accessibilityHint(LE("أصدق من التخمين ويجعل النتيجة أدق", "More honest than guessing, and makes the result more accurate"))
                .accessibilityIdentifier("placement.dontKnow")
            }
            .padding(AppTheme.screenPadding)
        }
    }

    private func voice(for question: PlacementQuestion) -> String {
        // Different accents across the test, as in real exams (stable for each item).
        let voices = ["us-female", "uk-male", "us-male", "uk-female"]
        let sum = question.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return voices[sum % voices.count]
    }

    // MARK: Speaking

    private var speakingView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("قسم التحدّث", "Speaking")).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                switch model.speakingStage {
                case .readAloud:
                    Text(LE("1 من 2: اقرأ الجملة التالية بصوت واضح.", "1 of 2: read this sentence aloud clearly."))
                    SpokenEnglish(model.speakingTask.readAloud)
                        .font(.title2.bold())
                        .environment(\.layoutDirection, .leftToRight)
                    recordButton { transcript, seconds in model.finishReadAloud(transcript: transcript, seconds: seconds) }
                case .answer:
                    Text(LE("2 من 2: أجب عن السؤال بجملتين أو ثلاث.", "2 of 2: answer the question in two or three sentences."))
                    Text(model.speakingTask.questionAr).font(.headline)
                    SpokenEnglish(model.speakingTask.questionEn)
                        .font(.title2.bold())
                        .environment(\.layoutDirection, .leftToRight)
                    recordButton { transcript, _ in Task { await model.finishSpokenAnswer(transcript: transcript) } }
                case .rating:
                    ProgressView(LE("يقيّم الممتحن إجابتك…", "The examiner is rating your answer…"))
                case .done:
                    if let result = model.speakingResult {
                        InfoCard(title: LfE("مستوى التحدّث: %@", "Speaking level: %@", result.level.rawValue), systemImage: "waveform") {
                            Text(result.feedbackAr)
                        }
                    }
                    PrimaryButton(title: LE("متابعة", "Continue"), systemImage: "arrow.forward.circle.fill") { model.leaveSpeaking() }
                }
                if model.speakingStage == .readAloud || model.speakingStage == .answer {
                    Button(LE("تخطَّ قسم التحدّث", "Skip the speaking part")) {
                        speech.stop()
                        model.skipSpeaking()
                    }
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    private func recordButton(onFinish: @escaping (String, Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                toggleRecording(onFinish: onFinish)
            } label: {
                Label(speech.state == .listening ? LE("انتهيت، أوقف التسجيل", "Done, stop recording") : LE("ابدأ التسجيل", "Start recording"),
                      systemImage: speech.state == .listening ? "stop.circle.fill" : "mic.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityHint(LE("النقر المزدوج بإصبعين يبدأ التسجيل أو يوقفه", "A two-finger double-tap starts or stops recording"))
            .accessibilityAction(.magicTap) { toggleRecording(onFinish: onFinish) }
            if !speech.transcript.isEmpty {
                SpokenEnglish(speech.transcript)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel(LfE("ما سُمع: %@", "Heard: %@", speech.transcript))
            }
            if case .failed(let message) = speech.state {
                Text(message).font(.footnote).foregroundStyle(.red)
            }
        }
    }

    private func toggleRecording(onFinish: @escaping (String, Double) -> Void) {
        if speech.state == .listening {
            let seconds = speech.elapsedTime
            speech.stop()
            Task {
                // Let the recogniser deliver its final words.
                try? await Task.sleep(nanoseconds: 700_000_000)
                onFinish(speech.transcript, seconds)
                speech.resetTranscript()
            }
        } else {
            narrator.stop()
            Task { await speech.start() }
        }
    }

    // MARK: Writing

    private var writingView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(LE("قسم الكتابة", "Writing")).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text(model.writingTask.taskAr).font(.headline)
                SpokenEnglish(model.writingTask.taskEn)
                    .environment(\.layoutDirection, .leftToRight)
                LabeledContent(LE("الوقت المتبقي", "Time left"),
                               value: String(format: "%d:%02d", max(0, model.writingSecondsLeft) / 60, max(0, model.writingSecondsLeft) % 60))
                TextEditor(text: $model.writingText)
                    .frame(minHeight: 200)
                    .padding(8)
                    .background(.background, in: RoundedRectangle(cornerRadius: 12))
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel(LE("إجابتك بالإنجليزية", "Your answer in English"))
                LabeledContent(LE("عدد الكلمات", "Words"),
                               value: LfE("%@ من نحو %@", "%@ of about %@", "\(model.writingWords)", "\(model.writingTask.minimumWords)"))
                if model.isRatingWriting {
                    ProgressView(LE("يقيّم الممتحن كتابتك…", "The examiner is rating your writing…"))
                }
                PrimaryButton(title: LE("سلّم الكتابة", "Submit writing"), systemImage: "paperplane.fill",
                              isLoading: model.isRatingWriting, isDisabled: model.writingWords < 3) {
                    Task { await model.submitWriting() }
                }
                Button(LE("تخطَّ قسم الكتابة", "Skip the writing part")) { model.skipWriting() }
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
            }
            .padding(AppTheme.screenPadding)
        }
    }

    // MARK: Results

    private func resultView(_ result: PlacementResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 6) {
                    Text(LfE("مستواك المقترح: %@", "Suggested level: %@", result.recommendedLevel.rawValue))
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(L(result.recommendedLevel.titleAr)).font(.title2)
                    Text(LfE("ثقة التقدير %@٪ • %@ سؤالًا • %@ دقيقة", "Confidence %@% • %@ questions • %@ min",
                             "\(Int((result.confidence * 100).rounded()))", "\(result.responses.count)", "\(result.durationMinutes ?? 1)"))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)

                if model.saved {
                    Label(LE("حُفظت النتيجة تلقائيًا", "The result was saved automatically"), systemImage: "checkmark.icloud.fill")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                InfoCard(title: LE("مستوى كل مهارة", "Level of each skill"), systemImage: "chart.bar.xaxis") {
                    ForEach(result.skills) { skill in
                        AccessibleProgressView(
                            title: LfE("%@: %@ • %@٪ من %@ أسئلة", "%@: %@ • %@% of %@ questions",
                                       L(skill.skill.titleAr), skill.level?.rawValue ?? "—",
                                       "\(Int((skill.score * 100).rounded()))", "\(skill.answered)"),
                            value: skill.score)
                    }
                    if let speaking = result.speaking {
                        LabeledContent(LE("التحدّث", "Speaking"), value: speaking.level.rawValue)
                        Text(speaking.feedbackAr).font(.footnote).foregroundStyle(.secondary)
                    }
                    if let writing = result.writing {
                        LabeledContent(LE("الكتابة", "Writing"), value: writing.level.rawValue)
                        Text(writing.feedbackAr).font(.footnote).foregroundStyle(.secondary)
                        if let correction = writing.detail["correction"], !correction.isEmpty {
                            Text(LfE("تصحيح مقترح: %@", "Suggested correction: %@", correction))
                                .font(.footnote).environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    if let error = model.productiveError {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if let strongest = result.strongest, let weakest = result.weakest, strongest.skill != weakest.skill {
                    InfoCard(title: LE("قوتك وما يحتاج تركيزًا", "Your strength and your focus"), systemImage: "scope") {
                        Label(LfE("أقوى مهارة: %@", "Strongest: %@", L(strongest.skill.titleAr)), systemImage: "star.fill")
                        Label(LfE("تحتاج تركيزًا: %@", "Needs focus: %@", L(weakest.skill.titleAr)), systemImage: "target")
                    }
                }

                coachReport

                if let movedTo {
                    InfoCard(title: LfE("انتقلت إلى %@", "You moved up to %@", movedTo.rawValue), systemImage: "flag.checkered", tint: AppTheme.success) {
                        Text(LE("أيامك القادمة ودروسك من مستواك الجديد، ونُبقي مراجعة ما سبق.", "Your next days and lessons are at your new level, and we keep reviewing what came before."))
                    }
                } else if fromPlan, result.recommendedLevel.rawValue <= session.selectedLevel.rawValue {
                    InfoCard(title: LfE("نكمل في %@", "We go on at %@", session.selectedLevel.rawValue), systemImage: "arrow.forward.circle.fill") {
                        Text(LE("أيامك القادمة تركز على ما أظهره الاختبار، ولا تحتاج إلى اختيار شيء.", "Your next days work on what the test showed. You don't need to choose anything."))
                    }
                } else { applyCard(result) }

                if !model.mistakes.isEmpty {
                    InfoCard(title: LfE("راجع أخطاءك (%@)", "Review your mistakes (%@)", "\(model.mistakes.count)"), systemImage: "arrow.uturn.backward") {
                        ForEach(model.mistakes) { item in
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(LfE("إجابتك: %@", "Your answer: %@", item.response.dontKnow == true ? LE("لا أعرف", "I don't know") : item.response.selectedAnswer))
                                    Text(LfE("الصحيح: %@", "Correct: %@", item.question.answer)).bold()
                                    Text(item.question.explanationAr).font(.footnote).foregroundStyle(.secondary)
                                }
                            } label: {
                                Text(item.question.prompt).environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }
                }

                comparisonCard
                historyCard

                Text(LE("هذا تقدير تعليمي يعتمد على إجاباتك، وليس شهادة رسمية لمستواك.", "This is a learning estimate based on your answers, not an official certificate."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(AppTheme.screenPadding)
        }
        .task {
            let before = session.selectedLevel, first = await container.progressRepository.snapshot()
            await model.save(using: container)
            if first.placementHistory.isEmpty, first.lessons.values.allSatisfy({ $0.completedAt == nil }) {
                // The first test of a new learner decides where the course begins.
                await apply(result)
            } else {
                await DayPlanStore.shared.refresh(container)
                fromPlan = DayPlanStore.shared.plan?.steps.contains { $0.item.kind == .levelTest } ?? false
                if session.selectedLevel != before { movedTo = session.selectedLevel }
            }
            let progress = await container.progressRepository.snapshot()
            history = progress.placementHistory
            comparison = ProgressMeasure.compare(progress, cards: await container.vocabularyRepository.allCards())
            await model.loadReport(goal: settings.selectedLearningPathway.rawValue)
        }
    }

    @ViewBuilder
    private var coachReport: some View {
        if let report = model.report {
            InfoCard(title: LE("تقرير مدرّبك", "Your coach's report"), systemImage: "sparkles", tint: AppTheme.accentTeal) {
                Text(report.summary)
                if !report.strengths.isEmpty {
                    Text(LE("نقاط القوة", "Strengths")).font(.headline)
                    ForEach(report.strengths, id: \.self) { Label($0, systemImage: "checkmark.circle") }
                }
                if !report.weaknesses.isEmpty {
                    Text(LE("ما تعمل عليه", "What to work on")).font(.headline)
                    ForEach(report.weaknesses, id: \.self) { Label($0, systemImage: "target") }
                }
                if !report.plan.isEmpty {
                    Text(LE("خطة أول أسبوعين", "Your first two weeks")).font(.headline)
                    ForEach(report.plan) { day in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(day.day): \(day.focus)").font(.subheadline.bold())
                            Text(day.activity).font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if !report.skip.isEmpty { Text(report.skip).font(.footnote) }
            }
        } else if model.isLoadingReport {
            InfoCard(title: LE("تقرير مدرّبك", "Your coach's report"), systemImage: "sparkles", tint: AppTheme.accentTeal) {
                ProgressView(LE("مدرّبك يكتب تقريرك…", "Your coach is writing your report…"))
            }
        } else if let error = model.reportError {
            InfoCard(title: LE("تقرير مدرّبك", "Your coach's report"), systemImage: "sparkles", tint: AppTheme.accentTeal) {
                Text(error).font(.footnote)
            }
        }
    }

    private func apply(_ result: PlacementResult) async {
        session.selectedLevel = result.recommendedLevel
        await session.save()
        await container.progressRepository.setTestedOutLevels(Array(CEFRLevel.allCases.prefix(AdaptivePlacementEngine.index(of: result.recommendedLevel))))
        if container.accountService.isAuthenticated { _ = await container.progressSyncService.push(showFeedback: false) }
        applied = true
        AccessibilityNotification.Announcement(LfE("أصبح مستواك %@", "Your level is now %@", result.recommendedLevel.rawValue)).post()
        await DayPlanStore.shared.refresh(container)
    }

    private func applyCard(_ result: PlacementResult) -> some View {
        let below = Array(CEFRLevel.allCases.prefix(AdaptivePlacementEngine.index(of: result.recommendedLevel)))
        return InfoCard(title: LE("ابدأ من مستواك", "Start at your level"), systemImage: "flag.checkered") {
            if below.isEmpty {
                Text(LE("ستبدأ من أول المنهج.", "You will start from the beginning of the course."))
            } else {
                Text(LfE("ستُعلَّم دروس المستويات %@ في المسار على أنك تجاوزتها، وتبقى مفتوحة للمراجعة.",
                         "Lessons in %@ will be marked as passed in your path and stay open for review.",
                         below.map(\.rawValue).joined(separator: "، ")))
                    .font(.footnote)
            }
            PrimaryButton(title: applied ? LE("طُبّق المستوى", "Level applied")
                                         : LfE("ابدأ من مستوى %@", "Start at %@", result.recommendedLevel.rawValue),
                          systemImage: applied ? "checkmark.seal.fill" : "arrow.forward.circle.fill",
                          isDisabled: applied) {
                Task { await apply(result) }
            }
            .accessibilityIdentifier("placement.apply")
            if !applied {
                Button(LE("ارجع دون تغيير مستواي", "Go back without changing my level")) { dismiss() }
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
            }
        }
    }

    private func skillTitle(_ id: String) -> String {
        switch id {
        case "speaking": return AdvancedSkillDomain.speaking.titleAr
        case "writing": return AdvancedSkillDomain.writing.titleAr
        default: return LanguageSkill(rawValue: id).map { L($0.titleAr) } ?? id
        }
    }

    /// This test against the one before it, and the study between the two.
    @ViewBuilder
    private var comparisonCard: some View {
        if let value = comparison {
            InfoCard(title: LE("ماذا تغيّر منذ آخر قياس؟", "What changed since your last test?"), systemImage: "arrow.left.arrow.right", tint: AppTheme.gold) {
                Text(value.before.level == value.after.level
                     ? LfE("مستواك العام ما زال %@.", "Your overall level is still %@.", value.after.level.rawValue)
                     : LfE("مستواك العام من %@ إلى %@.", "Your overall level went from %@ to %@.", value.before.level.rawValue, value.after.level.rawValue)).font(.headline)
                ForEach(value.skills) { skill in
                    Text(skillTitle(skill.id) + ": " + (skill.before == skill.after ? LfE("ثابتة عند %@", "steady at %@", skill.after) : LfE("من %@ إلى %@", "from %@ to %@", skill.before, skill.after)))
                }
                Text(LfE("بين الاختبارين: %@ دقيقة دراسة، و%@ من الدروس، و%@ من الكلمات الجديدة التي ثبتت.", "Between the tests: %@ minutes of study, %@ lessons and %@ new words that stuck.",
                         "\(value.minutes)", "\(value.lessons)", "\(value.newWords)"))
                if value.after.ability <= value.before.ability {
                    Text(LE("لم يرتفع القياس هذه المرة. أكثر ما يرفعه الكتابة من الذاكرة والكلام؛ فلا تتخطَّ خطواتهما في أيامك.", "The result didn't go up this time. Writing from memory and speaking raise it most, so don't skip their steps in your days."))
                }
            }
        }
    }

    @ViewBuilder
    private var historyCard: some View {
        if history.count >= 2 {
            InfoCard(title: LE("تقدّمك عبر الاختبارات", "Your progress across tests"), systemImage: "chart.line.uptrend.xyaxis") {
                Chart(history) { entry in
                    LineMark(x: .value("date", entry.date), y: .value("level", entry.ability))
                    PointMark(x: .value("date", entry.date), y: .value("level", entry.ability))
                        .annotation(position: .top) { Text(entry.level.rawValue).font(.caption2) }
                }
                .chartYScale(domain: 0...5)
                .chartYAxis {
                    AxisMarks(values: [0, 1, 2, 3, 4, 5]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let index = value.as(Int.self), CEFRLevel.allCases.indices.contains(index) {
                                Text(CEFRLevel.allCases[index].rawValue)
                            }
                        }
                    }
                }
                .frame(height: 180)
                .accessibilityHidden(true)
                ForEach(history.reversed()) { entry in
                    LabeledContent(entry.date.formatted(date: .abbreviated, time: .omitted), value: entry.level.rawValue)
                }
            }
        }
    }
}

private enum ArabicText {
    static func contains(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0600...0x06FF).contains(Int($0.value)) }
    }
}
