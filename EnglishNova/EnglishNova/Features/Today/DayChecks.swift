import SwiftUI

/// Four sentences on the rule under a repeated mistake. Right: the trouble is higher up. Wrong: this is what has to be learned first.
struct ProbeView: View {
    let rule: GrammarLesson
    @EnvironmentObject private var container: AppContainer
    @State private var score: Double?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CourseHeader(title: rule.title, titleAr: rule.titleAr, level: rule.level)
                if let score {
                    Text(score >= DelayedMastery.passMark
                         ? LE("القاعدة الأساسية ثابتة عندك. نركز إذن على ما فوقها.", "The rule below is firm. So we work on what stands on it.")
                         : LE("وجدنا السبب: هذه القاعدة هي ما ينقصك. ندخل درسها في أيامك قبل غيره.", "We found the cause: this rule is what is missing. Its lesson joins your days before anything else."))
                        .font(.headline)
                } else {
                    Text(LE("أربع جمل قصيرة دون شرح. الخطأ هنا يفيدك: يدلنا على ما نبدأ به.", "Four short sentences without any explanation. A mistake here helps you: it tells us where to start."))
                }
                ProduceBlock(tasks: Self.sample(rule), title: LE("نتأكد من الأساس", "Checking the base"), source: rule.titleAr) { value in
                    score = value
                    Task { await container.finishedProbe(rule, score: value) }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Probe")
        .navigationTitle(LE("نتأكد من الأساس", "Checking the base"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Replies are left out: a reply is not marked right or wrong.
    static func sample(_ rule: GrammarLesson, date: Date = .now) -> [ProduceTask] {
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed("probe" + rule.id + DayPlanStore.dayKey(date)))
        return Array((rule.later + rule.produce).filter { $0.kind != .say }.shuffled(using: &generator).prefix(4))
    }
}

/// Old words and old rules, asked on a day that wasn't announced.
struct SurpriseView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var asks: [Surprise.Ask]?
    @State private var missed = 0
    @State private var isOver = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("تعلمت هذه قبل أسابيع. لا تراجع شيئًا: نريد أن نعرف ما بقي حقًا.", "You learned these weeks ago. Don't look anything up: we want to know what really stayed."))
                if let asks {
                    if asks.isEmpty {
                        ContentUnavailableView(LE("لا أسئلة اليوم", "No questions today"), systemImage: "checkmark.seal.fill")
                    } else {
                        if isOver {
                            Text(missed == 0 ? LE("كلها باقية عندك.", "All of it is still there.") : LE("ما نسيته يعود إلى مراجعتك وأيامك وحده.", "What you forgot goes back to your review and your days by itself.")).font(.headline)
                        }
                        ProduceBlock(tasks: asks.map(\.task), title: LE("على غير موعد", "Without warning"), onTask: { task, right in answered(task, right) }) { score in
                            isOver = true
                            Task { await container.finishedSurprise(score) }
                        }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Surprise")
        .navigationTitle(LE("على غير موعد", "Without warning"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard asks == nil else { return }
            let progress = await container.progressRepository.snapshot()
            asks = Surprise.asks(cards: await container.vocabularyRepository.allCards(), lessons: await LibraryStore.shared.grammar(), states: progress.knowledgeStates)
        }
    }

    private func answered(_ task: ProduceTask, _ right: Bool) {
        guard let ask = asks?.first(where: { $0.task == task }) else { return }
        if !right { missed += 1 }
        Task {
            if let card = ask.card { await container.vocabularyRepository.review(cardID: card, facet: .written, grade: right ? .good : .again, right: right, now: .now) }
            // One sentence is not enough to say a rule is lost. It is enough to look at it again soon.
            if let rule = ask.rule, !right { await container.progressRepository.recordKnowledge(itemID: DelayedMastery.slipID(LibraryBookmarks.knowledgeID(rule)), score: 0, at: .now) }
        }
    }
}

extension AppContainer {
    func finishedProbe(_ rule: GrammarLesson, score: Double) async {
        await progressRepository.recordPracticeSession(.init(id: UUID().uuidString, domain: .grammar, sourceID: Diagnosis.probeID(rule.id), titleAr: rule.titleAr, level: CEFRLevel(rawValue: rule.level) ?? .a1,
                                                             score: score, minutes: StudyClock.minutes(usual: 4), createdAt: .now, details: []))
        await session.award(points: 5 + Int((score * 10).rounded()))
        FeedbackSoundEngine.shared.play(.lessonComplete)
    }

    func finishedSurprise(_ score: Double) async {
        await progressRepository.recordPracticeSession(.init(id: UUID().uuidString, domain: .vocabulary, sourceID: Surprise.resultID, titleAr: LE("على غير موعد", "Without warning"), level: session.selectedLevel,
                                                             score: score, minutes: StudyClock.minutes(usual: Surprise.minutes), createdAt: .now, details: []))
        await session.award(points: 10 + Int((score * 10).rounded()))
        FeedbackSoundEngine.shared.play(score >= 0.8 ? .milestone : .info)
    }
}
