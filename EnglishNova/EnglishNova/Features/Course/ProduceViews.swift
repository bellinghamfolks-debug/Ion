import SwiftUI

/// Sentences to write, one at a time. Two tries each; what was missed comes back at the end.
struct ProduceBlock: View {
    let tasks: [ProduceTask]
    var title = LE("اكتبها بنفسك", "Write it yourself")
    /// Where the mistakes are said to come from in the mistake notebook.
    var source = ""
    /// Each sentence as it is answered the first time round.
    var onTask: (ProduceTask, Bool) -> Void = { _, _ in }
    var onFinish: (Double) -> Void = { _ in }

    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var queue: [ProduceTask] = []
    @State private var position = 0
    @State private var text = ""
    @State private var phase: Phase = .writing
    @State private var points = 0.0
    @State private var clean = 0
    @State private var finished = false
    @State private var lastMistake: String?
    @FocusState private var writing: Bool
    @AccessibilityFocusState private var heading: Bool
    @AccessibilityFocusState private var feedback: Bool

    enum Phase: Equatable {
        case writing
        /// One wrong try, and what to look at.
        case again(String)
        case done(right: Bool)
        /// A reply can be good without being on any list: the learner compares it with the models.
        case compare
    }

    private var current: ProduceTask? { queue.indices.contains(position) ? queue[position] : nil }
    private var isRepeat: Bool { position >= tasks.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if finished {
                InfoCard(title: LfE("أصبت %@ من %@ من أول محاولة", "%@ of %@ right the first time", "\(clean)", "\(tasks.count)"), systemImage: "checkmark.seal.fill", tint: AppTheme.success) {
                    Text(clean == tasks.count ? LE("كتبتها كلها دون مساعدة.", "You wrote every one without help.")
                                              : LE("ما أخطأت فيه حُفظ في دفتر أخطائك وسيعود إليك.", "What you missed is in your mistake notebook and will come back."))
                    Button(LE("أعدها من البداية", "Do them again")) { restart() }.buttonStyle(.bordered)
                }
                .accessibilityFocused($feedback)
            } else if let task = current {
                card(task)
            }
        }
        .onAppear { if queue.isEmpty { queue = tasks } }
    }

    private func card(_ task: ProduceTask) -> some View {
        InfoCard(title: isRepeat ? LE("مرة ثانية", "Once more") : LfE("الجملة %@ من %@", "Sentence %@ of %@", "\(position + 1)", "\(tasks.count)"), systemImage: "square.and.pencil") {
            SpokenEnglish(task.ask).fontWeight(.semibold).accessibilityFocused($heading)
            if !task.given.isEmpty {
                SpokenEnglish(task.given.spokenGaps).font(.title3)
            }
            TextField(task.kind == .fill ? LE("اكتب ما ينقص فقط", "Write only what is missing") : LE("اكتب الجملة بالإنجليزية", "Write the sentence in English"), text: $text, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .environment(\.layoutDirection, .leftToRight)
                .keyboardType(.asciiCapable)
                .autocorrectionDisabled()
                .textInputAutocapitalization(task.kind == .fill ? .never : .sentences)
                .focused($writing)
                .submitLabel(.done)
                .disabled(isDone)
                .accessibilityIdentifier("produce.answer")
            switch phase {
            case .writing: EmptyView()
            case .again(let hint): SpokenEnglish(hint).foregroundStyle(AppTheme.streak).accessibilityFocused($feedback)
            case .done(let right): answer(task, right: right)
            case .compare: compare(task)
            }
            if !isDone {
                PrimaryButton(title: LE("تحقق", "Check"), systemImage: "checkmark", isDisabled: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { check(task) }
                    .accessibilityIdentifier("produce.check")
                Button(LE("أظهر الجواب", "Show the answer")) { reveal(task) }.frame(minHeight: 44)
                    .accessibilityIdentifier("produce.reveal")
            }
        }
    }

    private var isDone: Bool {
        switch phase {
        case .done, .compare: return true
        case .writing, .again: return false
        }
    }

    @ViewBuilder
    private func compare(_ task: ProduceTask) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LE("ردك قد يكون صحيحًا بكلمات أخرى. قارنه بهذه الردود:", "Your reply may be right in other words. Compare it with these:")).font(.headline)
            ForEach(task.answers, id: \.self) { SpokenEnglish($0) }
            SpokenEnglish(task.why)
        }
        .accessibilityElement(children: .combine)
        .accessibilityFocused($feedback)
        PrimaryButton(title: LE("ردي مناسب مثلها", "My reply works too"), systemImage: "checkmark") {
            if !isRepeat { points += 1; clean += 1 }
            next()
        }
        Button(LE("أحتاج إعادتها", "I need to do it again")) { reveal(task) }.frame(minHeight: 44)
    }

    @ViewBuilder
    private func answer(_ task: ProduceTask, right: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SpokenEnglish(right ? LE("صحيح", "Correct") : LfE("الجواب: %@", "Answer: %@", "\u{2068}\(full(task))\u{2069}")).font(.headline)
            SpokenEnglish(task.why)
            let others = task.answers.filter { AnswerChecker.plain($0) != AnswerChecker.plain(right ? text : task.answers[0]) }
            if !others.isEmpty, task.kind != .pt { SpokenEnglish(LfE("يصح أيضًا: %@", "Also right: %@", others.prefix(3).joined(separator: " / "))).font(.subheadline) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityFocused($feedback)
        HStack(spacing: 10) {
            Button(LE("استمع", "Listen"), systemImage: "speaker.wave.2.fill") { textToSpeech.speak(full(task), accent: settings.accentVariant) }
            // A translation or a reply can be right in more ways than any list holds.
            if !right, task.kind == .tr, !text.isEmpty {
                Button(LE("جوابي بالمعنى نفسه", "Mine means the same")) { acceptOwn(task) }
            }
        }
        .buttonStyle(.bordered)
        PrimaryButton(title: position + 1 < queue.count ? LE("التالي", "Next") : LE("النتيجة", "Result"), systemImage: "arrow.forward") { next() }
            .accessibilityIdentifier("produce.next")
    }

    /// The whole sentence, with the gaps filled.
    private func full(_ task: ProduceTask) -> String {
        let first = task.answers[0]
        guard task.kind == .fill, task.given.components(separatedBy: "____").count == 2 else { return first }
        return task.given.replacingOccurrences(of: "____", with: first)
    }

    private func check(_ task: ProduceTask) {
        writing = false
        let verdict = AnswerChecker.check(text, for: task)
        if !isRepeat, phase == .writing, task.kind != .say { ItemStats.add("produce|" + ItemStats.key(task.mistakePrompt), right: verdict == .right) }
        if verdict == .right {
            if !isRepeat {
                let first = phase == .writing
                points += first ? 1 : 0.5
                if first { clean += 1 }
                onTask(task, true)
            }
            FeedbackSoundEngine.shared.play(.correct)
            show(.done(right: true))
            return
        }
        if task.kind == .say { show(.compare); return }
        guard phase == .writing else { reveal(task); return }
        FeedbackSoundEngine.shared.play(.incorrect)
        show(.again(Self.hint(verdict, kind: task.kind)))
    }

    static func hint(_ verdict: AnswerChecker.Verdict, kind: ProduceTask.Kind) -> String {
        guard case .close(let missing, let extra) = verdict else { return LE("ليس بعد. اقرأ المطلوب مرة أخرى وجرّب.", "Not yet. Read the task again and have another try.") }
        if missing.isEmpty, extra.isEmpty {
            return kind == .pt ? LE("الكلمات صحيحة. راجع العلامات والمسافات.", "The words are right. Check the marks and spaces.")
                : LE("المعنى صحيح، لكن المطلوب صيغة أخرى. اقرأ السؤال مرة أخرى.", "The meaning is right, but another form is asked for. Read the task again.")
        }
        if kind == .pt { return LfE("الكلمات صحيحة. راجع الحروف الكبيرة والعلامات عند: %@", "The words are right. Check capitals and marks at: %@", missing.map { $0.lowercased() }.joined(separator: ", ")) }
        if extra.isEmpty { return missing.count == 1 ? LE("قريب جدًا: تنقصك كلمة واحدة.", "Very close: one word is missing.") : LE("قريب جدًا: تنقصك كلمات.", "Very close: some words are missing.") }
        if missing.isEmpty { return LfE("قريب جدًا: كلمة زائدة هي %@", "Very close: you don't need %@", extra.joined(separator: ", ")) }
        return LfE("قريب جدًا: راجع %@", "Very close: check %@", extra.joined(separator: ", "))
    }

    private func reveal(_ task: ProduceTask) {
        writing = false
        if !isRepeat {
            onTask(task, false)
            queue.append(task)
            let mistake = LearningMistake(id: UUID().uuidString, category: LE("كتابة الجمل", "Writing sentences"), source: source, prompt: task.mistakePrompt,
                                          learnerAnswer: text, correction: full(task), explanationAr: task.why, createdAt: .now, reviewCount: 0, resolved: false)
            lastMistake = mistake.id
            Task { await container.learningMemoryRepository.recordMistake(mistake) }
        }
        show(.done(right: false))
    }

    /// The learner's own wording was right: half the point, and it doesn't come back.
    private func acceptOwn(_ task: ProduceTask) {
        if !isRepeat {
            points += 0.5
            if queue.count > tasks.count, queue.last == task { queue.removeLast() }
            if let id = lastMistake { Task { await container.learningMemoryRepository.markMistakeResolved(id: id, resolved: true) } }
        }
        show(.done(right: true))
    }

    private func show(_ new: Phase) {
        phase = new
        Task { feedback = true }
    }

    private func next() {
        textToSpeech.stop()
        text = ""
        phase = .writing
        position += 1
        if position < queue.count { Task { heading = true }; return }
        finished = true
        let score = tasks.isEmpty ? 0 : min(1, points / Double(tasks.count))
        onFinish(score)
        Task { feedback = true }
    }

    private func restart() {
        queue = tasks
        (position, points, clean, text, phase, finished) = (0, 0, 0, "", .writing, false)
    }
}

