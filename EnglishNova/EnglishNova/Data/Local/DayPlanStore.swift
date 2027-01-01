import Combine
import Foundation

/// Today's plan: made once a day, kept until it is finished, and changed only when the learner changes something.
@MainActor
final class DayPlanStore: ObservableObject {
    static let shared = DayPlanStore()

    @Published private(set) var plan: DayPlan?
    @Published private(set) var memory = PlanMemory()
    @Published private(set) var targets: [LearningTarget] = []
    @Published private(set) var progress = UserProgressSnapshot()
    @Published private(set) var lessons: [String: Lesson] = [:]
    @Published private(set) var failed = false
    @Published private(set) var level: CEFRLevel = .a1
    /// Minutes of study today, inside the plan and outside it.
    @Published private(set) var minutesToday = 0
    /// The level's lessons are finished, and its test is next.
    @Published private(set) var isReadyForNextLevel = false
    /// The learner finished the last level.
    @Published private(set) var isComplete = false
    /// The day is on the screen: nothing changes under the learner's hands.
    var isOpen = false
    /// The first thing on the next study day.
    @Published private(set) var tomorrow: Tomorrow?
    /// The next lesson on the path, or what is left of the one that was begun.
    @Published private var nextLesson: StudyItem?

    struct Tomorrow: Equatable {
        let days: Int
        let weekday: Int
        let kind: StudyWeek.Day
        let lesson: String?
        let secondHalf: Bool
    }

    private struct Saved: Codable { var plan: DayPlan?; var memory: PlanMemory }
    private struct Facts { let catalog: CourseCatalog; let progress: UserProgressSnapshot; let cards: [ReviewCard]; let due: [ReviewCard] }

