import SwiftUI

/// The test at the end of a unit. What isn't mastered goes back to review, with the lessons that teach it.
struct UnitTestView: View {
    let unit: CourseUnit
    let level: CEFRLevel

    @EnvironmentObject private var container: AppContainer
    @State private var attempt = Int.random(in: 0..<10_000)
    @State private var answers: [String: String] = [:]
    @State private var typed: [String: String] = [:]
    @State private var score: Double?
    @State private var missed: Set<String> = []
    @State private var stage: DelayedMastery.Stage = .new
    /// The unit was not studied, and this test showed that it need not be.
    @State private var skipped = false
    /// Some of its lessons were never studied, so the test also asks for whole sentences.
    @State private var untaught = false

    private var paper: UnitMastery.Paper { UnitMastery.paper(for: unit, attempt: attempt) }
    private var sentences: [Exercise] { untaught ? UnitMastery.sentences(for: unit, attempt: attempt) : [] }

    var body: some View {
        let paper = paper
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(LE("اختبار إتقان الوحدة", "Unit mastery test")).font(.title.bold()).accessibilityAddTraits(.isHeader)
                if let label = DelayedMastery.label(stage) { Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.accentTeal) }
                if let score { result(score) } else {
                    Text(LE("النجاح من ٨٠٪. ما لا تتقنه يعود إلى مراجعتك مع الدرس الذي يشرحه.", "The pass mark is 80%. What you miss goes back to your review, with the lesson that teaches it."))
                }
                ForEach(Array(paper.choice.enumerated()), id: \.offset) { number, item in choice(item, number: number + 1) }
                ForEach(Array(paper.typed.enumerated()), id: \.element.id) { number, word in typing(word, number: paper.choice.count + number + 1) }
                ForEach(Array(sentences.enumerated()), id: \.element.id) { number, item in writing(item, number: paper.choice.count + paper.typed.count + number + 1) }
                if score == nil { PrimaryButton(title: LE("صحّح الاختبار", "Mark my test"), systemImage: "checkmark.circle.fill") { mark(paper) } }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("UnitTest")
        .navigationTitle(LE(unit.titleAr, unit.titleEn))
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
    }

    private func refresh() async {
        let progress = await container.progressRepository.snapshot()
        stage = DelayedMastery.stage(UnitMastery.knowledgeID(unit), in: progress.knowledgeStates)
        if score == nil { untaught = unit.lessons.contains { !Journey.isOver($0, progress) } }
    }

    private func choice(_ item: LibraryQuiz, number: Int) -> some View {
        InfoCard(title: LfE("السؤال %@", "Question %@", "\(number)"), systemImage: "questionmark.circle.fill") {
            SpokenEnglish(item.q.spokenGaps).font(.body.weight(.semibold))
            ForEach(item.choices, id: \.self) { option in
                Button { answers[item.id] = option } label: {
                    HStack {
                        Image(systemName: answers[item.id] == option ? "largecircle.fill.circle" : "circle").accessibilityHidden(true)
                        SpokenEnglish(option).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
                .disabled(score != nil)
                .accessibilityAddTraits(answers[item.id] == option ? [.isButton, .isSelected] : .isButton)
            }
            if score != nil, answers[item.id] != item.answer { SpokenEnglish(LfE("الصحيح: %@", "Right answer: %@", item.answer)).foregroundStyle(AppTheme.streak) }
        }
    }

    private func typing(_ word: VocabularyWord, number: Int) -> some View {
        InfoCard(title: LfE("السؤال %@", "Question %@", "\(number)"), systemImage: "keyboard") {
            Text(LfE("اكتب بالإنجليزية: %@", "Write in English: %@", word.arabic)).font(.body.weight(.semibold))
            TextField(LE("إجابتك", "Your answer"), text: Binding(get: { typed[word.id] ?? "" }, set: { typed[word.id] = $0 }))
                .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight).disabled(score != nil)
            if score != nil, missed.contains(word.english) { SpokenEnglish(LfE("الصحيح: %@", "Right answer: %@", word.english)).foregroundStyle(AppTheme.streak) }
        }
    }

    private func writing(_ item: Exercise, number: Int) -> some View {
        InfoCard(title: LfE("السؤال %@", "Question %@", "\(number)"), systemImage: "text.cursor") {
            if let tokens = item.tokens, item.type == .arrangeWords {
                SpokenEnglish(LfE("اكتب جملة من هذه الكلمات: %@", "Write a sentence with these words: %@", tokens.joined(separator: ", "))).font(.body.weight(.semibold))
            } else {
                Text(item.promptAr).font(.body.weight(.semibold))
            }
            TextField(LE("إجابتك", "Your answer"), text: Binding(get: { typed[item.id] ?? "" }, set: { typed[item.id] = $0 }), axis: .vertical)
                .textFieldStyle(.roundedBorder).autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight).disabled(score != nil)
            if score != nil, missed.contains(item.answer) { SpokenEnglish(LfE("الصحيح: %@", "Right answer: %@", item.answer)).foregroundStyle(AppTheme.streak) }
        }
    }

    private func result(_ score: Double) -> some View {
        let passed = score >= UnitMastery.passMark
        return InfoCard(title: LfE("نتيجتك %@٪", "Your score: %@%", "\(Int((score * 100).rounded()))"), systemImage: passed ? "checkmark.seal.fill" : "arrow.uturn.backward.circle.fill", tint: passed ? AppTheme.success : AppTheme.warning) {
            if skipped {
                Text(LE("تعرف هذه الوحدة، فتجاوزنا دروسها. تبقى مفتوحة لك في «الدروس»، ونتأكد منها بعد أيام.", "You know this unit, so its lessons are skipped. They stay open in Lessons, and we check again in a few days.")).font(.headline)
            }
            Text(passed ? (stage.isMastered ? LE("أتقنت هذه الوحدة: نجحت فيها مرتين تفصل بينهما أيام.", "You have mastered this unit: you passed it twice, days apart.")
                                              : LE("نجحت. نعيد اختبارها بأسئلة أخرى بعد ثلاثة أيام، فإن نجحت حُسبت متقنة.", "Passed. In three days we test it again with other questions; pass that and it counts as mastered."))
                        : LE("لم تُتقن بعد. راجع هذه الدروس ثم أعد الاختبار بأسئلة أخرى.", "Not yet. Go over these lessons, then take it again with other questions."))
            ForEach(UnitMastery.lessons(teaching: missed, in: unit)) { lesson in NavigationLink(LE(lesson.titleAr, lesson.titleEn)) { LessonPlayerView(lesson: lesson) } }
            Button(LE("اختبار جديد", "New test")) { attempt += 1; answers = [:]; typed = [:]; missed = []; self.score = nil; skipped = false; Task { await refresh() } }.buttonStyle(.bordered)
        }
    }

    private func mark(_ paper: UnitMastery.Paper) {
        let wrongChoice = paper.choice.filter { answers[$0.id] != $0.answer }.map(\.answer)
        let wrongTyped = paper.typed.filter { StringSimilarity.score($0.english, typed[$0.id] ?? "") < 0.88 }.map(\.english)
        let whole = sentences, wrongWhole = whole.filter { !$0.isCorrect(typed[$0.id] ?? "") }.map(\.answer)
        missed = Set(wrongChoice + wrongTyped + wrongWhole)
        let total = max(1, paper.choice.count + paper.typed.count + whole.count)
        let value = Double(total - wrongChoice.count - wrongTyped.count - wrongWhole.count) / Double(total)
        let complete = !whole.isEmpty
        score = value
        FeedbackSoundEngine.shared.play(value >= UnitMastery.passMark ? .milestone : .info)
        AccessibilityNotification.Announcement(LfE("نتيجتك %@ بالمئة. التفاصيل في أعلى الصفحة.", "You scored %@ percent. Details are at the top.", "\(Int((value * 100).rounded()))")).post()
        Task {
            // Missed words come back at once, whatever their review date was.
            let words = unit.lessons.flatMap(\.vocabulary).filter { missed.contains($0.english) }
            await container.vocabularyRepository.add(words: words)
            for word in words { await container.vocabularyRepository.grade(cardID: word.id, grade: .again, now: .now) }
            // Days after the first pass, this is the second check. A score under the pass mark never counts as a success.
            let id = UnitMastery.knowledgeID(unit)
            let counted = value >= UnitMastery.passMark ? value : min(value, DelayedMastery.passMark - 0.01)
            await container.progressRepository.recordPracticeSession(.init(
                id: UUID().uuidString, domain: .vocabulary, sourceID: stage.isAsked ? DelayedMastery.laterID(id) : id, titleAr: unit.titleAr,
                level: level, score: counted, minutes: StudyClock.minutes(usual: 8), createdAt: .now, details: []))
            if value >= Journey.skipMark, complete {
                let progress = await container.progressRepository.snapshot(), known = unit.lessons.filter { !Journey.isOver($0, progress) }
                for lesson in known { await container.progressRepository.recordKnowledge(itemID: Journey.skipID(lesson.id), score: value, at: .now) }
                skipped = !known.isEmpty
            }
            await refresh()
            await container.session.award(points: 10 + Int(value * 20))
        }
    }
}