/// Twenty sentences around one theme.
struct ProduceSetView: View {
    let set: ProduceSet
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CourseHeader(title: set.title, titleAr: set.titleAr, level: set.level)
                ProduceBlock(tasks: set.produce, source: set.titleAr) { score in
                    Task { await container.finishedLibrary(set.id, title: set.titleAr, domain: .writing, level: set.level, score: score, minutes: 14) }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("ProduceSet")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProduceSetsView: View {
    @State private var sets: [ProduceSet] = []

    var body: some View {
        CourseList(items: sets.map { CourseItem(id: $0.id, level: $0.level, title: $0.title, titleAr: $0.titleAr) }, icon: "square.and.pencil") { id in
            if let set = sets.first(where: { $0.id == id }) { ProduceSetView(set: set) }
        }
        .diagnosticsScreen("ProduceSets")
        .navigationTitle(LE("اكتب الجملة بنفسك", "Write the sentence yourself"))
        .task { sets = await LibraryStore.shared.produceSets() }
    }
}

/// Days after a rule or a set was learned: the same idea with other sentences. Only this makes it "mastered".
struct LaterCheckView: View {
    let id: String
    let title: String
    let titleAr: String
    let level: String
    let domain: AdvancedSkillDomain
    let tasks: [ProduceTask]

    @EnvironmentObject private var container: AppContainer
    @State private var score: Double?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CourseHeader(title: title, titleAr: titleAr, level: level)
                if let score {
                    Text(score >= DelayedMastery.passMark ? LE("ما زال عندك: أصبت فيه اليوم أيضًا. نسألك عنه مرة أخرى بعد مدة أطول.", "Still there: right today too. We ask again after a longer time.")
                                                          : LE("نسيت بعضه، وهذا طبيعي. راجع الدرس، ويعود الاختبار غدًا.", "You forgot some of it, which is normal. Go over the lesson; the check comes back tomorrow."))
                        .font(.headline)
                } else {
                    Text(LE("تعلمت هذا قبل أيام. اكتب الجمل من ذاكرتك دون الرجوع إلى الشرح.", "You learned this days ago. Write the sentences from memory, without going back to the explanation."))
                }
                ProduceBlock(tasks: tasks, title: LE("اختبار التثبيت", "Second check"), source: titleAr) { value in
                    score = value
                    Task { await container.finishedCheck(LibraryBookmarks.knowledgeID(id), title: titleAr, domain: domain, level: level, score: value, minutes: 4) }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("LaterCheck")
        .navigationTitle(LE("اختبار التثبيت", "Second check"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Eight sentences from a set, different every day.
    static func sample(_ tasks: [ProduceTask], id: String, date: Date = .now) -> [ProduceTask] {
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed(id + DayPlanStore.dayKey(date)))
        return Array(tasks.shuffled(using: &generator).prefix(8))
    }
}

extension AppContainer {
    /// The result of a second check. `id` is the item's knowledge id.
    func finishedCheck(_ id: String, title: String, domain: AdvancedSkillDomain, level: String, score: Double, minutes: Int) async {
        await progressRepository.recordPracticeSession(.init(
            id: UUID().uuidString, domain: domain, sourceID: DelayedMastery.laterID(id), titleAr: title,
            level: CEFRLevel(rawValue: level) ?? .a1, score: score, minutes: StudyClock.minutes(usual: minutes), createdAt: .now, details: []
        ))
        await session.award(points: 10 + Int((score * 10).rounded()))
        FeedbackSoundEngine.shared.play(score >= DelayedMastery.passMark ? .milestone : .info)
    }
}

// MARK: - Shared by the courses

struct CourseHeader: View {
    let title: String
    let titleAr: String
    let level: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SpokenEnglish(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
            SpokenEnglish(titleAr).font(.headline).foregroundStyle(.secondary)
            Text(LfE("المستوى %@", "Level %@", level)).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

struct CourseItem: Identifiable { let id: String; let level: String; let title: String; let titleAr: String; var detail = "" }

/// The lessons of a course by level, each with how far it got: started, waiting for its second check, or mastered.
struct CourseList<Destination: View>: View {
    let items: [CourseItem]
    let icon: String
    var usesChecks = true
    @ViewBuilder let destination: (String) -> Destination

    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var states: [String: KnowledgeState] = [:]
    @State private var level: String?

    var body: some View {
        List {
            Picker(LE("المستوى", "Level"), selection: $level) {
                Text(LE("كل المستويات", "All levels")).tag(String?.none)
                ForEach(["A1", "A2", "B1", "B2", "C1"], id: \.self) { Text($0).tag(String?.some($0)) }
            }
            ForEach(items.filter { level == nil || $0.level == level }) { item in
                NavigationLink { destination(item.id) } label: { row(item) }
            }
        }
        .task {
            if level == nil { level = session.selectedLevel == .a0 ? "A1" : session.selectedLevel.rawValue }
        }
        .onAppear { Task { states = await container.progressRepository.snapshot().knowledgeStates } }
    }

    private func row(_ item: CourseItem) -> some View {
        let id = LibraryBookmarks.knowledgeID(item.id)
        let stage = DelayedMastery.stage(id, in: states)
        let done = usesChecks ? stage.isMastered : states[id] != nil
        let detail = [item.titleAr, item.detail, usesChecks ? DelayedMastery.label(stage) ?? "" : ""].filter { !$0.isEmpty }.joined(separator: " • ")
        return LibraryRow(title: item.title, detail: detail, icon: icon, done: done, started: !done && stage != .new)
    }
}
