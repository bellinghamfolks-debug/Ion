import Foundation
import SwiftUI

/// IELTS-style objective practice built from original offline material.
/// Reading exposes the complete passage; Listening keeps the transcript hidden
/// until marking and plays the recording line by line in natural voices.
struct IELTSObjectivePracticeView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService

    let section: IELTSSection

    @State private var moduleIndex = 0
    @State private var answers: [String: String] = [:]
    @State private var submitted = false
    @State private var replayCount = 0
    @State private var startedAt = Date()
    @State private var isSaving = false

    private var modules: [IELTSObjectiveModule] {
        IELTSObjectiveLibrary.modules(for: section)
    }

    private var module: IELTSObjectiveModule {
        modules[moduleIndex % max(1, modules.count)]
    }

    private var correctCount: Int {
        module.questions.filter { $0.isCorrect(answers[$0.id]) }.count
    }

    private var answeredCount: Int {
        module.questions.filter { !(answers[$0.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }.count
    }

    private var score: Double {
        guard !module.questions.isEmpty else { return 0 }
        return Double(correctCount) / Double(module.questions.count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                sourceCard
                ForEach(Array(module.questions.enumerated()), id: \.element.id) { number, question in
                    questionCard(question, number: number + 1)
                }
                resultOrSubmit
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle(section == .listening ? "IELTS Listening" : "IELTS Reading")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { textToSpeech.stop() }
        .onChange(of: moduleIndex) { _, _ in
            answers = [:]
            submitted = false
            replayCount = 0
            startedAt = .now
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L(module.titleAr))
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text(L(module.contextAr)).foregroundStyle(.secondary)
            Label(
                Lf("الوحدة %@ من %@ • %@ أسئلة • %@ دقيقة مقترحة", "\(moduleIndex + 1)", "\(modules.count)", "\(module.questions.count)", "\(module.recommendedMinutes)"),
                systemImage: "timer"
            )
            .font(.subheadline)
            Picker(LE("اختر الوحدة", "Choose a unit"), selection: $moduleIndex) {
                ForEach(Array(modules.enumerated()), id: \.element.id) { index, item in
                    Text(item.title.isEmpty ? L(item.titleAr) : "\(L(item.titleAr)) • Part \(item.part)").tag(index)
                }
            }
            .pickerStyle(.menu)
        }
    }

    @ViewBuilder
    private var sourceCard: some View {
        if section == .reading {
            InfoCard(title: L("النص الأكاديمي"), systemImage: "book.pages.fill") {
                SpokenEnglish(module.sourceText)
                    .font(.title3)
                    .lineSpacing(7)
                    .environment(\.layoutDirection, .leftToRight)
                    .textSelection(.enabled)
            }
        } else {
            InfoCard(title: L("التسجيل الصوتي"), systemImage: "headphones") {
                if !module.instructionsAr.isEmpty {
                    Text(L(module.instructionsAr)).font(.subheadline)
                }
                Text(L("اقرأ الأسئلة أولًا وحدد نوع الكلمة المطلوبة، ثم شغّل التسجيل ودوّن الإجابات أثناء الاستماع."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                IELTSListeningPlayer(module: module, playCount: $replayCount)
                    .id(module.id)
                if submitted {
                    DisclosureGroup(L("إظهار النص بعد التصحيح")) {
                        Text(module.spokenLines.map { "\($0.speaker): \($0.text)" }.joined(separator: "\n"))
                            .environment(\.layoutDirection, .leftToRight)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    private func binding(for question: IELTSQuestion) -> Binding<String> {
        Binding(get: { answers[question.id] ?? "" }, set: { answers[question.id] = $0 })
    }

    private func questionCard(_ question: IELTSQuestion, number: Int) -> some View {
        let index = number - 1
        let first = index == 0 || module.questions[index - 1].type != question.type
        return IELTSQuestionCard(question: question, number: number, answer: binding(for: question),
                                 marked: submitted, showsInstruction: first)
    }

    @ViewBuilder
    private var resultOrSubmit: some View {
        if submitted {
            InfoCard(title: L("النتيجة المقيسة"), systemImage: score >= 0.575 ? "checkmark.seal.fill" : "arrow.clockwise.circle.fill") {
                AccessibleProgressView(
                    title: Lf("%@ إجابات صحيحة من %@", "\(correctCount)", "\(module.questions.count)"),
                    value: score
                )
                Text(L("هذه وحدة تدريب واحدة. للقياس الكامل استخدم الاختبار التجريبي من 40 سؤالًا، فأسئلته لا تظهر في التدريب."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                PrimaryButton(title: L("الوحدة التالية"), systemImage: "arrow.forward.circle.fill") {
                    nextModule()
                }
            }
        } else {
            PrimaryButton(title: L("تصحيح الإجابات وتسجيل الوقت"), systemImage: "checkmark.circle.fill") {
                submit()
            }
            .disabled(answeredCount < module.questions.count || isSaving)
            .accessibilityHint(Lf("يجب اختيار إجابة لكل الأسئلة وعددها %@", "\(module.questions.count)"))
        }
    }

    private func submit() {
        submitted = true
        isSaving = true
        textToSpeech.stop()
        let elapsed = max(1, Int(ceil(Date().timeIntervalSince(startedAt) / 60)))
        let measuredMinutes = min(module.recommendedMinutes, elapsed)
        let day = Int(Date().startOfDay.timeIntervalSince1970)
        let currentModule = module
        let currentAnswers = answers
        let currentScore = score

        Task {
            await container.progressRepository.recordPracticeSession(.init(
                id: "\(currentModule.id)-\(day)",
                domain: section.practiceDomain,
                sourceID: currentModule.id,
                titleAr: currentModule.titleAr,
                level: session.selectedLevel,
                score: currentScore,
                minutes: measuredMinutes,
                createdAt: .now,
                details: currentModule.questions.compactMap { question in
                    question.isCorrect(currentAnswers[question.id]) ? nil : "\(question.prompt): \(question.answer)"
                }
            ))
            for question in currentModule.questions where !question.isCorrect(currentAnswers[question.id]) {
                await container.learningMemoryRepository.recordMistake(.init(
                    id: "\(currentModule.id)-\(question.id)-\(day)",
                    category: section.titleAr,
                    source: currentModule.titleAr,
                    prompt: question.prompt,
                    learnerAnswer: currentAnswers[question.id] ?? L("دون إجابة"),
                    correction: question.answer,
                    explanationAr: question.explanationAr,
                    createdAt: .now,
                    reviewCount: 0,
                    resolved: false
                ))
            }
            isSaving = false
            ToastCenter.shared.show(L("حُفظت نتيجة التدريب والوقت الفعلي"), style: .success)
        }
    }

    private func nextModule() {
        textToSpeech.stop()
        moduleIndex = (moduleIndex + 1) % max(1, modules.count)
    }
}
