import SwiftUI

struct LessonPlayerView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: LessonPlayerViewModel
    @State private var showExitConfirm = false
    /// The lesson is saved as soon as its result appears, so leaving with Back never loses it.
    @State private var resultSaved = false
    @State private var halfSaved = false
    @State private var saidResumed = false
    @State private var explainConcept: ExplainConcept?

    private struct ExplainConcept: Identifiable {
        let id = UUID()
        let text: String
    }

    /// `part` 1 stops in the middle of the lesson; anything else goes on to the end. Either way it starts from where it was left.
    init(lesson: Lesson, part: Int? = nil) {
        _model = StateObject(wrappedValue: LessonPlayerViewModel(lesson: lesson, place: LessonPlaces.place(lesson.id), keepsPlace: true, stopsAtHalf: part == 1))
    }

    var body: some View {
        VStack(spacing: 16) {
            if model.phase == .lesson {
                AccessibleProgressView(title: L("تقدّم الدرس"), value: model.progress)
                    .padding(.horizontal)
                if let position = stepLabel {
                    Text(position)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if model.suggestsBreak { breakBanner }
                        if model.isRetry { retryBanner }
                        Text(model.current.displayPrompt)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        if let prompt = model.current.promptEn, !prompt.isEmpty {
                            Text(prompt).font(.title3).environment(\.layoutDirection, .leftToRight)
                        }
                        ExerciseRenderer(exercise: model.current, selectedAnswer: $model.selectedAnswer, arrangedTokens: $model.arrangedTokens)
                        if model.answered && !isInformational { feedback }
                    }
                    .padding(AppTheme.screenPadding)
                }
                actionButton
            } else if model.phase == .half {
                halfway
                    .task { await saveHalf() }
            } else {
                result
                    .task { await saveResult() }
            }
        }
        .screenBackground()
        .diagnosticsScreen("Lesson")
        .microphone(container.speechService, question: model.currentIndex, answered: model.answered)
        .navigationTitle(LE(model.lesson.titleAr, model.lesson.titleEn))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(model.phase == .lesson)
        .toolbar {
            if model.phase == .lesson {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showExitConfirm = true } label: { Label(L("خروج"), systemImage: "xmark") }
                        .accessibilityLabel(L("الخروج من الدرس"))
                }
            }
        }
        .alert(L("الخروج من الدرس؟"), isPresented: $showExitConfirm) {
            Button(L("أكمل الدرس"), role: .cancel) {}
            Button(L("خروج"), role: .destructive) { dismiss() }
        } message: {
            Text(LE("مكانك محفوظ. حين تعود تكمل من السؤال نفسه.", "Your place is saved. When you come back you go on from the same question."))
        }
        .sheet(item: $explainConcept) { concept in
            NavigationStack {
                ExplainView(initialConcept: concept.text)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button(L("إغلاق")) { explainConcept = nil } }
                    }
            }
        }
        .accessibilityAction(.magicTap) { replayAudio() }
        .accessibilityAction(.escape) {
            if model.phase == .lesson { showExitConfirm = true } else { dismiss() }
        }
        .onAppear {
            Task { await container.vocabularyRepository.add(words: model.lesson.vocabulary) }
            // Natural voice: fetch this lesson's sentences and words ahead of time.
            // Exercises without their own audio text play the answer (English answers only).
            let answers = model.lesson.exercises.map(\.answer)
                .filter { $0.range(of: #"[\x{0600}-\x{06FF}]"#, options: .regularExpression) == nil }
            let spoken = model.lesson.exercises.compactMap { $0.speechText ?? $0.promptEn } + answers
                + model.lesson.vocabulary.flatMap { [$0.english, $0.example] }
            container.textToSpeech.prefetch(spoken)
            let lessonID = model.lesson.id
            let source = LE(model.lesson.titleAr, model.lesson.titleEn)
            let memory = container.learningMemoryRepository
            model.onMistake = { exercise, response in
                let mistake = LessonMistakeFactory.make(lessonID: lessonID, source: source, exercise: exercise, response: response)
                Task { await memory.recordMistake(mistake) }
            }
        }
        .onChange(of: model.phase) { _, phase in
            if phase == .result {
                LessonDuration.record(lesson: model.lesson, seconds: StudyClock.now.timeIntervalSince(model.startedAt))
            }
        }
        .task(id: "stall-\(model.currentIndex)") {
            try? await Task.sleep(nanoseconds: 150_000_000_000)
            if !Task.isCancelled, model.phase == .lesson { model.noteStall() }
        }
        .task(id: model.currentIndex) {
            if model.phase == .lesson, model.resumed, !saidResumed {
                saidResumed = true
                AccessibilityNotification.Announcement(LE("نكمل من حيث توقفت.", "Going on from where you stopped.")).post()
            } else if model.phase == .lesson, model.isFirstRetryStep {
                AccessibilityNotification.Announcement(LE("جولة التصحيح: أعد الأسئلة التي أخطأت فيها.", "Correction round: try the items you missed again.")).post()
            }
            guard model.phase == .lesson, settings.autoPlayLessonAudio else { return }
            if let speech = model.current.speechText ?? model.current.promptEn, !speech.isEmpty {
                container.textToSpeech.speak(speech)
            }
        }
    }

    private var breakBanner: some View {
        InfoCard(title: LE("وقت لتغيير الإيقاع؟", "Time for a change of pace?"), systemImage: "cup.and.saucer.fill",
                 tint: AppTheme.accentTeal) {
            Text(LE("يبدو أنك متعب أو تحتاج شيئًا مختلفًا. العب لعبة سريعة لدقيقتين ثم عد إلى الدرس من حيث توقفت.",
                    "You might be tired or need something different. Play a two-minute game, then come back to the lesson where you left off."))
            NavigationLink {
                AudioGameView(kind: .catcher)
            } label: {
                Label(LE("لعبة سريعة", "A quick game"), systemImage: "gamecontroller.fill")
            }
            Button(LE("أكمل الدرس", "Keep going")) { model.suggestsBreak = false }
        }
        .onAppear {
            AccessibilityNotification.Announcement(LE("اقتراح: خذ استراحة قصيرة بلعبة", "Suggestion: take a short game break")).post()
        }
    }

    private var stepLabel: String? {
        if let retry = model.retryPosition {
            return LfE("جولة التصحيح %@ من %@", "Correction %@ of %@", "\(retry.index)", "\(retry.total)")
        }
        if let question = model.questionPosition {
            return LfE("السؤال %@ من %@", "Question %@ of %@", "\(question.index)", "\(question.total)")
        }
        return nil
    }

    private var retryBanner: some View {
        Label(LE("جولة التصحيح — لا تؤثر في درجتك، لكنها تثبّت ما أخطأت فيه.", "Correction round — it does not change your score, but it fixes what you missed."),
              systemImage: "arrow.uturn.backward.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.streak)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.streak.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))
    }

    private func replayAudio() {
        guard model.phase == .lesson else { return }
        let text = model.current.speechText ?? model.current.promptEn ?? (model.current.type == .flashcard ? model.current.answer : nil)
        if container.speechService.state == .listening { container.speechService.stop() }
        if let text, !text.isEmpty { container.textToSpeech.speak(text) }
    }

    private var isInformational: Bool {
        !model.current.type.isGraded
    }

    @ViewBuilder
    private var actionButton: some View {
        if isInformational {
            PrimaryButton(title: L("التالي"), systemImage: "arrow.forward") {
                if !model.answered { model.submit() }
                model.continueNext()
            }.accessibilityIdentifier("lesson.next").padding()
        } else if model.answered {
            PrimaryButton(title: L("التالي"), systemImage: "arrow.forward") { model.continueNext() }.accessibilityIdentifier("lesson.next").padding()
        } else {
            PrimaryButton(title: L("تحقق"), systemImage: "checkmark", isDisabled: !canSubmit) {
                let exercise = model.current
                let wasRetry = model.isRetry
                if exercise.type == .arrangeWords { model.submitArranged() } else { model.submit() }
                AccessibilityNotification.Announcement(feedbackAccessibilityLabel).post()
                guard !wasRetry else { return }
                if exercise.type.isGraded { ItemStats.add(model.lesson.id + "|" + exercise.id, right: model.lastWasCorrect) }
                Task {
                    await container.progressRepository.recordSkill(skill(for: exercise), correct: model.lastWasCorrect, at: .now)
                }
            }.padding()
        }
    }

    private var canSubmit: Bool {
        ExerciseRenderer.canSubmit(model.current, selectedAnswer: model.selectedAnswer, arrangedTokens: model.arrangedTokens)
    }

    private var feedback: some View {
        InfoCard(title: model.lastWasCorrect ? L("صحيح") : L("راجع الإجابة"),
                 systemImage: model.lastWasCorrect ? "checkmark.seal.fill" : "lightbulb.fill") {
            if !model.lastWasCorrect {
                Text(L("الإجابة الصحيحة")).font(.caption.bold()).foregroundStyle(.secondary)
                Text(model.current.displayAnswer).font(.headline).environment(\.layoutDirection, .leftToRight)
            }
            if !model.current.explanationAr.isEmpty && !(model.current.isSynthesized && !model.lastWasCorrect && model.current.type == .matchPairs) {
                Text(model.current.display(model.current.explanationAr))
            }
            if !model.lastWasCorrect, !model.isRetry {
                Button(LE("في السؤال خطأ؟ أخبرنا", "Something wrong with the question? Tell us"), systemImage: "flag") {
                    ItemStats.report(model.lesson.id + "|" + model.current.id)
                    ToastCenter.shared.show(LE("شكرًا، وصلنا بلاغك دون اسمك.", "Thank you. We got it, without your name."), style: .info)
                }
                .font(.subheadline)
                .frame(minHeight: 44)
            }
            if !explainSeed.isEmpty {
                Button { explainConcept = ExplainConcept(text: explainSeed) } label: {
                    Label(L("اشرح أكثر"), systemImage: "sparkles").font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered).tint(AppTheme.accentTeal)
                .accessibilityHint(LE("يفتح شرحًا إضافيًا من المساعد", "Opens a further explanation from the assistant"))
            }
        }
        .accessibilityLabel(feedbackAccessibilityLabel)
    }

    private var feedbackAccessibilityLabel: String {
        let explanation = model.current.display(model.current.explanationAr)
        if model.lastWasCorrect {
            return model.current.explanationAr.isEmpty
                ? L("الإجابة صحيحة")
                : Lf("الإجابة صحيحة. %@", explanation)
        }
        return Lf(
            "الإجابة غير صحيحة. الإجابة الصحيحة %@. %@",
            model.current.displayAnswer,
            model.current.type == .matchPairs ? "" : explanation
        )
    }

    private var explainSeed: String {
        guard model.current.type != .matchPairs, model.current.type != .trueFalse else {
            return (model.current.speechText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let answer = model.current.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        return !answer.isEmpty ? answer : (model.current.promptEn ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func skill(for exercise: Exercise) -> LanguageSkill {
        exercise.type.practicedSkill
    }

    private var assessment: LessonAssessment { model.assessment }
    private var scorePercent: Int { assessment.percent }

    private func saveResult() async {
        guard !resultSaved else { return }
        resultSaved = true
        let multiplier = assessment.passed ? 1.0 : 0.25
        let earned = Int(Double(model.lesson.points) * model.score * multiplier)
        await container.progressRepository.recordLesson(
            lessonID: model.lesson.id,
            score: model.score,
            passed: assessment.passed,
            points: earned,
            minutes: model.elapsedMinutes
        )
        await session.award(points: earned)
        DayPlanStore.shared.lessonEnded(model.lesson.id)
        AccessibilityNotification.Announcement(LE("حُفظت نتيجتك تلقائيًا", "Your result was saved automatically")).post()
        if container.accountService.isAuthenticated { _ = await container.progressSyncService.push(showFeedback: false) }
    }

    private func saveHalf() async {
        guard !halfSaved else { return }
        halfSaved = true
        let minutes = model.elapsedMinutes
        model.countedHalf()
        await container.progressRepository.recordStudyTime(minutes: minutes, points: 5)
        await session.award(points: 5)
    }

    private var halfway: some View {
        ScrollView {
            VStack(spacing: 20) {
                CelebrationView(systemImage: "circle.lefthalf.filled", tint: AppTheme.success, size: 96)
                Text(LE("أنهيت نصف الدرس", "Half of the lesson is done"))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(LE("النصف الثاني أول ما ينتظرك في يومك القادم، ومكانك محفوظ. وإن بقي عندك وقت تجده أيضًا في نهاية يومك.", "The other half is the first thing on your next day, and your place is saved. If you have time left, you also find it at the end of your day."))
                    .multilineTextAlignment(.center)
                Button(LE("عندي وقت، أكمل الدرس الآن", "I have time, finish it now")) { model.goOnAfterHalf() }
                    .buttonStyle(.bordered)
                    .frame(minHeight: AppTheme.minimumTapHeight)
                PrimaryButton(title: LE("يكفي اليوم", "Enough for today"), systemImage: "checkmark") { dismiss() }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    private var result: some View {
        ScrollView {
            VStack(spacing: 20) {
                if assessment.passed {
                    CelebrationView(systemImage: "checkmark.seal.fill", tint: AppTheme.success, size: 96)
                }
                ZStack {
                    Circle().stroke(.quaternary, lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: model.score)
                        .stroke(AppTheme.gradient(scoreColors), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.7), value: model.score)
                    VStack(spacing: 0) {
                        Text("\(scorePercent)%").font(.system(size: 38, weight: .bold, design: .rounded))
                        Text(L("درجة الإتقان")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 150, height: 150).padding(.top, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LfE("درجة الإتقان %@٪", "Mastery score %@%", "\(scorePercent)"))

                Text(headline).font(.title2.bold()).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                lessonSummary

                CoachTipCard(lesson: model.lesson, level: container.session.selectedLevel.rawValue, score: model.score,
                             correct: model.correctCount, total: model.evidence.count,
                             seconds: Int(StudyClock.now.timeIntervalSince(model.startedAt)), mistakes: model.coachMistakes)

                NavigationLink {
                    LiveTutorCallView(lesson: model.lesson)
                } label: {
                    Label(LE("اتصل بمدرّسك وتدرّب على هذا الدرس بالكلام", "Call your tutor and practise this lesson by speaking"),
                          systemImage: "phone.bubble.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)

                InfoCard(title: L("كيف حُسبت الدرجة؟"), systemImage: "checkmark.seal.fill", tint: AppTheme.brand) {
                    Text(LE(
                        "لا تتساوى كل الأسئلة. الاختيار والاستماع دليل استقبالي، والفراغ والترتيب دليل مضبوط، أما الترجمة والتحدث فلهما وزن أكبر في المستويات المتقدمة.",
                        "Not every item has the same weight. Recognition tasks provide receptive evidence, controlled tasks test form, and translation/speaking carry more weight at higher levels."
                    )).font(.footnote).foregroundStyle(.secondary)
                    if let value = assessment.receptiveScore {
                        LabeledContent(LE("الفهم والاستقبال", "Receptive evidence"), value: "\(Int((value * 100).rounded()))%")
                    }
                    if let value = assessment.controlledScore {
                        LabeledContent(LE("الاستخدام المضبوط", "Controlled use"), value: "\(Int((value * 100).rounded()))%")
                    }
                    if let value = assessment.productiveScore {
                        LabeledContent(LE("الإنتاج اللغوي", "Productive use"), value: "\(Int((value * 100).rounded()))%")
                    }
                    LabeledContent(LE("حد اجتياز هذا المستوى", "Pass threshold for this level"), value: "\(Int(assessment.passThreshold * 100))%")
                    if let floor = assessment.productiveFloor {
                        LabeledContent(LE("الحد الأدنى للإنتاج", "Minimum productive score"), value: "\(Int(floor * 100))%")
                    }
                }

                InfoCard(title: L("الخطوة التالية"), systemImage: "arrow.forward.circle.fill", tint: AppTheme.accentTeal) {
                    ForEach(recommendations, id: \.self) { tip in Label(tip, systemImage: "checkmark.circle").font(.subheadline) }
                }

                Label(LE("حُفظت نتيجتك تلقائيًا", "Your result was saved automatically"), systemImage: "checkmark.icloud.fill")
                    .font(.subheadline).foregroundStyle(.secondary)

                PrimaryButton(title: LE("إنهاء الدرس", "Finish lesson"),
                              systemImage: assessment.passed ? "checkmark.circle.fill" : "arrow.clockwise.circle.fill") {
                    Task {
                        await saveResult()
                        dismiss()
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    private var lessonSummary: some View {
        InfoCard(title: LE("ملخص الدرس", "Lesson summary"), systemImage: "list.bullet.clipboard.fill", tint: AppTheme.brandSecondary) {
            LabeledContent(LE("إجابات صحيحة من أول مرة", "Right first time"),
                           value: "\(model.correctCount) / \(assessment.gradedCount)")
            if !model.missed.isEmpty {
                LabeledContent(LE("صُحّحت في جولة التصحيح", "Fixed in the correction round"),
                               value: "\(model.recoveredIDs.count) / \(model.missed.count)")
                Text(LE("حُفظت الأسئلة التي أخطأت فيها لتعود إليك في «تدرّب على أخطائك».",
                        "Items you missed are saved and will come back in “Practise your mistakes”."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !model.lesson.vocabulary.isEmpty {
                Divider()
                Text(LE("كلمات هذا الدرس", "Words from this lesson")).font(.subheadline.bold())
                ForEach(model.lesson.vocabulary) { word in
                    HStack {
                        Text(word.english).font(.body.weight(.semibold)).environment(\.layoutDirection, .leftToRight)
                        Spacer()
                        Text(word.arabic).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var scoreColors: [Color] {
        assessment.passed ? [AppTheme.success, AppTheme.accentTeal] : [AppTheme.streak, .red]
    }

    private var headline: String {
        if assessment.passed {
            return scorePercent >= 90 ? LE("أظهرت إتقانًا قويًا لأهداف الدرس.", "You showed strong mastery of this lesson's goals.")
                                      : LE("اجتزت الدرس، وما زالت هناك نقاط تستحق التثبيت.", "You passed the lesson, with a few areas still worth reinforcing.")
        }
        if assessment.productiveFloor != nil && (assessment.productiveScore ?? 0) < (assessment.productiveFloor ?? 0) {
            return LE("لم يثبت الاستخدام العملي للغة بما يكفي بعد.", "Productive language use is not strong enough yet.")
        }
        return LE("هذه المحاولة لم تصل إلى حد الإتقان المطلوب لهذا المستوى.", "This attempt did not reach the mastery threshold for this level.")
    }

    private var recommendations: [String] {
        if assessment.passed {
            return [LE("ارجع إلى خطوات يومك. الدرس التالي يأتيك في وقته.", "Go back to the steps of your day. The next lesson comes at the right time."),
                    LE("استخدم فكرتين من الدرس في كلام أو كتابة من عندك.", "Use two ideas from the lesson in your own speaking or writing.")]
        }
        var tips = [LE("راجع الأسئلة التي أخطأت فيها قبل إعادة المحاولة.", "Review the items you missed before trying again.")]
        if (assessment.productiveScore ?? 1) < (assessment.productiveFloor ?? 0) {
            tips.append(LE("ركّز على الترجمة والتحدث بدل إعادة أسئلة الاختيار فقط.", "Focus on translation and speaking instead of repeating recognition questions only."))
        }
        tips.append(LE("اطلب شرحًا إضافيًا لأي قاعدة أو عبارة لم تكن واضحة.", "Ask the tutor for an explanation of any unclear rule or phrase."))
        return tips
    }
}
