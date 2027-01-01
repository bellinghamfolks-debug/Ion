import SwiftUI

/// The words of the review step, and only as many as the day has room for.
struct DayReviewView: View {
    let minutes: Int
    @EnvironmentObject private var container: AppContainer
    @State private var cards: [ReviewCard]?
    @State private var index = 0
    @State private var showingAnswer = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let cards {
                    if cards.indices.contains(index) {
                        AccessibleProgressView(title: LfE("الكلمة %@ من %@", "Word %@ of %@", "\(index + 1)", "\(cards.count)"), value: Double(index) / Double(cards.count))
                        WordReviewCard(card: cards[index], showingAnswer: $showingAnswer) { answer(cards[index], $0) }.id(cards[index].id)
                    } else if cards.isEmpty {
                        ContentUnavailableView(L("لا توجد كلمات للمراجعة الآن"), systemImage: "checkmark.seal.fill")
                    } else {
                        CelebrationView(systemImage: "checkmark.seal.fill", tint: AppTheme.success, size: 96)
                        Text(LfE("راجعت %@.", "You reviewed %@.", LE(ArabicCount.words(cards.count), "\(cards.count) words"))).font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                    }
                } else {
                    ProgressView(LE("نجهّز كلماتك", "Preparing your words")).frame(minHeight: 200)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("DayReview")
        .navigationTitle(LE("مراجعة الكلمات", "Word review"))
        .navigationBarTitleDisplayMode(.inline)
        .task { if cards == nil { cards = await DayPlanStore.shared.reviewCards(container, minutes: minutes) } }
    }

    private func answer(_ card: ReviewCard, _ answer: WordReviewCard.Answer) {
        showingAnswer = false
        index += 1
        Task { await container.vocabularyRepository.review(cardID: card.id, facet: answer.facet, grade: answer.grade, right: answer.right, now: .now) }
        if let cards, index == cards.count { FeedbackSoundEngine.shared.play(.success) }
    }
}

/// Two sentences of the day's lesson, said aloud. Works offline and costs nothing.
struct SayItView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var sentences: [VocabularyWord] = []
    @State private var said: Set<String> = []
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(LE("اسمع الجملة، ثم قلها وسجّل صوتك، ثم اسمع نفسك.", "Hear the sentence, say it and record yourself, then listen to yourself."))
                ForEach(sentences) { word in SayOneView(word: word) { said.insert(word.id); finish() } }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("SayIt")
        .navigationTitle(LE("قل جملتين", "Say two sentences"))
        .navigationBarTitleDisplayMode(.inline)
        .task { if sentences.isEmpty { sentences = Self.pick(from: DayPlanStore.shared.lessonOfTheDay) } }
    }

    private func finish() {
        guard !saved, sentences.allSatisfy({ said.contains($0.id) }) else { return }
        saved = true
        // Saying it without an assessment is practice, not proof.
        Task { await container.finishedLibrary("day-say", title: LE("جملتان بصوتك", "Two sentences aloud"), domain: .speaking, level: session.selectedLevel.rawValue, score: 0.7, minutes: 2, measured: false) }
    }

    static func pick(from lesson: Lesson?) -> [VocabularyWord] {
        let good = (lesson?.vocabulary ?? []).filter { word in
            let count = word.example.split(separator: " ").count
            return (3...14).contains(count) && !word.exampleArabic.isEmpty && !word.example.lowercased().contains("key word")
        }
        let standard = [VocabularyWord(id: "say-1", english: "coffee", arabic: "قهوة", example: "I would like a cup of coffee, please.", exampleArabic: "أريد فنجان قهوة من فضلك.", partOfSpeech: "", phonetic: nil),
                        VocabularyWord(id: "say-2", english: "name", arabic: "اسم", example: "My name is on the list.", exampleArabic: "اسمي في القائمة.", partOfSpeech: "", phonetic: nil)]
        return Array((good + standard).prefix(2))
    }
}

private struct SayOneView: View {
    let word: VocabularyWord
    let onSaid: () -> Void
    @StateObject private var recorder = VoiceRecorder()
    @StateObject private var playback = ClipPlayback()
    @State private var file: URL?
    @State private var said = false

    var body: some View {
        InfoCard(title: said ? LE("قلتها", "You said it") : LE("قل هذه الجملة", "Say this sentence"), systemImage: said ? "checkmark.circle.fill" : "mic.fill", tint: said ? AppTheme.success : AppTheme.brand) {
            WordRow(english: word.example, arabic: word.exampleArabic)
            ModelVoiceButtons(text: word.example)
            RecordButton(recorder: recorder, limit: 20) { recording in
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("say-\(UUID().uuidString).m4a")
                if (try? recording.data.write(to: url)) != nil { file = url }
                done()
            }
            if let file { Button(LE("اسمع نفسك", "Listen to yourself"), systemImage: "play.fill") { playback.play([file]) }.buttonStyle(.bordered) }
            NavigationLink(LE("قيّم نطقي", "Check my pronunciation")) { SpeechDrillView(text: word.example) { _ in done() } }.frame(minHeight: 44)
            if !said { Button(LE("قلتها دون تسجيل", "I said it without recording")) { done() }.frame(minHeight: 44).accessibilityIdentifier("say.done") }
        }
        .onDisappear {
            playback.stop()
            if let file { try? FileManager.default.removeItem(at: file) }
            file = nil
        }
    }

