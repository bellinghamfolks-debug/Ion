import SwiftUI

/// Every track outside the main course, one row each.
struct TracksView: View {
    var body: some View {
        List {
            Section(LE("من البداية", "From the very start")) {
                link(LE("الحروف والأصوات والتهجئة", "Letters, sounds and spelling"), LE("لمن يبدأ القراءة بالإنجليزية من الصفر", "For anyone starting to read English from zero"), "textformat.abc") { FoundationTrackView() }
                link(LE("القراءة بنقاط برايل الإنجليزية", "English braille"), LE("الحروف والاختصارات الشائعة على السطر الإلكتروني", "Letters and common wordsigns, on a braille display"), "circle.grid.2x2.fill") { BrailleTrackView() }
            }
            Section(LE("مفردات وتعابير", "Words and expressions")) {
                link(LE("المفردات الأكثر استخدامًا", "Most-used words"), LE("مجموعات من عشر كلمات داخل عبارات حقيقية", "Sets of ten, each word inside a real phrase"), "text.book.closed.fill") { ExtraWordsView() }
                link(LE("أفعال مركبة وتعابير وعبارات جاهزة", "Phrasal verbs, idioms and ready phrases"), LE("بمعانيها الحقيقية ومواقف استخدامها", "With real meanings and when to use them"), "quote.bubble.fill") { PhraseSetsView() }
                link(LE("قواعد بالمقارنة مع العربية", "Grammar compared with Arabic"), LE("لماذا يخطئ المتحدث بالعربية هنا، وكيف يتجنب الخطأ", "Why Arabic speakers slip here, and how to avoid it"), "arrow.left.arrow.right") { ContrastView() }
            }
            Section(LE("لهدف محدد", "For a goal")) {
                link(LE("الإنجليزية لمهنتك", "English for your job"), LE("أعمال وصحة وتقنية وسفر", "Business, health, technology and travel"), "briefcase.fill") { CareerTracksView() }
                link(LE("نماذج STEP كاملة", "Full STEP mock tests"), LE("مئة سؤال موزعة كالاختبار الحقيقي", "A hundred questions, divided like the real test"), "doc.text.fill") { STEPFormsView() }
            }
        }
        .diagnosticsScreen("Tracks")
        .navigationTitle(LE("مسارات إضافية", "More tracks"))
    }

    private func link<Destination: View>(_ title: String, _ detail: String, _ icon: String, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink { destination() } label: { LibraryRow(title: title, detail: detail, icon: icon) }
    }
}

// MARK: - Foundation

struct FoundationTrackView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var lessons: [FoundationLesson] = []
    @State private var finished: Set<String> = []

    var body: some View {
        List(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
            NavigationLink { FoundationLessonView(lesson: lesson) } label: {
                LibraryRow(title: "\(index + 1). \(lesson.titleAr)", detail: lesson.title, icon: "textformat.abc", done: finished.contains(lesson.id))
            }
        }
        .diagnosticsScreen("Foundation")
        .navigationTitle(LE("الحروف والأصوات", "Letters and sounds"))
        .task {
            lessons = await LibraryStore.shared.foundation()
            finished = await container.finishedLibraryIDs()
        }
    }
}