/// The last piece of a level: a real call, a spoken story and a piece of writing.
struct LevelProjectView: View {
    let level: CEFRLevel

    struct Brief { let call: String; let story: String; let writing: String; let writingAr: String; let words: Int }

    static func brief(_ level: CEFRLevel) -> Brief {
        switch level {
        case .a0: return Brief(call: "You are at a small shop on your first day in a new country; the tutor is the friendly shopkeeper. Buy three things and say your name and where you are from.",
                               story: "Talk about your family: who they are, their names, and one thing each person likes.",
                               writing: "Write a short message to a new neighbour. Say your name, where you are from, and one thing you like.", writingAr: "اكتب رسالة قصيرة إلى جار جديد: اسمك، ومن أين أنت، وشيء تحبه.", words: 20)
        case .a1: return Brief(call: "Your hotel room has no hot water and you must leave early tomorrow; the tutor is the receptionist. Explain both and agree on what happens next.",
                               story: "Tell the story of one full day last week, from the morning to the night.",
                               writing: "Write to a friend who will stay at your home for two nights. Explain how to get there, when to arrive, and what you will do together.", writingAr: "اكتب إلى صديق سيبيت عندك ليلتين: كيف يصل، ومتى يأتي، وماذا ستفعلان معًا.", words: 50)
        case .a2: return Brief(call: "A phone you bought online arrived broken; the tutor works in customer service and first offers only a repair. Explain what happened and get what you want politely.",
                               story: "Tell the story of a trip or plan that went wrong, and how you solved it.",
                               writing: "Write an email to a language school asking about a summer course. Ask about dates, price, class size, and somewhere to stay.", writingAr: "راسل معهد لغة واسأل عن دورة صيفية: المواعيد والسعر وعدد الطلاب والسكن.", words: 80)
        case .b1: return Brief(call: "You share a flat with the tutor, who plays loud music when you have to sleep early for work. Raise it calmly, listen to their side, and find a rule you both accept.",
                               story: "Tell a story about someone who taught you something without meaning to.",
                               writing: "Your city wants to close one street to cars at weekends. Write to the council with your opinion, one reason against your view, and your answer to it.", writingAr: "تريد مدينتك إغلاق شارع أمام السيارات في عطلة الأسبوع. اكتب رأيك إلى المجلس، وحجة ضده، وردك عليها.", words: 130)
        case .b2: return Brief(call: "You are asking your manager, the tutor, to let your team work from home two days a week. The manager worries about new staff and missed messages. Persuade them with a trial that can be measured.",
                               story: "Tell the story of a decision that looked wrong at first, and what changed your mind about it.",
                               writing: "Write a report for a library that is losing young visitors. Describe the problem, compare two solutions, and recommend one.", writingAr: "اكتب تقريرًا لمكتبة يقل زوارها من الشباب: صف المشكلة، وقارن حلّين، وأوصِ بأحدهما.", words: 190)
        case .c1: return Brief(call: "You are mediating between two departments that blame each other for a late project; the tutor speaks for both, one after the other. Restate each side fairly, find what they really disagree about, and close with a commitment from each.",
                               story: "Tell a story whose meaning changes in the last sentence.",
                               writing: "Write an essay on whether convenience makes people less capable. Define what you mean by capable, take a position, and deal with the strongest objection.", writingAr: "اكتب مقالًا: هل تجعل الراحةُ الناسَ أقل قدرة؟ عرّف القدرة، وحدد موقفك، وعالج أقوى اعتراض.", words: 260)
        }
    }

