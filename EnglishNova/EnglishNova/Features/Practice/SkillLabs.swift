import SwiftUI

struct ReadingComprehensionLabView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var passageIndex = 0
    @State private var answers: [String: String] = [:]
    @State private var submitted = false
    @State private var recordedPassageID: String?

    private var passages: [ReadingPassage] { AdvancedSkillsLibrary.readings(for: session.selectedLevel) }
    private var passage: ReadingPassage { passages[passageIndex % max(1, passages.count)] }
    private var score: Double {
        guard !passage.questions.isEmpty else { return 0 }
        return Double(passage.questions.filter { answers[$0.id] == $0.answer }.count) / Double(passage.questions.count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L(passage.titleAr)).font(.largeTitle.bold())
                HStack {
                    Label(passage.level.rawValue, systemImage: "gauge.with.dots.needle.33percent")
                    Label(passage.topicAr, systemImage: "tag.fill")
                    Label(Lf("%@ د", "\(passage.estimatedMinutes)"), systemImage: "clock")
                }
                .font(.subheadline)

                InfoCard(title: passage.title, systemImage: "book.pages.fill") {
                    SpokenEnglish(passage.text)
                        .font(.title3)
                        .lineSpacing(7)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityLabel(Lf("النص الإنجليزي. %@", "\(passage.text)"))
                    Button {
                        textToSpeech.speak(passage.text)
                    } label: {
                        Label(L("استمع إلى النص"), systemImage: "speaker.wave.2.fill")
                    }
                }

                ForEach(Array(passage.questions.enumerated()), id: \.element.id) { number, question in
                    questionCard(question, number: number + 1)
                }

                if submitted {
                    InfoCard(title: L("النتيجة"), systemImage: score >= 0.70 ? "checkmark.seal.fill" : "arrow.clockwise.circle.fill") {
                        AccessibleProgressView(title: "\(Int(score * 100))٪", value: score)
                        Text(score >= 0.70 ? L("فهم جيد. راجع الشرح ثم انتقل إلى نص جديد.") : L("أعد قراءة النص وابحث عن الكلمات التي تحمل الإجابة مباشرة."))
                        PrimaryButton(title: L("النص التالي"), systemImage: "arrow.forward.circle.fill") { nextPassage() }
                    }
                } else {
                    PrimaryButton(title: L("تصحيح الإجابات"), systemImage: "checkmark.circle.fill") { submit() }
                        .disabled(answers.count < passage.questions.count)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle(LE("نصوص قصيرة بأسئلة", "Short texts with questions"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func questionCard(_ question: ComprehensionQuestion, number: Int) -> some View {
        InfoCard(title: Lf("السؤال %@", "\(number)"), systemImage: "questionmark.circle.fill") {
            Text(question.prompt).font(.headline).environment(\.layoutDirection, .leftToRight)
            Text(L(question.promptAr)).font(.caption).foregroundStyle(.secondary)
            ForEach(question.choices, id: \.self) { choice in
                Button {
                    guard !submitted else { return }
                    answers[question.id] = choice
                } label: {
                    HStack {
                        Image(systemName: choiceIcon(choice, question: question))
                            .accessibilityHidden(true)
                        Text(choice).environment(\.layoutDirection, .leftToRight)
                        Spacer()
                    }
                }
                .buttonStyle(.bordered)
                .tint(choiceTint(choice, question: question))
                .accessibilityLabel(accessibilityChoiceLabel(choice, question: question))
            }
            if submitted {
                Text(question.explanationAr).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func choiceIcon(_ choice: String, question: ComprehensionQuestion) -> String {
        if submitted && choice == question.answer { return "checkmark.circle.fill" }
        if submitted && answers[question.id] == choice { return "xmark.circle.fill" }
        return answers[question.id] == choice ? "largecircle.fill.circle" : "circle"
    }

    private func choiceTint(_ choice: String, question: ComprehensionQuestion) -> Color? {
        if submitted && choice == question.answer { return .green }
        if submitted && answers[question.id] == choice { return .red }
        return nil
    }

    private func accessibilityChoiceLabel(_ choice: String, question: ComprehensionQuestion) -> String {
        if submitted && choice == question.answer { return Lf("%@، الإجابة الصحيحة", "\(choice)") }
        if submitted && answers[question.id] == choice { return Lf("%@، إجابتك غير صحيحة", "\(choice)") }
        if answers[question.id] == choice { return Lf("%@، محدد", "\(choice)") }
        return choice
    }

    private func submit() {
        submitted = true
        guard recordedPassageID != passage.id else { return }
        recordedPassageID = passage.id
        let sessionRecord = PracticeSessionRecord(
            id: UUID().uuidString,
            domain: .reading,
            sourceID: passage.id,
            titleAr: passage.titleAr,
            level: passage.level,
            score: score,
            minutes: StudyClock.minutes(usual: passage.estimatedMinutes),
            createdAt: .now,
            details: passage.questions.compactMap { question in
                answers[question.id] == question.answer ? nil : "\(question.prompt): \(question.answer)"
            }
        )
        Task {
            await container.progressRepository.recordPracticeSession(sessionRecord)
            await container.didPractise("skills-reading")
            for question in passage.questions where answers[question.id] != question.answer {
                await container.learningMemoryRepository.recordMistake(.init(
                    id: UUID().uuidString,
                    category: L("القراءة"),
                    source: passage.titleAr,
                    prompt: question.prompt,
                    learnerAnswer: answers[question.id] ?? L("دون إجابة"),
                    correction: question.answer,
                    explanationAr: question.explanationAr,
                    createdAt: .now,
                    reviewCount: 0,
                    resolved: false
                ))
            }
        }
    }

    private func nextPassage() {
        passageIndex = (passageIndex + 1) % max(1, passages.count)
        answers = [:]
        submitted = false
    }
}

struct ListeningComprehensionLabView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var itemIndex = 0
    @State private var answers: [String: String] = [:]
    @State private var submitted = false
    @State private var replayCount = 0
    @State private var recordedID: String?

    private var items: [ListeningPassage] { AdvancedSkillsLibrary.listenings(for: session.selectedLevel) }
    private var item: ListeningPassage { items[itemIndex % max(1, items.count)] }
    private var score: Double {
        guard !item.questions.isEmpty else { return 0 }
        return Double(item.questions.filter { answers[$0.id] == $0.answer }.count) / Double(item.questions.count)
    }

    var body: some View {
        Form {
            Section(L("الموقف")) {
                Text(L(item.titleAr)).font(.title2.bold())
                Text(item.contextAr).foregroundStyle(.secondary)
                Label(Lf("المستوى %@", "\(item.level.rawValue)"), systemImage: "gauge.with.dots.needle.33percent")
                Button {
                    replayCount += 1
                    textToSpeech.speak(item.transcript, accent: settings.accentVariant, rate: Float(settings.speechRate))
                } label: {
                    Label(replayCount == 0 ? L("تشغيل المقطع") : Lf("إعادة المقطع، شُغّل %@ مرة", "\(replayCount)"), systemImage: "play.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                Text(Lf("المقترح: %@ تشغيلات أو أقل.", "\(item.recommendedReplays)"))
                    .font(.caption).foregroundStyle(.secondary)
            }

            ForEach(Array(item.questions.enumerated()), id: \.element.id) { number, question in
                Section(Lf("السؤال %@", "\(number + 1)")) {
                    Text(question.prompt).font(.headline).environment(\.layoutDirection, .leftToRight)
                    ForEach(question.choices, id: \.self) { choice in
                        Button {
                            guard !submitted else { return }
                            answers[question.id] = choice
                        } label: {
                            Label(choice, systemImage: answers[question.id] == choice ? "largecircle.fill.circle" : "circle")
                                .environment(\.layoutDirection, .leftToRight)
                        }
                        .accessibilityLabel(answers[question.id] == choice ? Lf("%@، محدد", "\(choice)") : choice)
                    }
                    if submitted {
                        Text(answers[question.id] == question.answer ? L("إجابة صحيحة") : Lf("الصحيح: %@", "\(question.answer)"))
                            .font(.caption.bold())
                        Text(question.explanationAr).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            if submitted {
                Section(L("النتيجة")) {
                    AccessibleProgressView(title: "\(Int(score * 100))٪", value: score)
                    if settings.revealListeningTranscriptAfterAnswer {
                        DisclosureGroup(L("إظهار النص بعد الإجابة")) {
                            Text(item.transcript).environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    Button(L("المقطع التالي")) { nextItem() }
                }
            } else {
                Button(L("تصحيح الإجابات")) { submit() }
                    .disabled(answers.count < item.questions.count)
            }
        }
        .navigationTitle(LE("مقاطع قصيرة بأسئلة", "Short passages with questions"))
        // Passages are long: prepare this level's recordings while the learner reads the questions.
        .task { textToSpeech.prefetch(items.map(\.transcript), accent: settings.accentVariant, rate: Float(settings.speechRate)) }
        .onDisappear { textToSpeech.stop() }
    }

    private func submit() {
        submitted = true
        guard recordedID != item.id else { return }
        recordedID = item.id
        Task {
            await container.progressRepository.recordPracticeSession(.init(
                id: UUID().uuidString,
                domain: .listening,
                sourceID: item.id,
                titleAr: item.titleAr,
                level: item.level,
                score: score,
                minutes: StudyClock.minutes(usual: max(2, replayCount + 2)),
                createdAt: .now,
                details: [Lf("عدد مرات التشغيل: %@", "\(replayCount)")]
            ))
            await container.didPractise("skills-listening")
            for question in item.questions where answers[question.id] != question.answer {
                await container.learningMemoryRepository.recordMistake(.init(
                    id: UUID().uuidString,
                    category: L("الاستماع"),
                    source: item.titleAr,
                    prompt: question.prompt,
                    learnerAnswer: answers[question.id] ?? L("دون إجابة"),
                    correction: question.answer,
                    explanationAr: question.explanationAr,
                    createdAt: .now,
                    reviewCount: 0,
                    resolved: false
                ))
            }
        }
    }

    private func nextItem() {
        textToSpeech.stop()
        itemIndex = (itemIndex + 1) % max(1, items.count)
        answers = [:]
        submitted = false
        replayCount = 0
    }
}

struct WritingStudioView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var promptIndex = 0
    @State private var draft = ""
    @State private var evaluation: WritingEvaluation?
    @State private var recordedPromptID: String?

    private var prompts: [WritingPrompt] { AdvancedSkillsLibrary.writings(for: session.selectedLevel) }
    private var prompt: WritingPrompt { prompts[promptIndex % max(1, prompts.count)] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L(prompt.titleAr)).font(.largeTitle.bold())
                Text(L(prompt.kind.titleAr)).font(.headline).foregroundStyle(.secondary)

                InfoCard(title: L("المهمة"), systemImage: "doc.text.fill") {
                    Text(prompt.prompt).font(.title3).environment(\.layoutDirection, .leftToRight)
                    Text(L(prompt.promptAr)).foregroundStyle(.secondary)
                    Label(Lf("الحد الأدنى %@ كلمة", "\(prompt.minimumWords)"), systemImage: "number")
                    Text(Lf("مفردات مقترحة: %@", "\(prompt.suggestedWords.joined(separator: "، "))"))
                        .font(.caption)
                        .environment(\.layoutDirection, .leftToRight)
                }

                InfoCard(title: L("قائمة الفحص"), systemImage: "checklist") {
                    ForEach(prompt.checklistAr, id: \.self) { item in
                        Label(item, systemImage: "checkmark.circle")
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(L("مسودتك")).font(.title2.bold())
                    TextEditor(text: $draft)
                        .frame(minHeight: 240)
                        .padding(8)
                        .background(.background, in: RoundedRectangle(cornerRadius: 14))
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityLabel(L("حقل كتابة المسودة باللغة الإنجليزية"))
                    Text(Lf("%@ كلمة", "\(wordCount)"))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(wordCount >= prompt.minimumWords ? Color.secondary : Color.orange)
                }

                PrimaryButton(title: LE("قيّم مسودتي", "Check my draft"), systemImage: "text.magnifyingglass") { analyze() }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let evaluation {
                    evaluationView(evaluation)
                    DisclosureGroup(L("نموذج إجابة للمقارنة بعد المحاولة")) {
                        SpokenEnglish(prompt.sampleAnswer)
                            .environment(\.layoutDirection, .leftToRight)
                            .textSelection(.enabled)
                    }
                    Button(L("مهمة جديدة")) { nextPrompt() }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle(LE("رسائل وتقارير", "Letters and reports"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var wordCount: Int {
        draft.split { !$0.isLetter && !$0.isNumber && $0 != "'" }.count
    }

    private func evaluationView(_ value: WritingEvaluation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            InfoCard(title: L("تقرير الكتابة"), systemImage: "chart.bar.doc.horizontal.fill") {
                AccessibleProgressView(title: Lf("النتيجة الكلية %@٪", "\(Int(value.overall * 100))"), value: value.overall)
                scoreRow(L("إنجاز المهمة"), value.taskAchievement)
                scoreRow(L("التنظيم والترابط"), value.organization)
                scoreRow(L("تنوع اللغة"), value.languageRange)
                scoreRow(L("الأساسيات الكتابية"), value.mechanics)
                Text(L("هذا تحليل محلي إرشادي يعتمد على بنية النص ومؤشراته، وليس تصحيحًا بشريًا أو درجة اختبار رسمية."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            InfoCard(title: L("نقاط قوة"), systemImage: "hand.thumbsup.fill") {
                ForEach(value.strengthsAr, id: \.self) { Label($0, systemImage: "checkmark.circle.fill") }
            }
            InfoCard(title: L("الخطوة التالية"), systemImage: "arrow.up.right.circle.fill") {
                ForEach(value.improvementsAr, id: \.self) { Label($0, systemImage: "lightbulb.fill") }
            }
        }
    }

    private func scoreRow(_ title: String, _ value: Double) -> some View {
        AccessibleProgressView(title: "\(title) \(Int(value * 100))٪", value: value)
    }

    private func analyze() {
        let value = WritingEvaluator.evaluate(text: draft, prompt: prompt)
        evaluation = value
        guard recordedPromptID != prompt.id else { return }
        recordedPromptID = prompt.id
        Task {
            await container.progressRepository.recordPracticeSession(.init(
                id: UUID().uuidString,
                domain: .writing,
                sourceID: prompt.id,
                titleAr: prompt.titleAr,
                level: prompt.level,
                score: value.overall,
                minutes: StudyClock.minutes(usual: max(3, wordCount / 12)),
                createdAt: .now,
                details: value.improvementsAr
            ))
            await container.didPractise("writing-studio")
            if value.overall < 0.72 {
                await container.learningMemoryRepository.recordMistake(.init(
                    id: UUID().uuidString,
                    category: L("الكتابة"),
                    source: prompt.titleAr,
                    prompt: prompt.prompt,
                    learnerAnswer: String(draft.prefix(500)),
                    correction: prompt.sampleAnswer,
                    explanationAr: value.improvementsAr.joined(separator: " "),
                    createdAt: .now,
                    reviewCount: 0,
                    resolved: false,
                    basis: .model
                ))
            }
        }
    }

    private func nextPrompt() {
        promptIndex = (promptIndex + 1) % max(1, prompts.count)
        draft = ""
        evaluation = nil
    }
}