    private let defaults: UserDefaults
    private static let key = "day.plan"
    private var running: Task<Void, Never>?
    private var again = false
    private var cards: [ReviewCard] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            plan = saved.plan
            memory = saved.memory
        }
    }

    // MARK: - Days

    nonisolated static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    nonisolated static func date(of key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Study days that went by without study. Days off don't count, and nothing is owed for the others.
    nonisolated static func missedDays(since last: String?, now: Date, week: StudyWeek, calendar: Calendar = .current) -> Int {
        guard let last, let start = date(of: last, calendar: calendar) else { return 0 }
        let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0
        guard days > 1 else { return 0 }
        return (1..<min(days, 60)).filter { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map { !week.isFree($0, calendar: calendar) } ?? false
        }.count
    }

    /// `hasBasics`: enough has been learned for a day of review to have something in it.
    nonisolated static func kind(on now: Date, week: StudyWeek, memory: PlanMemory, hasBasics: Bool, calendar: Calendar = .current) -> DayPlan.Kind {
        let today = dayKey(now, calendar: calendar)
        let last = memory.days.last { $0.day < today && $0.done > 0 }?.day
        // The first day ever begins with a lesson, whatever day of the week it is.
        if last == nil { return .study }
        switch week.kind(of: now, calendar: calendar) {
        case .rest: return .rest
        case .review: return hasBasics ? .review : .study
        case .study: return missedDays(since: last, now: now, week: week, calendar: calendar) >= 3 ? .comeback : .study
        }
    }

    // MARK: - Looking at the day again

    /// Makes the plan when there is none, and marks what was finished anywhere in the app.
    /// Whoever asks while it is working waits for the newest answer too.
    func refresh(_ container: AppContainer) async {
        if let running {
            again = true
            await running.value
            return
        }
        let task = Task {
            repeat {
                again = false
                await look(container, now: .now)
            } while again
            running = nil
        }
        running = task
        await task.value
    }

    private func look(_ container: AppContainer, now: Date) async {
        await container.settings.ready()
        guard let facts = await self.facts(container, now: now) else { failed = plan == nil; return }
        failed = false
        progress = facts.progress
        Forgetting.save(Forgetting.factor(facts.cards.flatMap { $0.recalls ?? [] }), defaults)
        minutesToday = facts.progress.activity.filter { Calendar.current.isDate($0.date, inSameDayAs: now) }.reduce(0) { $0 + max(0, $1.minutes) }
        self.level = container.session.selectedLevel
        let settings = container.settings, today = Self.dayKey(now), goal = Self.goal(settings), level = container.session.selectedLevel.rawValue
        let exam = settings.selectedLearningPathway == .academicIELTS
        let kind = Self.kind(on: now, week: settings.week, memory: memory, hasBasics: Self.hasBasics(facts.progress))
        let old = plan?.day == today ? plan : nil
        var stale = old == nil || old?.goal != goal || old?.level != level
        if let old, !stale, !old.asked, old.kind != .short {
            // Other days of the week, or another pathway, were chosen in the settings.
            if !old.started, old.kind != kind { stale = true }
            if old.kind == .study || old.kind == .comeback, old.isExam != exam { stale = true }
            // The coach has read the last results since the day was made.
            if !old.started, !isOpen, old.kind == .study, old.coach != CoachGuideStore.shared.current?.stamp { stale = true }
        }
        if stale {
            let asked = old?.asked ?? false
            var fresh = await make(container, facts, kind: asked && kind == .rest ? .study : kind, now: now)
            fresh.asked = asked
            plan = old.map { Self.join($0, fresh) } ?? fresh
        }
        markDone(facts, now: now)
        await ease(container, facts, now: now)
        preview(container, facts, now: now)
        save()
        cards = facts.cards
        journal()
        if await advance(container, facts, now: now) { again = true }
    }

    private func facts(_ container: AppContainer, now: Date) async -> Facts? {
        guard let catalog = try? await container.courseRepository.catalog() else { return nil }
        let progress = await container.progressRepository.snapshot()
        let cards = await container.vocabularyRepository.allCards()
        lessons = Dictionary(catalog.levels.flatMap(\.units).flatMap(\.lessons).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Facts(catalog: catalog, progress: progress, cards: cards, due: cards.filter { $0.dueDate <= now }.sorted { $0.dueDate < $1.dueDate })
    }

    static func goal(_ settings: AppSettings) -> Int {
        settings.reduceLearningPressure ? min(settings.effectiveDailyGoalMinutes, 10) : settings.effectiveDailyGoalMinutes
    }

    private static func hasBasics(_ progress: UserProgressSnapshot) -> Bool { progress.lessons.values.filter { $0.completedAt != nil }.count >= 3 }

    private func make(_ container: AppContainer, _ facts: Facts, kind: DayPlan.Kind, now: Date) async -> DayPlan {
        let goal = Self.goal(container.settings), level = container.session.selectedLevel
        var plan = DayPlan(day: Self.dayKey(now), kind: kind, goal: goal, level: level.rawValue, steps: [])
        guard kind != .rest else { return plan }
        // Coming back after days away starts gently.
        let share = kind == .comeback ? 0.5 : (kind == .study ? memory.share(on: now) : 1)
        let input = await self.input(container, facts, minutes: share < 1 ? max(10, Int(Double(goal) * share)) : goal, kind: kind, now: now)
        if container.settings.selectedLearningPathway == .academicIELTS, kind != .review {
            let exam = LearningPlanner.makePlan(catalog: facts.catalog, progress: facts.progress, dueCards: facts.due, level: level, targetMinutes: goal,
                                                reducePressure: false, studyMode: .exam, pathway: .academicIELTS, date: now)
            (plan.steps, plan.breaks) = Self.examSteps(exam, input: input)
            let decision = DayPlanner.exam(plan.steps, input)
            plan.steps = decision.steps
            plan.passedOver = decision.passedOver.map(\.rawValue)
        } else {
            let decision = DayPlanner.decide(input)
            (plan.steps, plan.breaks) = (decision.steps, decision.breaks)
            plan.passedOver = decision.passedOver.map(\.rawValue)
        }
        plan.coach = CoachGuideStore.shared.current?.stamp
        func round(_ value: Double) -> Double { (value * 100).rounded() / 100 }
        plan.facts = DayFacts(minutes: input.minutes, load: input.load, due: input.dueWords, newWords: input.newWords, openMistakes: input.openMistakes, checks: input.checks.count,
                              memory: round(Forgetting.current(defaults)), targets: input.targets.map(\.topic.rawValue),
                              levels: Dictionary(uniqueKeysWithValues: input.levels.map { ($0.key.rawValue, $0.value.rawValue) }),
                              weights: Dictionary(uniqueKeysWithValues: StudyPlanEngine.weights(input.weighing).map { ($0.key.rawValue, round($0.value)) }),
                              waited: Dictionary(uniqueKeysWithValues: input.waited.map { ($0.key.rawValue, $0.value) }), coach: input.coach != nil)
        return plan
    }

    /// What the planner needs to know, all of it from the phone.
    private func input(_ container: AppContainer, _ facts: Facts, minutes: Int, kind: DayPlan.Kind, now: Date) async -> DayPlanner.Input {
        let store = LibraryStore.shared, level = container.session.selectedLevel
        let mistakes = await container.learningMemoryRepository.snapshot().mistakes
        let titles = Dictionary(await store.grammar().flatMap { [($0.titleAr, $0.id), ($0.title, $0.id)] }, uniquingKeysWith: { first, _ in first })
        targets = LearningTargets.active(mistakes: mistakes, sessions: facts.progress.practiceSessions, titles: titles, server: LearnerFile.counts(defaults), now: now)
        var input = DayPlanner.Input(minutes: minutes, level: level, kind: kind == .review ? .review : .study, mode: container.settings.studyMode, progress: facts.progress)
        input.now = now
        input.goal = container.settings.selectedLearningPathway
        input.rules = PlanRulesStore.current(defaults)
        input.load = memory.load
        input.waited = memory.waited(before: Self.dayKey(now))
        input.coach = CoachGuideStore.shared.current
        if kind == .study { input.milestone = place(container, facts, now: now).step }
        let words = reviewLoad(facts, minutes: Self.reviewMinutes(input), goal: minutes, kind: kind, now: now)
        input.dueWords = words.ids.count
        input.newWords = words.newWords
        input.openMistakes = RemedialPracticeEngine.items(mistakes: mistakes, catalog: facts.catalog, written: await store.writtenTasks()).count
        input.targets = targets
        input.lessons = Self.nextLessons(facts.catalog, facts.progress, level: level, limit: input.load < 0 ? 1 : 5).map(memory.paced)
        input.levels = SkillLevels.map(facts.progress, level: level, now: now)
        input.checks = await StudyPlanEngine.checks(progress: facts.progress, catalog: facts.catalog, now: now)
        input.library = await StudyPlanEngine.library(progress: facts.progress, cards: facts.cards, level: level, goal: input.goal, now: now) + (input.coach?.items(facts.progress, now: now) ?? [])
        input.yesterday = Set(memory.days.last { $0.day < Self.dayKey(now) && $0.done > 0 }?.activities ?? [])
        let online = container.accountService.isAuthenticated && container.networkMonitor.isConnected && !PaidFeatures.areOff
        input.canCall = online
        // A call and some activities need the server; without it, other speaking takes their place.
        if !online { input.library.removeAll(where: Activity.needsServer) }
        let weary = memory.tiredOf(now)
        input.weary = weary.later
        input.library = input.library.filter { !weary.resting.contains($0.kind.rawValue) || $0.kind == .grammar }.map(memory.paced)
        if kind == .study {
            if input.milestone == nil { input.milestone = await stepTest(input) }
            input.root = await root(facts, now: now)
            if input.milestone == nil, Surprise.isDue(cards: facts.cards, lessons: await store.grammar(), states: facts.progress.knowledgeStates, now: now) {
                input.surprise = DayStep(item: StudyItem(id: "surprise", kind: .surprise, skill: .vocabulary, level: level.rawValue, title: "Without warning", titleAr: "على غير موعد",
                                                         minutes: Surprise.minutes), reason: StepReason(kind: .surprise), block: 0)
            }
        }
        return input
    }

    /// What stands under the mistakes that keep coming back.
    private func root(_ facts: Facts, now: Date) async -> DayStep? {
        let states = facts.progress.knowledgeStates, suspects = Diagnosis.suspects(targets: targets, states: states, level: level)
        guard let next = Diagnosis.next(for: suspects, in: states, now: now) else { return nil }
        let rules = await LibraryStore.shared.grammar()
        switch next {
        case .probe(let id):
            guard let rule = rules.first(where: { $0.id == id }) else { return nil }
            let target = targets.first { $0.topic.hasPractice && !$0.topic.isSound }
            return DayStep(item: Diagnosis.item(rule, probe: true), reason: StepReason(kind: .probe, detail: target?.topic.rawValue ?? ""), block: 0)
        case .relearn(let id):
            guard let rule = rules.first(where: { $0.id == id }) else { return nil }
            // Not again on the day after it was taught.
            if let last = states[LibraryBookmarks.knowledgeID(id)]?.lastReviewedAt, now.timeIntervalSince(last) < 1.5 * 86_400 { return nil }
            return DayStep(item: Diagnosis.item(rule, probe: false), reason: StepReason(kind: .root), block: 0)
        }
    }

    /// The learner is tired, or today's work is too hard: seen from the results of the day itself, while there is still time to change it.
    private func ease(_ container: AppContainer, _ facts: Facts, now: Date) async {
        guard let plan, plan.kind == .study, !plan.isExam, plan.started, !plan.isFinished, plan.eased != true else { return }
        let today = facts.progress.practiceSessions.filter { Calendar.current.isDate($0.createdAt, inSameDayAs: now) }.sorted { $0.createdAt > $1.createdAt }.map(\.score)
        guard Self.isStruggling(today) else { return }
        let input = await self.input(container, facts, minutes: max(10, plan.minutesLeft), kind: .study, now: now)
        guard let lighter = DayPlanner.eased(plan, input) else { return }
        self.plan = lighter
        ToastCenter.shared.show(LE("لاحظنا أن آخر نتيجتين أصعب من المعتاد، فخففنا ما بقي من يومك.", "The last two results were harder than usual, so we made the rest of your day lighter."), style: .info)
    }

    /// Newest first.
    nonisolated static func isStruggling(_ scores: [Double]) -> Bool {
        guard scores.count >= 2 else { return false }
        if scores[0] < 0.55, scores[1] < 0.55 { return true }
        return scores.count >= 3 && scores.prefix(3).reduce(0, +) / 3 < 0.6 && scores[0] < 0.6
    }

    /// For the STEP goal: a full test every three weeks, on a day long enough to hold it.
    private func stepTest(_ input: DayPlanner.Input) async -> DayStep? {
        guard input.goal == .stepMastery, input.minutes >= 120 else { return nil }
        let states = input.progress.knowledgeStates, forms = await LibraryStore.shared.stepForms()
        let dates = forms.map { ($0, states[LibraryBookmarks.knowledgeID($0.id)]?.lastReviewedAt) }
        if let last = dates.compactMap(\.1).max(), input.now.timeIntervalSince(last) < 21 * 86_400 { return nil }
        guard input.progress.lessons.values.filter({ $0.completedAt != nil }).count >= 10, let form = dates.min(by: { ($0.1 ?? .distantPast) < ($1.1 ?? .distantPast) })?.0 else { return nil }
        return DayStep(item: StudyItem(id: form.id, kind: .stepForm, skill: .reading, level: input.level.rawValue, title: "A full STEP test", titleAr: "نموذج STEP كامل", minutes: 75),
                       reason: StepReason(kind: .stepTest), block: 0)
    }

    private static func reviewMinutes(_ input: DayPlanner.Input) -> Int { DayPlanner.slots(input).slots.first { $0.role == .review }?.minutes ?? 3 }

    private func reviewLoad(_ facts: Facts, minutes: Int, goal: Int, kind: DayPlan.Kind, now: Date) -> ReviewLoad {
        var cap = Double(PlanRulesStore.current(defaults).newWords(for: goal)) * (1 + 0.2 * Double(memory.load))
        cap *= min(1.3, max(0.5, CoachGuideStore.shared.current?.newWords ?? 1))
        if kind == .comeback || kind == .short { cap /= 2 }
        if kind == .review { cap = 0 }
        return ReviewLoad.pick(due: facts.due, all: facts.cards, minutes: minutes, cap: max(0, Int(cap.rounded())), now: now)
    }

    /// The cards for the review step, chosen when it opens.
    func reviewCards(_ container: AppContainer, minutes: Int) async -> [ReviewCard] {
        guard let facts = await self.facts(container, now: .now) else { return [] }
        let load = reviewLoad(facts, minutes: minutes, goal: plan?.goal ?? minutes, kind: plan?.kind ?? .study, now: .now)
        let cards = Dictionary(facts.cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return load.ids.compactMap { cards[$0] }
    }

    static func nextLessons(_ catalog: CourseCatalog, _ progress: UserProgressSnapshot, level: CEFRLevel, limit: Int, places: [String: LessonPlace] = LessonPlaces.all()) -> [StudyItem] {
        let path = catalog.levels.first { $0.level == level }?.units.flatMap(\.lessons) ?? []
        return path.filter { !Journey.isOver($0, progress) }.prefix(limit).map { lesson in
            let minutes = LessonDuration.minutes(for: lesson)
            var item = StudyItem(id: lesson.id, kind: .lesson, skill: .grammar, level: level.rawValue, title: lesson.titleEn, titleAr: lesson.titleAr, minutes: minutes)
            if let place = places[lesson.id], place.index >= place.half {
                item.part = 2
                item.minutes = max(3, minutes / 2)
            }
            return item
        }
    }

    /// The IELTS pathway keeps its own plan. It only looks like every other day: one step after another, with rests.
    static func examSteps(_ plan: DailyLearningPlan, input: DayPlanner.Input) -> (steps: [DayStep], breaks: [Int]) {
        var steps: [DayStep] = [], block = 0, inBlock = 0
        func add(_ item: StudyItem, _ reason: StepReason) {
            guard !steps.contains(where: { $0.id == item.key }) else { return }
            if inBlock > 0, inBlock + item.minutes > 65 { block += 1; inBlock = 0 }
            inBlock += item.minutes
            steps.append(DayStep(item: item, reason: reason, block: block))
        }
        for item in plan.items {
            let area = item.referenceID?.replacingOccurrences(of: "ielts:", with: "") ?? "course"
            switch area {
            case "course":
                var left = item.estimatedMinutes
                for lesson in input.lessons where left >= lesson.minutes * 3 / 4 {
                    add(lesson, StepReason(kind: lesson.part == 2 ? .secondHalf : .nextLesson))
                    left -= lesson.minutes
                }
                for rule in input.library.filter({ $0.kind == .grammar && $0.level == input.level.rawValue }).prefix(2) where left >= rule.minutes * 3 / 4 {
                    add(rule, StepReason(kind: .exam))
                    left -= rule.minutes
                }
            case "vocabulary":
                if input.dueWords > 0 {
                    add(StudyItem(id: "review", kind: .review, skill: .vocabulary, level: input.level.rawValue, title: "Review \(input.dueWords) words",
                                  titleAr: ArabicCount.agree("راجع \(input.dueWords) كلمة"), minutes: item.estimatedMinutes), StepReason(kind: .due, count: input.dueWords))
                } else if let words = input.library.first(where: { $0.kind == .words && $0.level == input.level.rawValue }) ?? input.library.first(where: { $0.kind == .words }) {
                    add(words, StepReason(kind: .words))
                }
            default:
                let skill: AdvancedSkillDomain = AdvancedSkillDomain(rawValue: area) ?? .grammar
                add(StudyItem(id: area, kind: .exam, skill: skill, level: input.level.rawValue, title: L(item.titleAr), titleAr: item.titleAr, minutes: item.estimatedMinutes),
                    StepReason(kind: .exam))
            }
        }
        return (steps, Array(repeating: 10, count: block))
    }

    /// The learner changed the time or the level in the middle of the day: what is finished stays finished.
    static func join(_ old: DayPlan, _ fresh: DayPlan) -> DayPlan {
        let finished = old.steps.filter { old.done.contains($0.id) }
        guard !finished.isEmpty else { return fresh }
        var result = fresh
        let ids = Set(finished.map(\.id)), once: Set<StudyItem.Kind> = [.review, .lesson, .say, .mistakes, .target, .tutor, .recall, .talk, .project, .levelTest]
        let kinds = Set(finished.map(\.item.kind)).intersection(once)
        var left = max(0, fresh.goal - finished.reduce(0) { $0 + $1.item.minutes })
        var rest: [DayStep] = []
        for step in fresh.steps where !ids.contains(step.id) && !kinds.contains(step.item.kind) && left >= step.item.minutes / 2 {
            rest.append(step)
            left -= step.item.minutes
        }
        result.steps = finished.map { DayStep(item: $0.item, reason: $0.reason, block: 0, rule: $0.rule) } + rest
        result.done = ids
        result.rejected = old.rejected
        result.added = old.added
        result.took = old.took
        result.asked = old.asked
        return result
    }

    private func markDone(_ facts: Facts, now: Date) {
        guard var plan else { return }
        let reviewed = facts.cards.filter { $0.lastReviewedAt.map { Calendar.current.isDate($0, inSameDayAs: now) } ?? false }.count
        for step in plan.steps where !plan.done.contains(step.id) {
            let left = step.item.kind == .review ? reviewLoad(facts, minutes: step.item.minutes, goal: plan.goal, kind: plan.kind, now: now).ids.count : 0
            guard StudyPlanEngine.isDone(step.item, progress: facts.progress, dueWords: left, reviewedToday: reviewed, now: now) else { continue }
            plan.done.insert(step.id)
            plan.skipped.remove(step.id)
            plan.updatedAt = .now
        }
        if plan != self.plan { self.plan = plan }
    }

    private func preview(_ container: AppContainer, _ facts: Facts, now: Date) {
        let level = container.session.selectedLevel, week = container.settings.week, calendar = Calendar.current
        let next = Self.nextLessons(facts.catalog, facts.progress, level: level, limit: 1).first
        nextLesson = next.map(memory.paced)
        tomorrow = (1...7).lazy.compactMap { offset -> Tomorrow? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
            var kind = week.kind(of: date)
            guard kind != .rest else { return nil }
            // A beginner has nothing to review yet, and that day will be one of study (`kind(on:)`).
            if kind == .review, !Self.hasBasics(facts.progress) { kind = .study }
            return Tomorrow(days: offset, weekday: calendar.component(.weekday, from: date), kind: kind,
                            lesson: kind == .study ? next.map { LE($0.titleAr, $0.title) } : nil, secondHalf: next?.part == 2)
        }.first
        let place = self.place(container, facts, now: now)
        isReadyForNextLevel = place.step?.reason.kind == .levelTest
        isComplete = place.isComplete
    }

    // MARK: - From level to level

    private func place(_ container: AppContainer, _ facts: Facts, now: Date) -> Journey.Place {
        let level = container.session.selectedLevel
        let tested = plan.map { plan in plan.day == Self.dayKey(now) && plan.steps.contains { $0.item.kind == .levelTest && plan.done.contains($0.id) } } ?? false
        return Journey.place(level: facts.catalog.levels.first { $0.level == level }, progress: facts.progress, moved: Set(memory.moved ?? []),
                             canCall: container.accountService.isAuthenticated && container.networkMonitor.isConnected && !PaidFeatures.areOff,
                             coachSaysReady: CoachGuideStore.shared.current?.ready ?? false, tested: tested, now: now)
    }

    /// Moves the learner up as soon as they have earned it. Nobody has to ask, and it happens once for each level.
    private func advance(_ container: AppContainer, _ facts: Facts, now: Date) async -> Bool {
        let place = self.place(container, facts, now: now)
        guard let next = place.move else { return false }
        let old = container.session.selectedLevel
        memory.move(from: old.rawValue)
        save()
        if next == old {
            defaults.set(JourneyNews.finished, forKey: JourneyNews.key)
        } else {
            container.session.selectedLevel = next
            await container.session.save()
            await container.progressRepository.setTestedOutLevels(Array(CEFRLevel.allCases.prefix(AdaptivePlacementEngine.index(of: next))))
            defaults.set(next.rawValue + (place.isProven ? "" : JourneyNews.notYet), forKey: JourneyNews.key)
        }
        if container.accountService.isAuthenticated { Task { _ = await container.progressSyncService.push(showFeedback: false) } }
        return true
    }

    /// What the coach may choose from, nearest to the learner's level first.
    func candidates(_ container: AppContainer) async -> [StudyItem] {
        guard let facts = await self.facts(container, now: .now) else { return [] }
        let level = container.session.selectedLevel, here = max(1, AdaptivePlacementEngine.index(of: level))
        func distance(_ item: StudyItem) -> Int { abs((CEFRLevel(rawValue: item.level).map(AdaptivePlacementEngine.index(of:)) ?? here) - here) }
        let items = await StudyPlanEngine.library(progress: facts.progress, cards: facts.cards, level: level, goal: container.settings.selectedLearningPathway).filter { distance($0) <= 1 && $0.kind != .words }
        return Array(items.enumerated().sorted { (distance($0.element), $0.offset) < (distance($1.element), $1.offset) }.map(\.element).prefix(140))
    }

    /// The lesson finished today; before that, the one in today's plan or the next on the path.
    var lessonOfTheDay: Lesson? {
        let today = progress.lessons.values.filter { $0.completedAt.map(Calendar.current.isDateInToday) ?? false }
        if let last = today.max(by: { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }), let lesson = lessons[last.lessonID] { return lesson }
        if let step = plan?.steps.first(where: { $0.item.kind == .lesson }), let lesson = lessons[step.item.id] { return lesson }
        let recent = progress.lessons.values.max { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
        return recent.flatMap { lessons[$0.lessonID] }
    }

    // MARK: - What the learner does with it

    /// The day as it stands, for whoever has to explain or repair it later.
    private func journal() {
        guard let plan, !plan.steps.isEmpty else { return }
        DayJournal.write(plan, progress: progress, cards: cards, minutes: Int(studied.rounded()), defaults: defaults)
    }

    private func change(_ edit: (inout DayPlan) -> Void) {
        guard var value = plan else { return }
        edit(&value)
        value.updatedAt = .now
        plan = value
        save()
        journal()
    }

    /// For steps that nothing measures, such as a full mock test.
    func finish(_ step: DayStep) { change { $0.done.insert(step.id); $0.skipped.remove(step.id) } }
    /// A lesson that was finished counts for the day even below the pass mark. It stays next on the path, so it comes back.
    func lessonEnded(_ id: String) {
        guard let step = plan?.steps.first(where: { $0.item.kind == .lesson && $0.item.id == id && plan?.done.contains($0.id) == false }) else { return }
        finish(step)
    }
    func skip(_ step: DayStep) {
        memory.refuse(step.item.kind, on: Self.dayKey(.now))
        change { $0.skipped.insert(step.id) }
    }
    // MARK: Time really spent

    private var onScreen: (step: DayStep, since: Date)?

    /// The step the learner is in now, or nil when they are between steps.
    func enter(_ step: DayStep?) {
        settle()
        onScreen = step.map { ($0, StudyClock.now) }
        if step != nil { StudyClock.begin() }
    }

    /// Writes down the time of the step on the screen. Somebody who leaves in the middle has studied too.
    private func settle() {
        guard let (step, since) = onScreen else { return }
        let now = StudyClock.now, minutes = now.timeIntervalSince(since) / 60
        onScreen = (step, now)
        guard minutes >= 0.05, plan?.steps.contains(where: { $0.id == step.id }) == true else { return }
        // A screen left open is not study: nobody needs more than two and a half times as long.
        let most = Double(step.item.minutes) * 2.5 + 2, total = min(most, (plan?.took?[step.id] ?? 0) + minutes)
        change { $0.took = ($0.took ?? [:]).merging([step.id: (total * 100).rounded() / 100]) { _, new in new } }
    }

    /// The step is done: the next days are measured by the learner's own speed.
    func timed(_ step: DayStep) {
        settle()
        if let minutes = plan?.took?[step.id] { memory.timed(step.item.kind, planned: step.item.minutes, actual: minutes) }
        save()
    }

    /// Real minutes of study today. What was finished outside the plan counts as well.
    var studied: Double { max(plan?.spent ?? 0, Double(minutesToday)) }
    var timeLeft: Int? { plan?.timeLeft(studied: studied) }
    var isOverTime: Bool { plan?.isOverTime(studied: studied) ?? false }

    /// The learner's time is over. What is left isn't owed: its rules ask again tomorrow, a little louder.
    func stop() {
        change { plan in
            let left = plan.steps.filter { !plan.isOver($0) }
            plan.passedOver = Array(Set(plan.passedOver ?? []).union(left.compactMap(\.rule))).sorted()
            let gone = Set(left.map(\.id))
            plan.steps.removeAll { gone.contains($0.id) }
            plan.stopped = true
        }
    }

    /// What goes best into the time that is left: the lesson that was begun, or whatever suits the learner.
    func useTimeLeft(_ container: AppContainer) async -> DayStep? {
        guard let left = timeLeft else { return nil }
        if let step = onward, step.item.minutes <= left + 4 { add(step); return step }
        return await addStep(container, room: left)
    }

    func endRest(_ block: Int) { change { $0.rested.insert(block) } }
    func rate(_ feedback: DayFeedback) { change { $0.feedback = feedback } }

    /// Another step for the same skill. Nil when there is nothing else like it.
    func replace(_ step: DayStep, _ container: AppContainer) async -> DayStep? {
        guard let plan, let facts = await self.facts(container, now: .now) else { return nil }
        let input = await self.input(container, facts, minutes: plan.goal, kind: plan.kind, now: .now)
        guard let other = DayPlanner.replacement(for: step, in: plan, input) else { return nil }
        memory.refuse(step.item.kind, on: Self.dayKey(.now))
        change { plan in
            guard let index = plan.steps.firstIndex(where: { $0.id == step.id }) else { return }
            plan.steps[index] = other
            plan.rejected.insert(step.id)
        }
        return other
    }

    /// One more step, for whoever has time.
    func addStep(_ container: AppContainer, room: Int? = nil) async -> DayStep? {
        guard let plan, let facts = await self.facts(container, now: .now) else { return nil }
        let input = await self.input(container, facts, minutes: max(30, plan.goal), kind: .study, now: .now)
        guard let step = DayPlanner.extra(in: plan, input, room: room) else { return nil }
        add(step)
        return step
    }

    /// The learner's own choice after the day was over, so it is counted beside the plan.
    func add(_ step: DayStep) {
        change { plan in
            guard !plan.steps.contains(where: { $0.id == step.id }) else { return }
            plan.steps.append(step)
            plan.added = (plan.added ?? []).union([step.id])
        }
    }

    /// The rest of the lesson, or the next one: five minutes that nobody has to take.
    var onward: DayStep? { plan.flatMap { DayPlanner.onward(in: $0, next: nextLesson) } }

    private static let askedKey = "day.longer.asked"

    /// Another daily time to suggest. Nil almost always.
    func longerDay(_ settings: AppSettings) -> Int? {
        guard let plan, plan.isFinished, !plan.isExam, !settings.reduceLearningPressure, settings.selectedLearningPathway != .academicIELTS else { return nil }
        return memory.longerDay(than: settings.effectiveDailyGoalMinutes, today: plan.day, asked: defaults.string(forKey: Self.askedKey))
    }

    /// `minutes` nil: the learner keeps their time. Today is over either way, and the new time begins with the next day.
    func answerLongerDay(_ minutes: Int?, _ settings: AppSettings) {
        defaults.set(Self.dayKey(.now), forKey: Self.askedKey)
        objectWillChange.send()
        guard let minutes else { return }
        change { $0.goal = minutes }
        settings.dailyGoalMinutes = minutes
    }

    /// A hard day: ten minutes in all.
    func shorten(_ container: AppContainer) async {
        guard let plan, let facts = await self.facts(container, now: .now) else { return }
        let input = await self.input(container, facts, minutes: 10, kind: .short, now: .now)
        let short = DayPlanner.shortened(plan, input)
        change { $0 = short }
    }

    /// Study on a day off: the usual day, or only a light review.
    func study(_ container: AppContainer, light: Bool) async {
        guard let facts = await self.facts(container, now: .now) else { return }
        var fresh = await make(container, facts, kind: light && Self.hasBasics(facts.progress) ? .review : .study, now: .now)
        fresh.asked = true
        plan = fresh
        save()
    }

    /// The steps the next study day would have if nothing changed. For getting its voices ready, not for showing.
    func forecast(_ container: AppContainer) async -> [StudyItem] {
        guard let tomorrow, let date = Calendar.current.date(byAdding: .day, value: tomorrow.days, to: .now), let facts = await self.facts(container, now: .now) else { return [] }
        return await make(container, facts, kind: tomorrow.kind == .review ? .review : .study, now: date).steps.map(\.item)
    }

    /// The best thing to do now inside one door.
    func suggestion(_ container: AppContainer, kinds: Set<StudyItem.Kind>, among rows: Set<String>? = nil) async -> DayStep? {
        guard let facts = await self.facts(container, now: .now) else { return nil }
        return DayPlanner.suggestion(kinds: kinds, among: rows, await self.input(container, facts, minutes: 60, kind: .study, now: .now))
    }

    // MARK: - Keeping it

    private func save() {
        if let plan, plan.started { memory.record(summary(of: plan)) }
        if let data = try? JSONEncoder().encode(Saved(plan: plan, memory: memory)) { defaults.set(data, forKey: Self.key) }
    }

    private func summary(of plan: DayPlan) -> PlanMemory.Day {
        let results = progress.practiceSessions.filter { Self.dayKey($0.createdAt) == plan.day }.map(\.score)
        let done = plan.steps.filter { plan.done.contains($0.id) }
        // Only real minutes say that somebody has more time than they chose.
        let extra = plan.day == Self.dayKey(.now) ? Int(studied) - plan.goal : memory.days.last { $0.day == plan.day }?.extra ?? 0
        return PlanMemory.Day(day: plan.day, kind: plan.kind, steps: plan.steps.count, done: done.count, feedback: plan.feedback,
                              score: results.isEmpty ? nil : results.reduce(0, +) / Double(results.count), activities: Array(Set(done.map(\.item.kind.rawValue))).sorted(), passedOver: plan.passedOver, extra: extra > 0 ? extra : nil)
    }

    /// What the learner's other devices need in order to show the same day.
    struct Shared: Codable, Equatable { var plan: DayPlan?; var memory: PlanMemory }

    var shared: Shared { Shared(plan: plan, memory: memory) }

    func join(_ other: Shared) {
        memory = memory.merged(with: other.memory)
        if let theirs = other.plan, theirs.day == Self.dayKey(.now) {
            plan = plan.map { $0.day == theirs.day ? $0.merged(with: theirs) : theirs } ?? theirs
        }
        save()
    }

    /// After restoring a backup or signing in to another account.
    func replace(with other: Shared?) {
        plan = other?.plan
        memory = other?.memory ?? PlanMemory()
        save()
    }
}

/// The learner's repeated mistakes as the server knows them, from every device and from calls.
enum LearnerFile {
    static let key = "learner.counts"
    static func counts(_ defaults: UserDefaults = .standard) -> [String: Int] { (defaults.dictionary(forKey: key) as? [String: Int]) ?? [:] }
}