    @EnvironmentObject private var container: AppContainer
    @State private var done: Set<String> = []

    var body: some View {
        let brief = Self.brief(level)
        List {
            Section {
                Text(LfE("مشروع المستوى %@", "Level %@ project", level.rawValue)).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(LE("ثلاث مهام تستخدم فيها كل ما تعلمته. ترتيبها لك، ويمكنك إعادة أي مهمة.", "Three tasks that use everything you learned. Do them in any order, and repeat any of them."))
            }
            Section(task(LE("١. مكالمة", "1. A call"), "call")) {
                SpokenEnglish(brief.call)
                NavigationLink(LE("ابدأ المكالمة", "Start the call")) {
                    LiveTutorCallView(customScenario: brief.call, onReport: { report in if (report.numbers?.learnerWords ?? 0) >= 30 { finish("call", 0.8) } })
                }
            }
            Section(task(LE("٢. قصة بصوتك", "2. A story in your voice"), "story")) {
                SpokenEnglish(brief.story)
                NavigationLink(LE("احكِ القصة", "Tell the story")) {
                    OneMinuteTalkView(fixedTopic: brief.story, onDone: { report in if report.numbers.words >= 25 { finish("story", min(1, Double(report.numbers.wordsPerMinute) / 110)) } })
                }
            }
            Section(task(LE("٣. كتابة", "3. Writing"), "writing")) {
                SpokenEnglish(brief.writing)
                Text(brief.writingAr).foregroundStyle(.secondary)
                NavigationLink(LE("اكتب", "Write")) { ProjectWritingView(level: level, brief: brief) { finish("writing", $0) } }
            }
            if done.count == 3 { Section { Label(LE("أنهيت مشروع هذا المستوى. أحسنت!", "You finished this level's project. Well done!"), systemImage: "trophy.fill").font(.headline) } }
        }
        .diagnosticsScreen("LevelProject")
        .navigationTitle(LE("المشروع النهائي", "Final project"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let states = await container.progressRepository.snapshot().knowledgeStates
            done = Set(Journey.projectParts.filter { states[id($0)] != nil })
        }
    }

    private func id(_ part: String) -> String { Journey.projectID(level, part) }
    private func task(_ title: String, _ part: String) -> String { done.contains(part) ? title + LE(" (مكتملة)", " (done)") : title }

    private func finish(_ part: String, _ score: Double) {
        done.insert(part)
        FeedbackSoundEngine.shared.play(done.count == 3 ? .milestone : .lessonComplete)
        Task {
            await container.progressRepository.recordKnowledge(itemID: id(part), score: score, at: .now)
            await container.session.award(points: 30)
        }
    }
}

private struct ProjectWritingView: View {
    let level: CEFRLevel
    let brief: LevelProjectView.Brief
    let onDone: (Double) -> Void
    @State private var text = ""
    @State private var result: WritingResult?
    @State private var busy = false
    @State private var problem: String?