struct FoundationLessonView: View {
    let lesson: FoundationLesson
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SpokenEnglish(lesson.titleAr).font(.title.bold()).accessibilityAddTraits(.isHeader)
                SpokenEnglish(lesson.introAr)
                ForEach(lesson.items) { item in
                    Button { textToSpeech.speak(item.en, accent: settings.accentVariant, rate: 0.36) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            SpokenEnglish(item.en).font(.title2.bold())
                            // Spelled out as letters, so VoiceOver and braille give each one.
                            SpokenEnglish(item.spell).font(.headline).foregroundStyle(AppTheme.brand)
                            Text(item.ar)
                            SpokenEnglish(item.tipAr).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(LE("انقر مرتين لسماعها", "Double-tap to hear it"))
                    .accessibilityAction(named: LE("تهجّها حرفًا حرفًا", "Spell it out")) {
                        textToSpeech.speak(item.spell.replacingOccurrences(of: " ", with: ", "), accent: settings.accentVariant, rate: 0.36)
                    }
                }
                InfoCard(title: LE("الآن قلها", "Now say it"), systemImage: "mic.fill") {
                    ForEach(lesson.say, id: \.self) { text in
                        NavigationLink { SpeechDrillView(text: text) } label: { SpokenEnglish(text).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
                    }
                }
                QuizBlock(questions: lesson.quiz) { score in
                    Task { await container.finishedLibrary(lesson.id, title: lesson.titleAr, domain: .reading, level: "A0", score: score, minutes: 6) }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { textToSpeech.stop() }
    }
}

// MARK: - Phrases

struct PhraseSetsView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var sets: [PhraseSet] = []
    @State private var finished: Set<String> = []

    var body: some View {
        List {
            ForEach([("phrasal", LE("أفعال مركبة", "Phrasal verbs")), ("idiom", LE("تعابير اصطلاحية", "Idioms")), ("chunk", LE("عبارات جاهزة", "Ready phrases"))], id: \.0) { kind, title in
                let group = sets.filter { $0.kind == kind }
                if !group.isEmpty {
                    Section(title) {
                        ForEach(group) { set in
                            NavigationLink { PhraseSetView(phrases: set) } label: {
                                LibraryRow(title: set.title, detail: set.titleAr, icon: "quote.bubble.fill", done: finished.contains(set.id))
                            }
                        }
                    }
                }
            }
        }
        .diagnosticsScreen("Phrases")
        .navigationTitle(LE("تعابير وعبارات", "Expressions"))
        .task {
            sets = await LibraryStore.shared.phrases()
            finished = await container.finishedLibraryIDs()
        }
    }
}

struct PhraseSetView: View {
    let phrases: PhraseSet
    @EnvironmentObject private var container: AppContainer
    @State private var added = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SpokenEnglish(phrases.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(phrases.titleAr).foregroundStyle(.secondary)
                ForEach(phrases.items) { item in
                    InfoCard(title: item.en, systemImage: "quote.bubble.fill") {
                        WordRow(english: item.en, arabic: item.ar, example: item.ex)
                        Text(item.exAr).font(.subheadline).foregroundStyle(.secondary)
                        SpokenEnglish(item.noteAr).font(.subheadline)
                    }
                }
                Button(added ? LE("أُضيفت إلى مراجعتك", "Added to your review") : LE("أضف المجموعة كلها إلى مراجعتي", "Add the whole set to my review"),
                       systemImage: added ? "checkmark.circle.fill" : "plus.circle.fill") {
                    added = true
                    Task {
                        await container.vocabularyRepository.add(words: phrases.items.map {
                            VocabularyWord(id: "phrase-\(phrases.id)-" + $0.en.replacingOccurrences(of: " ", with: "-"), english: $0.en, arabic: $0.ar, example: $0.ex,
                                           exampleArabic: $0.exAr, partOfSpeech: "phrase", phonetic: nil)
                        })
                        FeedbackSoundEngine.shared.play(.saved)
                    }
                }
                .disabled(added)
                QuizBlock(questions: Self.quiz(for: phrases), title: LE("أي عبارة تناسب المعنى؟", "Which phrase fits the meaning?")) { score in
                    Task { await container.finishedLibrary(phrases.id, title: phrases.titleAr, domain: .vocabulary, level: phrases.items.first?.level ?? "B1", score: score, minutes: 5) }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }

    /// From the set's own phrases, the same every time.
    static func quiz(for phrases: PhraseSet) -> [LibraryQuiz] {
        guard phrases.items.count >= 3 else { return [] }
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed(phrases.id))
        return phrases.items.shuffled(using: &generator).prefix(6).map { item in
            let others = phrases.items.filter { $0.en != item.en && $0.ar != item.ar }.shuffled(using: &generator).prefix(2)
            return LibraryQuiz(q: item.ar, choices: ([item.en] + others.map(\.en)).shuffled(using: &generator), answer: item.en, why: "\(item.ex)\n\(item.exAr)")
        }
    }
}

// MARK: - Grammar by contrast

struct ContrastView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var lessons: [ContrastLesson] = []
    @State private var finished: Set<String> = []

    var body: some View {
        List(lessons) { lesson in
            NavigationLink { ContrastLessonView(lesson: lesson) } label: {
                LibraryRow(title: lesson.titleAr, detail: "\(lesson.title) • \(lesson.level)", icon: "arrow.left.arrow.right", done: finished.contains(lesson.id))
            }
        }
        .diagnosticsScreen("Contrast")
        .navigationTitle(LE("بين العربية والإنجليزية", "Arabic and English"))
        .task {
            lessons = await LibraryStore.shared.contrast()
            finished = await container.finishedLibraryIDs()
        }
    }
}