    private func done() {
        guard !said else { return }
        said = true
        onSaid()
    }
}

/// Today's lesson again, from memory: its words and some of its sentences, written without any choices.
struct RecallView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var lesson: Lesson?
    @State private var tasks: [ProduceTask] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let lesson, !tasks.isEmpty {
                    Text(LE(lesson.titleAr, lesson.titleEn)).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text(LE("اكتب من ذاكرتك. ما تتذكره بنفسك يبقى أطول مما تقرؤه مرة أخرى.", "Write from memory. What you recall yourself stays longer than what you read again."))
                    ProduceBlock(tasks: tasks, title: LE("من ذاكرتك", "From memory"), source: LE(lesson.titleAr, lesson.titleEn)) { score in
                        Task { await container.finishedLibrary("day-recall", title: LE("درس اليوم من ذاكرتك", "Today's lesson from memory"), domain: .writing, level: session.selectedLevel.rawValue, score: score, minutes: 8) }
                    }
                } else {
                    Text(LE("أكمل درس اليوم أولًا.", "Finish today's lesson first."))
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Recall")
        .navigationTitle(LE("من ذاكرتك", "From memory"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard tasks.isEmpty, let found = DayPlanStore.shared.lessonOfTheDay else { return }
            lesson = found
            tasks = Self.tasks(for: found)
        }
    }

    static func tasks(for lesson: Lesson) -> [ProduceTask] {
        let usable = lesson.vocabulary.filter { !$0.english.isEmpty && !$0.arabic.isEmpty }
        let words = usable.prefix(4).map { word in
            ProduceTask(kind: .tr, ask: LE("اكتب بالإنجليزية", "Write in English"), given: word.arabic, answers: [word.english], why: word.example)
        }
        let sentences = SayItView.pick(from: lesson).filter { word in usable.contains { $0.id == word.id } } + usable.reversed().filter { !$0.exampleArabic.isEmpty }
        var seen = Set<String>()
        let written = sentences.filter { (3...12).contains($0.example.split(separator: " ").count) && seen.insert($0.example).inserted }.prefix(3).map { word in
            ProduceTask(kind: .tr, ask: LE("ترجم الجملة إلى الإنجليزية", "Translate the sentence into English"), given: word.exampleArabic, answers: [word.example], why: "\(word.english) = \(word.arabic)")
        }
        return Array(words) + Array(written)
    }
}

/// Practice on the kind of mistake that keeps coming back.
struct TargetPracticeView: View {
    let topic: TargetTopic
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var tasks: [ProduceTask] = []
    @State private var rule: GrammarLesson?
    @State private var drill: SoundSentences?
    @State private var score: Double?

    var body: some View {
        if let drill {
            SoundDrillView(drill: drill)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(topic.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    if let score {
                        Text(score >= topic.passMark ? LE("نجحت اليوم. مرة أخرى في يوم آخر، وينتهي هذا الهدف.", "Right today. Once more on another day, and this goal is done.")
                                                     : LE("ليس بعد، ولا بأس. يعود إليك في أيامك القادمة.", "Not yet, and that's fine. It comes back on your next days."))
                            .font(.headline)
                    } else {
                        Text(LE("خطأ تكرر معك. هذه جمل جديدة عليه وحده.", "A mistake that keeps coming back. These are new sentences on it alone."))
                    }
                    if let rule {
                        NavigationLink { GrammarLessonView(lesson: rule) } label: {
                            Label(LE("اقرأ القاعدة أولًا", "Read the rule first"), systemImage: "book").frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                        }
                        .buttonStyle(.bordered)
                    }
                    if !tasks.isEmpty {
                        ProduceBlock(tasks: tasks, source: rule?.titleAr ?? topic.title) { value in
                            score = value
                            Task { await container.finishedLibrary("target-" + topic.rawValue, title: topic.title, domain: .grammar, level: session.selectedLevel.rawValue, score: value, minutes: 6) }
                        }
                    }
                }
                .padding(AppTheme.screenPadding)
            }
            .screenBackground()
            .diagnosticsScreen("Target")
            .navigationTitle(LE("هدفك", "Your goal"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
        }
    }

    private func load() async {
        guard tasks.isEmpty else { return }
        let store = LibraryStore.shared
        if topic.isSound {
            let days = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0
            let own = await store.drills().filter { topic.drills.contains($0.id) }
            if !own.isEmpty { drill = own[days % own.count] }
            return
        }
        let lessons = await store.grammar()
        rule = topic.grammar.first.flatMap { id in lessons.first { $0.id == id } }
        tasks = LearningTargets.practice(topic, from: lessons)
    }
}