    private var count: Int { text.split(whereSeparator: \.isWhitespace).count }

    var body: some View {
        Form {
            Section { SpokenEnglish(brief.writing); Text(brief.writingAr).foregroundStyle(.secondary) }
            Section(LfE("%@ كلمة من %@ على الأقل", "%@ words of at least %@", "\(count)", "\(brief.words)")) {
                TextEditor(text: $text).frame(minHeight: 200).environment(\.layoutDirection, .leftToRight).accessibilityLabel(LE("نصك", "Your text"))
                Button { Task { await send() } } label: { if busy { ProgressView(LE("يُقرأ نصك…", "Reading your text…")) } else { Text(LE("سلّم النص", "Hand it in")) } }
                    .disabled(busy || count < brief.words)
                if let problem { Text(problem) }
            }
            if let result {
                Section(result.score.map { LfE("النتيجة %@ من 100", "Score %@ of 100", "\($0)") } ?? LE("الملاحظات", "Feedback")) {
                    SpokenEnglish(result.feedbackAr)
                    ForEach(result.corrections) { item in
                        VStack(alignment: .leading) {
                            SpokenEnglish(LfE("كتبت: %@", "You wrote: %@", item.original))
                            SpokenEnglish(LfE("الأفضل: %@", "Better: %@", item.replacement)).fontWeight(.semibold)
                            SpokenEnglish(item.reasonAr).font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .navigationTitle(LE("كتابة المشروع", "Project writing"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func send() async {
        busy = true
        defer { busy = false }
        problem = nil
        do {
            let value = try await AIStudioService().correctWriting(text: text, level: level.rawValue, task: brief.writing)
            result = value
            AccessibilityNotification.Announcement(value.score.map { LfE("النتيجة %@ من 100", "Score %@ of 100", "\($0)") } ?? LE("وصلت الملاحظات", "Feedback is ready")).post()
            onDone(Double(value.score ?? 70) / 100)
        } catch { problem = error.localizedDescription }
    }
}
