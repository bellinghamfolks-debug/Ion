import SwiftUI

/// Multiple-choice questions answered on the spot, each with its reason. Reports the score once all are answered.
struct QuizBlock: View {
    let questions: [LibraryQuiz]
    var title = LE("اختبر فهمك", "Check your understanding")
    /// Exams hide the answers until the end.
    var revealsAnswers = true
    var onFinish: (Double) -> Void = { _ in }

    @State private var answers: [String: String] = [:]

    var body: some View {
        if !questions.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                ForEach(Array(questions.enumerated()), id: \.offset) { number, item in question(item, number: number + 1) }
                if revealsAnswers, answers.count == questions.count {
                    Text(LfE("أجبت عن %@ من %@ إجابة صحيحة", "You got %@ of %@ right", "\(correct)", "\(questions.count)"))
                        .font(.headline)
                }
            }
            .accessibilityRotor(LE("الأسئلة", "Questions")) {
                ForEach(Array(questions.enumerated()), id: \.offset) { number, item in
                    AccessibilityRotorEntry(LfE("السؤال %@", "Question %@", "\(number + 1)"), item.id, in: rotor)
                }
            }
        }
    }

    private var correct: Int { questions.filter { answers[$0.id] == $0.answer }.count }

    private func question(_ item: LibraryQuiz, number: Int) -> some View {
        InfoCard(title: LfE("السؤال %@", "Question %@", "\(number)") + (Self.kindTitle(item.kind).map { ": " + $0 } ?? ""), systemImage: "questionmark.circle.fill") {
            SpokenEnglish(item.q.spokenGaps)
                .font(.body.weight(.semibold))
            ForEach(item.choices, id: \.self) { choice in
                Button { pick(choice, for: item) } label: {
                    HStack {
                        SpokenEnglish(choice).frame(maxWidth: .infinity, alignment: .leading)
                        if let picked = answers[item.id], revealsAnswers, choice == picked || choice == item.answer {
                            Image(systemName: choice == item.answer ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(choice == item.answer ? AppTheme.success : AppTheme.streak)
                                .accessibilityLabel(choice == item.answer ? LE("الإجابة الصحيحة", "Right answer") : LE("إجابتك", "Your answer"))
                        }
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(revealsAnswers && answers[item.id] != nil)
                .accessibilityAddTraits(answers[item.id] == choice ? .isSelected : [])
            }
            if revealsAnswers, answers[item.id] != nil, !item.why.isEmpty { Text(item.why).font(.subheadline).foregroundStyle(.secondary) }
        }
        .accessibilityRotorEntry(id: item.id, in: rotor)
    }

    @Namespace private var rotor

    /// What the question trains, so the learner knows where to look for the answer.
    static func kindTitle(_ kind: String?) -> String? {
        switch kind {
        case "infer": return LE("استنتاج", "Reading between the lines")
        case "purpose": return LE("قصد الكاتب", "The writer's purpose")
        case "word": return LE("معنى من السياق", "Meaning from context")
        case "main": return LE("الفكرة الرئيسة", "The main idea")
        case "tone": return LE("نبرة الكاتب", "The writer's tone")
        case "detail": return LE("تفصيل", "A detail")
        default: return nil
        }
    }

    private func pick(_ choice: String, for item: LibraryQuiz) {
        let first = answers[item.id] == nil
        guard first || !revealsAnswers else { return }
        answers[item.id] = choice
        if revealsAnswers {
            let right = choice == item.answer
            FeedbackSoundEngine.shared.play(right ? .correct : .incorrect)
            AccessibilityNotification.Announcement(right ? LE("صحيح", "Correct") : LfE("الصحيح: %@", "The answer is: %@", item.answer)).post()
        }
        if answers.count == questions.count, first || !revealsAnswers { onFinish(Double(correct) / Double(questions.count)) }
    }
}

extension AppContainer {
    /// `measured` false: it was done and nobody can say how well. Its score passes the day and counts for nothing else.
    /// Records a finished library item: it counts in the daily minutes, the skill, the synced progress and the weekly report.
    func finishedLibrary(_ id: String, title: String, domain: AdvancedSkillDomain, level: String, score: Double, minutes: Int, measured: Bool = true) async {
        await progressRepository.recordPracticeSession(.init(
            id: UUID().uuidString, domain: domain, sourceID: LibraryBookmarks.knowledgeID(id), titleAr: title,
            level: CEFRLevel(rawValue: level) ?? .a1, score: score, minutes: StudyClock.minutes(usual: minutes), createdAt: .now, details: [],
            isMeasured: measured ? nil : false
        ))
        // Today's news and braille are practice of their own in the day's plan.
        for (prefix, activity) in [("news-", "news"), ("braille-", "braille")] where id.hasPrefix(prefix) { await didPractise(activity) }
        await session.award(points: 5 + Int((score * 10).rounded()))
        FeedbackSoundEngine.shared.play(.lessonComplete)
    }
}

/// Looks up one word: its meaning from the app's own dictionaries, or an explanation from the assistant.
struct WordLookupView: View {
    let word: String
    let sentence: String

    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @State private var meaning: String?
    @State private var explanation: String?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { textToSpeech.speak(word, accent: settings.accentVariant) } label: {
                        HStack { SpokenEnglish(word).font(.title2.bold()); Spacer(); Image(systemName: "speaker.wave.2.fill").accessibilityHidden(true) }
                    }
                    .accessibilityHint(LE("انقر مرتين لسماعها", "Double-tap to hear it"))
                    if let meaning { Text(meaning).font(.title3) }
                    if let explanation { Text(explanation) }
                    if loading { ProgressView(LE("أبحث عن المعنى…", "Looking it up…")) }
                    if !loading, meaning == nil, explanation == nil {
                        Text(LE("لا يوجد معنى محفوظ لهذه الكلمة. اتصل بالإنترنت وسجّل الدخول ليشرحها المساعد.",
                                "No saved meaning for this word. Go online and sign in for an explanation."))
                    }
                }
                if meaning != nil {
                    Section {
                        Button(LE("احفظها في المراجعة", "Save to review"), systemImage: "plus.circle.fill") {
                            let clean = word.lowercased()
                            Task {
                                await container.vocabularyRepository.add(words: [VocabularyWord(
                                    id: "saved-" + clean, english: clean, arabic: meaning ?? "", example: sentence, exampleArabic: "",
                                    partOfSpeech: "", phonetic: nil)])
                                FeedbackSoundEngine.shared.play(.saved)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle(LE("معنى الكلمة", "Word"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(LE("إغلاق", "Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task {
            AskedAbout.add(word)
            meaning = await LibraryStore.shared.meaning(of: word, catalog: try? await container.courseRepository.catalog())
            if meaning == nil, container.accountService.isAuthenticated {
                explanation = try? await AIStudioService().explain(concept: "\(word) — \(sentence)", level: container.session.selectedLevel.rawValue).explanationAr
            }
            loading = false
        }
    }
}

/// The words of one sentence as buttons, for picking any of them without fine touch.
struct SentenceWordsView: View {
    let line: LibraryLine
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Picked?

    struct Picked: Identifiable { let word: String; var id: String { word } }

    private var words: [String] {
        var seen = Set<String>()
        return line.text.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" && $0 != "-" }).map(String.init)
            .filter { $0.count > 1 && seen.insert($0.lowercased()).inserted }
    }

    var body: some View {
        NavigationStack {
            List(words, id: \.self) { word in
                Button { picked = Picked(word: word) } label: { SpokenEnglish(word).frame(maxWidth: .infinity, alignment: .leading) }
            }
            .navigationTitle(LE("اختر كلمة", "Pick a word"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(LE("إغلاق", "Close")) { dismiss() } } }
            .sheet(item: $picked) { WordLookupView(word: $0.word, sentence: line.text) }
        }
    }
}