struct ContrastLessonView: View {
    let lesson: ContrastLesson
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SpokenEnglish(lesson.titleAr).font(.title.bold()).accessibilityAddTraits(.isHeader)
                InfoCard(title: LE("في العربية", "In Arabic"), systemImage: "a.circle") { SpokenEnglish(lesson.arabicWay) }
                InfoCard(title: LE("في الإنجليزية", "In English"), systemImage: "e.circle") { SpokenEnglish(lesson.englishWay) }
                InfoCard(title: LE("أخطاء شائعة", "Common mistakes"), systemImage: "exclamationmark.bubble.fill", tint: AppTheme.streak) {
                    ForEach(lesson.mistakes) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            SpokenEnglish(LfE("خطأ: %@", "Wrong: %@", item.wrong))
                            SpokenEnglish(LfE("الصواب: %@", "Right: %@", item.right)).fontWeight(.semibold)
                            SpokenEnglish(item.whyAr).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                InfoCard(title: LE("أمثلة", "Examples"), systemImage: "text.quote") { ForEach(lesson.examples) { WordRow(english: $0.en, arabic: $0.ar) } }
                QuizBlock(questions: lesson.quiz) { score in
                    Task { await container.finishedLibrary(lesson.id, title: lesson.titleAr, domain: .grammar, level: lesson.level, score: score, minutes: 7) }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Extended vocabulary

struct ExtraWordsView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var words: [ExtraWord] = []
    @State private var known: Set<String> = []
    @State private var level = "A1"
    @State private var loaded = false

    /// Ten at a time, in order of how often people use them.
    private var sets: [[ExtraWord]] {
        let list = words.filter { $0.l == level }
        return stride(from: 0, to: list.count, by: 10).map { Array(list[$0..<min($0 + 10, list.count)]) }
    }

    var body: some View {
        List {
            Picker(LE("المستوى", "Level"), selection: $level) { ForEach(["A1", "A2", "B1", "B2", "C1"], id: \.self) { Text($0).tag($0) } }
            ForEach(Array(sets.enumerated()), id: \.offset) { index, set in
                let done = set.allSatisfy { known.contains($0.id) }
                NavigationLink { ExtraWordSetView(words: set) } label: {
                    LibraryRow(title: LfE("المجموعة %@", "Set %@", "\(index + 1)"), detail: set.prefix(4).map(\.w).joined(separator: ", ") + "…", icon: "text.book.closed.fill", done: done)
                }
            }
        }
        .diagnosticsScreen("ExtraWords")
        .navigationTitle(LE("المفردات الأكثر استخدامًا", "Most-used words"))
        .task {
            if !loaded {
                loaded = true
                level = session.selectedLevel == .a0 ? "A1" : session.selectedLevel.rawValue
                words = await LibraryStore.shared.extraWords()
            }
            known = Set(await container.vocabularyRepository.allCards().map(\.id))
        }
    }
}

struct ExtraWordSetView: View {
    let words: [ExtraWord]
    @EnvironmentObject private var container: AppContainer
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(words) { word in
                    InfoCard(title: word.w, systemImage: "text.book.closed.fill") {
                        WordRow(english: word.w, arabic: word.ar, example: word.ex)
                        Text(word.exAr).font(.subheadline).foregroundStyle(.secondary)
                        SpokenEnglish("\(word.chunk) = \(word.chunkAr)").fontWeight(.semibold)
                        Text(word.ipa).font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }
                QuizBlock(questions: ClozeQuiz.make(words.map(\.vocabulary)), title: LE("أكمل الجملة", "Complete the sentence")) { score in
                    Task {
                        await container.vocabularyRepository.add(words: words.map(\.vocabulary))
                        saved = true
                        await container.finishedLibrary("words-" + (words.first?.w ?? ""), title: LE("مفردات", "Vocabulary"), domain: .vocabulary, level: words.first?.l ?? "A1", score: score, minutes: 5)
                    }
                }
                if saved { Text(LE("أُضيفت الكلمات العشر إلى مراجعتك.", "All ten words are in your review now.")).font(.headline) }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Careers

struct CareerTracksView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var lessons: [LibraryPiece] = []
    @State private var finished: Set<String> = []
    private let areas = [("business", LE("الأعمال", "Business")), ("health", LE("الصحة", "Health")), ("tech", LE("التقنية", "Technology")), ("travel", LE("السفر والضيافة", "Travel and hospitality")),
                         ("advanced", LE("مواقف مهنية متقدمة", "Advanced professional situations"))]

    var body: some View {
        List {
            ForEach(areas, id: \.0) { area, title in
                Section(title) {
                    ForEach(lessons.filter { $0.area == area }) { lesson in
                        NavigationLink { PieceView(piece: lesson, domain: .speaking) } label: {
                            LibraryRow(title: lesson.title, detail: "\(lesson.titleAr) • \(lesson.level)", icon: "briefcase.fill", done: finished.contains(lesson.id))
                        }
                    }
                }
            }
        }
        .diagnosticsScreen("Careers")
        .navigationTitle(LE("الإنجليزية لمهنتك", "English for your job"))
        .task {
            lessons = await LibraryStore.shared.careers()
            finished = await container.finishedLibraryIDs()
        }
    }
}

// MARK: - STEP

struct STEPFormsView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var forms: [STEPForm] = []
    @State private var history: [PracticeSessionRecord] = []

    var body: some View {
        List {
            Section {
                ForEach(Array(forms.enumerated()), id: \.element.id) { index, form in
                    let best = history.filter { $0.sourceID == LibraryBookmarks.knowledgeID(form.id) }.map(\.score).max()
                    NavigationLink { STEPTestView(form: form, number: index + 1) } label: {
                        LibraryRow(title: LfE("النموذج %@", "Test %@", "\(index + 1)"),
                                   detail: best.map { LfE("أفضل نتيجة: %@ من 100", "Best: %@ of 100", "\(Int(($0 * 100).rounded()))") } ?? LE("لم تجرّبه بعد", "Not tried yet"), icon: "doc.text.fill", done: best != nil)
                    }
                }
            } footer: {
                Text(LE("أسئلة أصلية كُتبت للتدريب على هيئة الاختبار: القراءة ٤٠، والتراكيب ٣٠، والاستماع ٢٠، والتحليل الكتابي ١٠. النتيجة تقديرية وليست رسمية.",
                        "Original questions in the shape of the test: reading 40, structure 30, listening 20, compositional analysis 10. The score is an estimate, not official."))
            }
        }
        .diagnosticsScreen("STEP")
        .navigationTitle(LE("نماذج STEP", "STEP tests"))
        .task {
            forms = await LibraryStore.shared.stepForms()
            history = await container.progressRepository.snapshot().practiceSessions
        }
    }
}

struct STEPTestView: View {
    let form: STEPForm
    let number: Int
    @EnvironmentObject private var container: AppContainer
    @ObservedObject private var player = LongPlayer.shared
    @State private var answers: [String: String] = [:]
    @State private var started: Date?
    @State private var finished = false
    @State private var played: Set<Int> = []

    private struct Part { let title: String; let questions: [(key: String, item: LibraryQuiz)] }

    private var parts: [Part] {
        func keyed(_ prefix: String, _ list: [LibraryQuiz]) -> [(String, LibraryQuiz)] { list.enumerated().map { ("\(prefix)-\($0.offset)", $0.element) } }
        return [
            Part(title: LE("القراءة", "Reading"), questions: form.reading.enumerated().flatMap { keyed("r\($0.offset)", $0.element.quiz) }),
            Part(title: LE("التراكيب النحوية", "Structure"), questions: keyed("s", form.structure)),
            Part(title: LE("الاستماع", "Listening"), questions: form.listening.enumerated().flatMap { keyed("l\($0.offset)", $0.element.quiz) }),
            Part(title: LE("التحليل الكتابي", "Compositional analysis"), questions: keyed("a", form.analysis))
        ]
    }

    var body: some View {
        Group {
            if started == nil {
                VStack(alignment: .leading, spacing: 16) {
                    Text(LfE("نموذج STEP رقم %@", "STEP test %@", "\(number)")).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text(LE("يستغرق قرابة ساعتين ونصف. لا تظهر الإجابات حتى تنهي الاختبار، ويُشغَّل كل مقطع استماع مرة واحدة.",
                            "It takes about two and a half hours. Answers stay hidden until you finish, and each recording plays once."))
                    PrimaryButton(title: LE("ابدأ الاختبار", "Start the test"), systemImage: "play.fill") { started = .now }
                    Spacer()
                }
                .padding(AppTheme.screenPadding)
            } else {
                test
            }
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if player.sourceID.hasPrefix(form.id) { player.stop() } }
    }

    private var total: Int { parts.reduce(0) { $0 + $1.questions.count } }
    private func correct(_ part: Part) -> Int { part.questions.filter { answers[$0.key] == $0.item.answer }.count }

    private var test: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if finished { results }
                header(parts[0].title)
                ForEach(Array(form.reading.enumerated()), id: \.offset) { index, passage in
                    SpokenEnglish(passage.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    ForEach(Array(passage.passage.components(separatedBy: "\n").filter { !$0.isEmpty }.enumerated()), id: \.offset) { _, paragraph in SpokenEnglish(paragraph) }
                    questions(passage.quiz, prefix: "r\(index)")
                }
                header(parts[1].title)
                questions(form.structure, prefix: "s")
                header(parts[2].title)
                ForEach(Array(form.listening.enumerated()), id: \.offset) { index, recording in
                    Button { play(recording, index) } label: {
                        Label(played.contains(index) && !finished ? LE("شُغّل المقطع", "Already played") : LfE("شغّل المقطع %@", "Play recording %@", "\(index + 1)"), systemImage: "play.circle.fill")
                            .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(played.contains(index) && !finished)
                    if finished { ForEach(Array(recording.lines.enumerated()), id: \.offset) { _, line in SpokenEnglish("\(line.speaker): \(line.text)") } }
                    questions(recording.quiz, prefix: "l\(index)")
                }
                header(parts[3].title)
                questions(form.analysis, prefix: "a")
                if !finished {
                    PrimaryButton(title: LfE("أنهِ الاختبار (أجبت عن %@ من %@)", "Finish (%@ of %@ answered)", "\(answers.count)", "\(total)"), systemImage: "checkmark.circle.fill") { finish() }
                }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    private func header(_ title: String) -> some View { Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader).padding(.top, 10) }

    private func questions(_ list: [LibraryQuiz], prefix: String) -> some View {
        ForEach(Array(list.enumerated()), id: \.offset) { index, item in
            let key = "\(prefix)-\(index)"
            VStack(alignment: .leading, spacing: 8) {
                SpokenEnglish("\(index + 1). \(item.q.replacingOccurrences(of: "____", with: LE(" (فراغ) ", " (blank) ")))").font(.body.weight(.semibold))
                ForEach(item.choices, id: \.self) { choice in
                    Button { answers[key] = choice } label: {
                        HStack {
                            Image(systemName: symbol(choice, item, key)).accessibilityHidden(true)
                            SpokenEnglish(choice).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(finished)
                    .accessibilityAddTraits(answers[key] == choice ? [.isButton, .isSelected] : .isButton)
                    .accessibilityValue(finished && choice == item.answer ? LE("الإجابة الصحيحة", "Right answer") : "")
                }
                if finished { SpokenEnglish(item.why).font(.subheadline).foregroundStyle(.secondary) }
            }
            .padding(12)
            .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
        }
    }

    private func symbol(_ choice: String, _ item: LibraryQuiz, _ key: String) -> String {
        if finished, choice == item.answer { return "checkmark.circle.fill" }
        if answers[key] == choice { return finished ? "xmark.circle.fill" : "largecircle.fill.circle" }
        return "circle"
    }

    private var results: some View {
        InfoCard(title: LfE("نتيجتك: %@ من %@", "Your score: %@ of %@", "\(parts.reduce(0) { $0 + correct($1) })", "\(total)"), systemImage: "chart.bar.fill") {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in Text("\(part.title): " + LfE("%@ من %@", "%@ of %@", "\(correct(part))", "\(part.questions.count)")) }
            if let weakest = parts.filter({ !$0.questions.isEmpty }).min(by: { Double(correct($0)) / Double($0.questions.count) < Double(correct($1)) / Double($1.questions.count) }) {
                Text(LfE("ابدأ بمراجعة: %@", "Review first: %@", weakest.title)).font(.headline)
            }
            Text(LE("كل سؤال أدناه تحته إجابته وسببها.", "Every question below now shows its answer and the reason."))
        }
    }

    private func play(_ recording: STEPForm.Recording, _ index: Int) {
        played.insert(index)
        player.play(recording.lines.enumerated().map { .init(kind: .say(text: $0.element.text, voice: $0.element.voice, style: "dialogue"), line: $0.offset) },
                    title: LE("استماع STEP", "STEP listening"), sourceID: "\(form.id)-\(index)")
    }

    private func finish() {
        player.stop()
        finished = true
        let score = Double(parts.reduce(0) { $0 + correct($1) }) / Double(max(1, total))
        let minutes = Int(Date().timeIntervalSince(started ?? .now) / 60)
        AccessibilityNotification.Announcement(LfE("نتيجتك %@ من 100. التفاصيل في أعلى الصفحة.", "You scored %@ of 100. Details are at the top.", "\(Int((score * 100).rounded()))")).post()
        Task { await container.finishedLibrary(form.id, title: LfE("نموذج STEP %@", "STEP test %@", "\(number)"), domain: .reading, level: "B2", score: score, minutes: min(180, minutes)) }
    }
}
