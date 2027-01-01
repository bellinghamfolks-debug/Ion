import Foundation

/// The words of one day: those that are due, and as many new ones as the day can hold.
struct ReviewLoad: Equatable {
    var ids: [String] = []
    /// New words still allowed today.
    var newWords = 0
    static let minutesPerWord = 0.4

    static func pick(due: [ReviewCard], all: [ReviewCard], minutes: Int, cap: Int, now: Date = .now) -> ReviewLoad {
        let room = max(4, Int(Double(minutes) / minutesPerWord))
        let old = due.filter { $0.lastReviewedAt != nil }
        // Words waiting too long come before anything new.
        var allowed = old.count > room * 2 ? 0 : (old.count > room ? cap / 2 : cap)
        let met = all.filter { $0.repetitions <= 1 && $0.lapses == 0 && ($0.lastReviewedAt.map { Calendar.current.isDate($0, inSameDayAs: now) } ?? false) }.count
        allowed = max(0, allowed - met)
        let first = Array(old.prefix(room))
        let new = due.filter { $0.lastReviewedAt == nil }.prefix(max(0, min(allowed, room - first.count)))
        return ReviewLoad(ids: (first + new).map(\.id), newWords: allowed)
    }
}

/// Makes the day: which steps, in what order, how long, and why. Runs on the phone, without the internet and at no cost.
enum DayPlanner {
    struct Input {
        var minutes: Int
        var level: CEFRLevel
        var kind: DayPlan.Kind = .study
        var mode: StudyMode = .balanced
        var progress: UserProgressSnapshot
        var dueWords = 0
        var newWords = 8
        var openMistakes = 0
        var targets: [LearningTarget] = []
        /// The next lessons on the path. One that is half done has `part` 2.
        var lessons: [StudyItem] = []
        /// Second checks and lesson reviews that are due.
        var checks: [StudyItem] = []
        var library: [StudyItem] = []
        /// What was done on the last study day.
        var yesterday: Set<String> = []
        var load = 0
        var canCall = false
        var rejected: Set<String> = []
        /// The next big step on the way: a unit to test out of, a level's project or its test.
        var milestone: DayStep?
        var coach: CoachGuide?
        /// The rule under a repeated mistake: a short look at it, or the rule itself when it is missing.
        var root: DayStep?
        /// Old things, asked without warning.
        var surprise: DayStep?
        /// Kinds of step the learner has put away lately.
        var weary: Set<String> = []
        /// Skills practised above or below the learner's level.
        var levels: [AdvancedSkillDomain: CEFRLevel] = [:]
        /// Study days each rule has asked for a place and got none.
        var waited: [DayRule: Int] = [:]
        /// Rules switched off. Only tests do that, to see what each rule is good for.
        var off: Set<DayRule> = []
        var goal = LearningPathwayID.foundations
        var rules = PlanRules.standard
        var now = Date.now

        var weighing: StudyPlanEngine.Input { StudyPlanEngine.Input(level: level, mode: mode, progress: progress, now: now, push: GoalFocus.weights(goal).merging(coach?.skillWeights ?? [:], uniquingKeysWith: *), levels: levels, off: off) }
    }

    static let speech: Set<StudyItem.Kind> = [.mission, .drill, .talk, .say, .tutor, .career, .scenario, .interview]

    struct Decision {
        var steps: [DayStep]
        var breaks: [Int]
        /// Rules that wanted a place today and got none.
        var passedOver: [DayRule] = []
    }

    static func plan(_ input: Input) -> (steps: [DayStep], breaks: [Int]) {
        let decision = decide(input)
        return (decision.steps, decision.breaks)
    }

    static func decide(_ input: Input) -> Decision {
        // A short day can't hold a long test and anything else.
        if var milestone = input.milestone, input.kind == .study, input.minutes < 25, milestone.item.minutes * 3 > input.minutes * 2, !input.off.contains(.milestone) {
            milestone.rule = DayRule.milestone.rawValue
            return Decision(steps: [milestone], breaks: [])
        }
        let (slots, breaks) = Self.slots(input)
        var builder = Builder(input, goal: max(5, input.minutes) - breaks.reduce(0, +))
        for slot in slots { builder.fill(slot) }
        builder.balance()
        var steps = builder.ordered()
        // After the first step: by then the learner is awake, and nothing of today has been taught yet.
        if let first = steps.first, let surprise = builder.judge.take(.surprise)?.step {
            steps.insert(DayStep(item: surprise.item, reason: surprise.reason, block: first.block, rule: surprise.rule), at: 1)
        }
        return Decision(steps: steps, breaks: breaks, passedOver: builder.judge.passedOver)
    }

    // MARK: - The shape of the day

    static func slots(_ input: Input) -> (slots: [PlanRules.Slot], breaks: [Int]) {
        var (slots, breaks) = input.rules.slots(for: input.minutes)
        if input.kind == .review { return (lightSlots(minutes: max(5, input.minutes) - breaks.reduce(0, +), blocks: breaks.count + 1), breaks) }
        guard input.minutes >= 60 else { return (slots, breaks) }
        // Beginners take more lessons; from B2, more listening and reading.
        if [.a0, .a1].contains(input.level), let index = slots.firstIndex(where: { $0.role == .language && $0.minutes >= 15 }) {
            let slot = slots[index]
            slots.replaceSubrange(index...index, with: [.init(role: .lesson, minutes: 12, block: slot.block), .init(role: .language, minutes: max(5, slot.minutes - 12), block: slot.block)])
        } else if [.b2, .c1].contains(input.level) {
            for index in slots.indices {
                switch slots[index].role {
                case .listen, .read, .input: slots[index].minutes = Int((Double(slots[index].minutes) * 1.15).rounded())
                case .language: slots[index].minutes = Int((Double(slots[index].minutes) * 0.85).rounded())
                default: break
                }
            }
        }
        return (input.off.contains(.weakest) ? slots : weighted(slots, input), breaks)
    }

    /// The weakest skills get longer steps, the strongest shorter ones, and the day stays as long as it was.
    private static func weighted(_ slots: [PlanRules.Slot], _ input: Input) -> [PlanRules.Slot] {
        let weights = StudyPlanEngine.weights(input.weighing)
        let average = weights.values.reduce(0, +) / Double(max(1, weights.count))
        var result = slots, before = 0, after = 0
        var changed: [Int] = []
        for (index, slot) in slots.enumerated() {
            let skills = Self.skills(for: slot.role)
            guard !skills.isEmpty else { continue }
            let weight = skills.map { weights[$0] ?? average }.max() ?? average
            changed.append(index)
            before += slot.minutes
            result[index].minutes = max(4, Int((Double(slot.minutes) * min(1.35, max(0.75, weight / average))).rounded()))
            after += result[index].minutes
        }
        guard after > 0 else { return slots }
        for index in changed { result[index].minutes = max(4, Int((Double(result[index].minutes) * Double(before) / Double(after)).rounded())) }
        return result
    }

    static func skills(for role: PlanRules.Role) -> [AdvancedSkillDomain] {
        switch role {
        case .language: return [.grammar, .writing]
        case .sentences: return [.writing]
        case .input: return [.listening, .reading]
        case .turn: return [.listening, .reading, .grammar, .writing]
        case .listen, .fun: return [.listening]
        case .read: return [.reading]
        case .speak, .pronounce, .apply: return [.speaking]
        case .review, .lesson, .mistakes, .recheck, .words, .say, .tutor, .recall: return []
        }
    }

    /// Review day: nothing new. A quarter review, then what was missed, then something enjoyable to hear, then a little speaking.
    private static func lightSlots(minutes: Int, blocks: Int) -> [PlanRules.Slot] {
        let parts: [(PlanRules.Role, Double)] = [(.review, 0.25), (.mistakes, 0.12), (.recheck, 0.2), (.fun, 0.28), (.speak, 0.15)]
        return parts.enumerated().map { index, part in
            PlanRules.Slot(role: part.0, minutes: max(2, Int((Double(minutes) * part.1).rounded())), block: index * blocks / parts.count)
        }
    }

    // MARK: - Filling it

    private struct Builder {
        let input: Input
        let goal: Int
        let weights: [AdvancedSkillDomain: Double]
        var steps: [DayStep] = []
        var taken: Set<String>
        var kinds: [StudyItem.Kind: Int] = [:]
        var given: [AdvancedSkillDomain: Double] = [:]
        var lessons: [StudyItem]
        var newWords: Int
        /// Who may stand where. Every step that isn't chosen from the library goes through it.
        var judge = Judge([], waited: [:])
        /// Checks of old knowledge that may still join the grammar and writing of an ordinary day.
        var checksLeft: Int
        let wishes: [String: (rank: Int, reason: String)]
        let wanted: [String: Int]
        let topics: [String: LearningTarget]

        init(_ input: Input, goal: Int) {
            self.input = input
            self.goal = goal
            weights = StudyPlanEngine.weights(input.weighing)
            taken = input.rejected.union(input.rules.paused)
            lessons = input.lessons.filter { !input.rejected.contains($0.key) }
            newWords = input.newWords
            checksLeft = input.minutes >= 90 ? 3 : 1
            wishes = input.coach?.wishes ?? [:]
            // The goal's own content goes first every other day, behind what the coach asked for.
            var wanted = input.off.contains(.coachPick) ? [:] : wishes.mapValues(\.rank)
            let own = GoalFocus.kinds(input.goal), day = Calendar.current.ordinality(of: .day, in: .era, for: input.now) ?? 0
            if !own.isEmpty, day % 2 == 0, !input.off.contains(.goalContent) {
                for item in input.library where own.contains(item.kind) && !input.yesterday.contains(item.kind.rawValue) && wanted[item.key] == nil { wanted[item.key] = 15 }
            }
            self.wanted = wanted
            topics = Dictionary(input.targets.flatMap { target in target.topic.content.map { ($0, target) } }, uniquingKeysWith: { first, _ in first })
            judge = Judge(claims(), waited: input.waited, off: input.off)
        }

        /// What each engine asks for today. Conditions here say only whether something is there and where it could stand; who gets the place is not
        /// decided here.
        private func claims() -> [DayClaim] {
            let isStudy = input.kind == .study, isShort = input.minutes < 30
            // A short day has one main step, so everything that wants to be in it wants that place.
            let main: Set<PlanRules.Role> = isShort ? [.lesson] : [], beside: Set<PlanRules.Role> = main.union([.language, .turn, .sentences])
            var result: [DayClaim] = []
            func ask(_ rule: DayRule, _ step: DayStep, _ places: Set<PlanRules.Role>, whole: Bool = false) {
                guard !input.rejected.contains(step.id), !taken.contains(step.id) else { return }
                var step = step
                step.rule = rule.rawValue
                result.append(DayClaim(rule: rule, step: step, places: places, isWhole: whole))
            }
            if isStudy {
                if let step = input.milestone { ask(.milestone, step, [.lesson], whole: step.reason.kind == .challenge) }
                if let next = lessons.first {
                    ask(next.part == 2 ? .halfLesson : .lesson, DayStep(item: next, reason: StepReason(kind: next.part == 2 ? .secondHalf : .nextLesson), block: 0), [.lesson])
                }
                if let step = input.root {
                    // A whole rule needs a lesson's room when the day is short; four sentences fit anywhere.
                    ask(.root, step, step.reason.kind == .root && input.minutes < 45 ? [.lesson] : beside.union([.mistakes]), whole: true)
                }
                if isShort {
                    if let made = input.library.first(where: { $0.kind == .made }) { ask(.made, DayStep(item: made, reason: reason(for: made), block: 0), main, whole: true) }
                    // Only what fits the place it asks for. A claim that is too long would be refused every day and wait forever.
                    let place = input.rules.slots(for: goal).slots.first { $0.role == .lesson }?.minutes ?? 5
                    if let other = pick([.listening, .reading, .writing, .grammar, .speaking], nil, room: place + 1, stretch: false), other.kind != .made {
                        ask(.breadth, DayStep(item: other, reason: reason(for: other), block: 0), main, whole: true)
                    }
                }
                if let step = input.surprise, input.minutes >= 15 { ask(.surprise, step, []) }
            }
            for (rule, items) in Dictionary(grouping: input.checks, by: rule(checking:)).sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                // What needs more than a corner asks for the lesson's own place, on days in which it would fit nowhere else.
                let places = beside.union([.recheck]).union(input.minutes < 90 && (items.first?.minutes ?? 0) > 6 ? [.lesson] : [])
                for item in items.prefix(4) { ask(rule, DayStep(item: item, reason: reason(checking: item), block: 0), places, whole: true) }
            }
            // Days without a part of their own for mistakes give them the place of a check.
            let hasOwnPart = input.minutes >= 90 || !isStudy, length = hasOwnPart ? 8 : 5
            let mending: Set<PlanRules.Role> = hasOwnPart ? [.mistakes] : beside.union([.mistakes])
            if let target = input.targets.first(where: { $0.topic.hasPractice }) {
                ask(.target, DayStep(item: StudyItem(id: target.topic.rawValue, kind: .target, skill: target.topic.isSound ? .speaking : .grammar, level: input.level.rawValue,
                                                     title: "Practise: \(target.topic.rawValue)", titleAr: "تدريب على هدفك", minutes: length),
                                     reason: StepReason(kind: .target, count: target.count, detail: target.topic.rawValue), block: 0), mending, whole: true)
            }
            if input.openMistakes > 0 {
                ask(.openMistakes, DayStep(item: StudyItem(id: "open", kind: .mistakes, skill: .grammar, level: input.level.rawValue, title: "Your mistakes", titleAr: "تدرّب على أخطائك", minutes: length),
                                           reason: StepReason(kind: .mistakes, count: input.openMistakes), block: 0), mending, whole: true)
            }
            return result
        }

        private func rule(checking item: StudyItem) -> DayRule {
            switch item.kind {
            case .lessonReview: return .lessonReview
            case .unitTest: return .unitTest
            default: return reason(checking: item).kind == .recheck ? .recheck : .secondCheck
            }
        }

        /// Kinds that come later today: done on the last day, or put away lately.
        private var tired: Set<String> {
            (input.off.contains(.variety) ? [] : input.yesterday).union(input.off.contains(.weary) ? [] : input.weary)
        }

        var total: Int { steps.reduce(0) { $0 + $1.item.minutes } }
        private var light: Bool { input.kind == .review }

        mutating func add(_ item: StudyItem, _ reason: StepReason, block: Int, rule: DayRule? = nil) {
            guard !taken.contains(item.key) else { return }
            taken.insert(item.key)
            kinds[item.kind, default: 0] += 1
            // A lesson on the path teaches every skill, so it takes no one's share: rules and writing still take turns.
            if item.kind != .lesson { given[item.skill, default: 0] += Double(item.minutes) }
            steps.append(DayStep(item: item, reason: reason, block: block, rule: rule?.rawValue))
        }

        mutating func fill(_ slot: PlanRules.Slot) {
            switch slot.role {
            case .review:
                guard input.dueWords > 0 else { return }
                let minutes = min(slot.minutes, max(2, Int((Double(input.dueWords) * ReviewLoad.minutesPerWord).rounded(.up))))
                let words = min(input.dueWords, max(1, Int(Double(minutes) / ReviewLoad.minutesPerWord)))
                add(StudyItem(id: "review", kind: .review, skill: .vocabulary, level: input.level.rawValue, title: "Review \(words) words",
                              titleAr: ArabicCount.agree("راجع \(words) كلمة"), minutes: minutes), StepReason(kind: .due, count: words), block: slot.block)
            case .lesson: fillLessons(slot)
            case .mistakes: fillMistakes(slot)
            case .recheck:
                var left = slot.minutes
                while left >= 3, let claim = judge.next(for: .recheck, where: { $0.step.item.minutes <= max(5, left + 2) }) {
                    add(claim.step.item, claim.step.reason, block: slot.block, rule: claim.rule)
                    left -= claim.step.item.minutes
                }
            case .words:
                guard newWords > 0 else { return }
                choose([.vocabulary], [.words, .phrases], minutes: slot.minutes, block: slot.block, limit: 1, reason: StepReason(kind: .words))
            case .language:
                let left = first(slot)
                if left >= 5 { choose([.grammar, .writing], nil, minutes: left, block: slot.block) }
            case .sentences:
                let left = first(slot)
                if left >= 5 { choose([.writing], [.produce], minutes: left, block: slot.block) }
            case .input: choose([.listening, .reading], nil, minutes: slot.minutes, block: slot.block, limit: 1)
            case .turn:
                let used = input.yesterday.compactMap(StudyItem.Kind.init(rawValue:))
                let heard = !Set(used).isDisjoint(with: [.situation, .episode, .part, .article, .foundation, .story, .own, .mytext])
                let wrote = !Set(used).isDisjoint(with: [.grammar, .contrast, .produce, .writing, .made])
                let left = first(slot)
                guard left >= 4 else { return }
                choose(heard && !wrote ? [.grammar, .writing] : (wrote && !heard ? [.listening, .reading] : [.listening, .reading, .grammar, .writing]), nil,
                       minutes: left, block: slot.block, limit: 1)
            case .listen: choose([.listening], nil, minutes: slot.minutes, block: slot.block)
            case .read: choose([.reading], nil, minutes: slot.minutes, block: slot.block)
            case .fun: choose([.listening, .reading, .vocabulary], [.part, .episode, .story, .game], minutes: slot.minutes, block: slot.block, reason: StepReason(kind: .light))
            case .pronounce: choose([.speaking], [.drill, .sound, .rhythm], minutes: slot.minutes, block: slot.block, limit: 1)
            case .speak:
                if slot.minutes < 5 { say(slot) } else { choose([.speaking], nil, minutes: slot.minutes, block: slot.block) }
            case .say: say(slot)
            case .tutor:
                guard input.canCall else { choose([.speaking], nil, minutes: slot.minutes, block: slot.block); return }
                add(StudyItem(id: "call", kind: .tutor, skill: .speaking, level: input.level.rawValue, title: "Talk to your tutor", titleAr: "تكلّم مع مدرّسك", minutes: slot.minutes),
                    input.coach?.call.flatMap { $0.goalAr.isEmpty ? nil : StepReason(kind: .coach, detail: LfE("هدف المكالمة: %@", "The goal of the call: %@", $0.goalAr)) }
                        ?? StepReason(kind: .tutor), block: slot.block)
            case .recall:
                guard steps.contains(where: { $0.item.kind == .lesson }) else { choose([.writing], [.produce], minutes: slot.minutes, block: slot.block, limit: 1); return }
                add(StudyItem(id: "today", kind: .recall, skill: .writing, level: input.level.rawValue, title: "Today's lesson from memory", titleAr: "درس اليوم من ذاكرتك", minutes: slot.minutes),
                    StepReason(kind: .recall), block: slot.block)
            case .apply: choose([.speaking, .vocabulary], newWords > 0 ? [.career, .talk, .phrases, .mission, .scenario, .interview] : [.career, .talk, .mission, .scenario, .interview], minutes: slot.minutes, block: slot.block, limit: 1)
            }
        }

        /// What stands under a repeated mistake, then a check that is due, before anything new is added to them. Returns the minutes left.
        private mutating func first(_ slot: PlanRules.Slot) -> Int {
            guard !light else { return slot.minutes }
            var left = slot.minutes, more = checksLeft
            while let claim = judge.next(for: slot.role, where: { claim in
                claim.rule == .root ? claim.step.item.minutes <= left + 4 : more > 0 && claim.step.item.minutes * 2 <= left + 2
            }) {
                add(claim.step.item, claim.step.reason, block: slot.block, rule: claim.rule)
                left -= claim.step.item.minutes
                if claim.rule == .root { break }
                more -= 1
            }
            checksLeft = more
            return left
        }

        func reason(checking item: StudyItem) -> StepReason {
            if item.kind == .lessonReview { return StepReason(kind: .lessonReview) }
            let isOld = [.check, .unitCheck].contains(item.kind) && DelayedMastery.stage(item.checkedID, in: input.progress.knowledgeStates, now: input.now) == .recheck
            return StepReason(kind: isOld ? .recheck : .check)
        }

        private mutating func say(_ slot: PlanRules.Slot) {
            add(DayPlanner.say(level: input.level, minutes: min(4, slot.minutes)), StepReason(kind: .daily), block: slot.block)
        }

        private mutating func fillLessons(_ slot: PlanRules.Slot) {
            guard !light else { return }
            guard let claim = judge.next(for: .lesson, where: { claim in
                // The way through the course, and what lies under a mistake, may stretch a short day. Nothing else may.
                [.milestone, .halfLesson, .lesson, .root, .made].contains(claim.rule) || claim.step.item.minutes <= slot.minutes + 4
            }) else { takeLessons(slot, slot.minutes); return }
            if [.lesson, .halfLesson].contains(claim.rule) { takeLessons(slot, slot.minutes); return }
            add(claim.step.item, claim.step.reason, block: slot.block, rule: claim.rule)
            // Today is already something else than a lesson.
            judge.satisfy(.breadth)
            // If the unit turns out to be known, its lessons are not needed.
            if claim.step.reason.kind == .challenge { lessons = []; judge.withdraw([.lesson, .halfLesson]) }
            let left = slot.minutes - claim.step.item.minutes
            if !claim.isWhole, left >= 5 { takeLessons(slot, left, beside: true) }
        }

        /// The next lesson, or as many as fit. `beside`: something else already stands in this part of the day.
        private mutating func takeLessons(_ slot: PlanRules.Slot, _ minutes: Int, beside: Bool = false) {
            var left = minutes, first = !beside
            while let lesson = lessons.first, first || left >= lesson.minutes * 3 / 4 {
                lessons.removeFirst()
                if first, lesson.part == nil, slot.minutes < lesson.minutes * 3 / 4 {
                    add(lesson.firstHalf, StepReason(kind: .firstHalf), block: slot.block, rule: .lesson)
                    return
                }
                add(lesson, StepReason(kind: lesson.part == 2 ? .secondHalf : .nextLesson), block: slot.block, rule: lesson.part == 2 ? .halfLesson : .lesson)
                left -= lesson.minutes
                first = false
            }
            // The level's lessons are finished: grammar takes their place.
            if first { choose([.grammar, .writing], nil, minutes: slot.minutes, block: slot.block, limit: 1) }
        }

        private mutating func fillMistakes(_ slot: PlanRules.Slot) {
            var left = slot.minutes
            while left >= 3, let claim = judge.next(for: .mistakes, where: { $0.rule != .root || $0.step.item.minutes <= left + 4 }) {
                var item = claim.step.item
                if claim.rule != .root { item.minutes = min(8, max(4, left)) }
                add(item, claim.step.reason, block: slot.block, rule: claim.rule)
                left -= item.minutes
            }
        }

        // MARK: Choosing from the library

        private mutating func choose(_ skills: [AdvancedSkillDomain], _ allowed: Set<StudyItem.Kind>?, minutes: Int, block: Int, limit: Int = 4, reason: StepReason? = nil) {
            if limit > 1, minutes >= 12, allowed == nil, reason == nil, !input.off.contains(.best), let set = together(skills, minutes: minutes, limit: limit) {
                for item in set { add(item, self.reason(for: item), block: block) }
                return
            }
            var left = minutes, count = 0
            while count < limit, count == 0 || left >= 5 {
                guard let item = pick(skills, allowed, room: left, stretch: count == 0) else { return }
                add(item, reason ?? self.reason(for: item), block: block)
                left -= item.minutes
                count += 1
            }
        }

        /// The best step for the skill that needs it most is certain; what goes beside it is chosen so that the whole time is worth the most.
        private func together(_ skills: [AdvancedSkillDomain], minutes: Int, limit: Int) -> [StudyItem]? {
            guard let first = pick(skills, nil, room: minutes, stretch: true) else { return nil }
            let left = minutes - first.minutes
            guard left >= 4 else { return [first] }
            let total = weights.values.reduce(0, +), day = Double(goal)
            var items: [StudyItem] = [], options: [Budget.Option] = []
            for skill in skills {
                // What each skill is still owed today, and less for a second step of the same skill or kind.
                let share: Double = day * (weights[skill] ?? 0) / total, had: Double = (given[skill] ?? 0) + (skill == first.skill ? Double(first.minutes) : 0)
                let owed: Double = max(0.15, (share - had) / max(1, day))
                var used = kinds
                used[first.kind, default: 0] += 1
                var open = input.library.filter { $0.skill == skill && $0.minutes <= left && $0.key != first.key && $0.kind != first.kind && !taken.contains($0.key) && !taken.contains($0.id) }
                for place in 0..<4 {
                    guard let next = StudyPlanEngine.best(open, input: input.weighing, kinds: used, first: input.off.contains(.targetContent) ? [] : Set(topics.keys), tired: tired, wanted: wanted) else { break }
                    open.removeAll { $0.kind == next.kind }
                    // Minutes are worth more on a weak skill, on what the coach asked for, and on what suits the learner best.
                    let wish = wanted[next.key] == nil ? 1.0 : 1.5
                    let value: Double = Double(next.minutes) * (0.5 + owed) * wish, order: Double = 1 - 0.12 * Double(place)
                    options.append(.init(index: items.count, minutes: next.minutes, value: value * order, group: next.kind.rawValue))
                    items.append(next)
                }
            }
            return [first] + Budget.best(options, minutes: left, limit: limit - 1).map { items[$0] }
        }

        /// The skill furthest behind its share first; inside it, a target's content, then what suits the level and wasn't done yesterday.
        func pick(_ skills: [AdvancedSkillDomain], _ allowed: Set<StudyItem.Kind>?, room: Int, stretch: Bool) -> StudyItem? {
            let total = weights.values.reduce(0, +), day = Double(goal)
            let order = skills.sorted { a, b in
                let x = day * (weights[a] ?? 0) / total - (given[a] ?? 0), y = day * (weights[b] ?? 0) / total - (given[b] ?? 0)
                return x == y ? a.rawValue < b.rawValue : x > y
            }
            func open(_ skill: AdvancedSkillDomain, _ most: Int) -> [StudyItem] {
                input.library.filter { item in
                    item.skill == skill && item.minutes <= most && !taken.contains(item.key) && !taken.contains(item.id)
                        && (allowed?.contains(item.kind) ?? (item.kind != .words && item.kind != .phrases || newWords > 0))
                }
            }
            for skill in order {
                if let item = StudyPlanEngine.best(open(skill, room + (stretch ? room / 2 + 2 : 3)), input: input.weighing, kinds: kinds,
                                                   first: input.off.contains(.targetContent) ? [] : Set(topics.keys), tired: tired, harder: input.load > 0 && [.listening, .reading].contains(skill),
                                                   wanted: wanted) { return item }
            }
            guard stretch else { return nil }
            // Nothing that short is left: the shortest of what there is.
            return order.compactMap { skill in open(skill, max(16, room * 2)).min { $0.minutes < $1.minutes } }.first
        }

        func reason(for item: StudyItem) -> StepReason {
            if let wish = wishes[item.key] { return StepReason(kind: .coach, detail: wish.reason) }
            if let target = topics[item.id] { return StepReason(kind: .target, count: target.count, detail: target.topic.rawValue) }
            let sessions = input.progress.practiceSessions.filter { $0.domain == item.skill }
            guard let last = sessions.map(\.createdAt).max() else { return StepReason(kind: .untried, detail: item.skill.rawValue) }
            let days = Calendar.current.dateComponents([.day], from: last.startOfDay, to: input.now.startOfDay).day ?? 0
            if days >= 7 { return StepReason(kind: .rested, count: days, detail: item.skill.rawValue) }
            let recent = sessions.filter { $0.isMeasured != false && input.now.timeIntervalSince($0.createdAt) < 21 * 86_400 }
            let average = recent.map(\.score).reduce(0, +) / Double(max(1, recent.count))
            if !recent.isEmpty, average < 0.75, weights.max(by: { $0.value < $1.value })?.key == item.skill {
                return StepReason(kind: .weakest, count: Int((average * 100).rounded()), detail: item.skill.rawValue)
            }
            if item.returning > 0 { return StepReason(kind: .returning, count: item.returning) }
            return StepReason(kind: .balance, detail: item.skill.rawValue)
        }

        // MARK: Making it fit

        mutating func balance() {
            let calm: Set<StudyItem.Kind> = [.part, .episode, .situation, .talk, .mission, .drill, .story, .scenario, .activity]
            let last = steps.map(\.block).max() ?? 0
            while goal - total >= 4 {
                let block = (0...last).min { minutes(in: $0) < minutes(in: $1) } ?? 0
                let skills: [AdvancedSkillDomain] = light ? [.listening, .speaking] : StudyPlanEngine.skills.filter { $0 != .vocabulary }
                guard let item = pick(skills, light ? calm : nil, room: goal - total, stretch: false) else { break }
                add(item, reason(for: item), block: block)
            }
            let limit = goal + max(2, goal / 10)
            if total > limit, goal <= 40, let index = steps.firstIndex(where: { $0.item.kind == .lesson && $0.item.part == nil && $0.item.minutes >= 8 }) {
                let lesson = steps[index].item
                steps[index] = DayStep(item: lesson.firstHalf, reason: StepReason(kind: .firstHalf), block: steps[index].block, rule: steps[index].rule)
            }
            while total > limit {
                let floor = goal * 4 / 5
                let speaking = steps.filter { DayPlanner.speech.contains($0.item.kind) }
                let extra = steps.indices.filter { index in
                    let step = steps[index]
                    guard ![.review, .lesson, .target, .project, .levelTest, .stepForm, .probe].contains(step.item.kind), step.reason.kind != .root, step.reason.kind != .challenge, total - step.item.minutes >= floor else { return false }
                    return !(speaking.count == 1 && speaking[0].id == step.id)
                }
                guard let index = extra.max(by: { steps[$0].item.minutes < steps[$1].item.minutes }) else { break }
                steps.remove(at: index)
            }
            if !steps.contains(where: { DayPlanner.speech.contains($0.item.kind) }) {
                add(DayPlanner.say(level: input.level, minutes: 2), StepReason(kind: .daily), block: last)
            }
        }

        private func minutes(in block: Int) -> Int { steps.filter { $0.block == block }.reduce(0) { $0 + $1.item.minutes } }

        /// By block. Inside one: review, then new, then the rest, and speaking last.
        func ordered() -> [DayStep] {
            func rank(_ step: DayStep) -> Int {
                switch step.item.kind {
                case .review: return 0
                case .probe: return 0
                case .lesson, .project, .levelTest, .stepForm: return 1
                case .talk, .say, .mission, .career, .scenario, .interview: return 3
                case .tutor: return 4
                case .recall: return 5
                default: return 2
                }
            }
            return steps.enumerated().sorted { a, b in
                (a.element.block, rank(a.element), a.offset) < (b.element.block, rank(b.element), b.offset)
            }.map(\.element)
        }
    }

    static func say(level: CEFRLevel, minutes: Int) -> StudyItem {
        StudyItem(id: "today", kind: .say, skill: .speaking, level: level.rawValue, title: "Say two sentences", titleAr: "قل جملتين بصوتك", minutes: max(2, minutes))
    }

    // MARK: - Changing the day

    /// Another step for the same skill, about as long.
    static func replacement(for step: DayStep, in plan: DayPlan, _ input: Input) -> DayStep? {
        guard step.item.isReplaceable else { return nil }
        var input = input
        input.rejected = plan.rejected.union(plan.steps.map(\.id))
        let builder = Builder(input, goal: max(step.item.minutes, 5))
        let others = Set(StudyItem.Kind.allCases).subtracting([step.item.kind])
        let item = builder.pick([step.item.skill], others, room: step.item.minutes, stretch: true)
            ?? builder.pick([step.item.skill], [step.item.kind], room: step.item.minutes, stretch: true)
        return item.map { DayStep(item: $0, reason: StepReason(kind: .chosen), block: step.block) }
    }

    /// The IELTS plan with the level test, and the coach's practice on long days. Something shorter gives up its place.
    static func joined(_ steps: [DayStep], _ input: Input) -> [DayStep] { exam(steps, input).steps }

    static func exam(_ steps: [DayStep], _ input: Input) -> Decision {
        var result = steps
        let start = steps.first?.item.kind == .review ? 1 : 0
        func add(_ step: DayStep) {
            guard !input.rejected.contains(step.id), !result.contains(where: { $0.id == step.id }) else { return }
            var step = step
            step.block = result.indices.contains(start) ? result[start].block : 0
            result.insert(step, at: min(start, result.count))
        }
        var builder = Builder(input, goal: input.minutes)
        if input.minutes >= 45, let made = input.library.first(where: { $0.kind == .made }) { add(DayStep(item: made, reason: builder.reason(for: made), block: 0)) }
        // One thing at a time beside the exam: what lies under a mistake, a check, a target. The judge says which.
        if input.minutes >= 45, let claim = builder.judge.next(for: .language, where: { $0.step.item.minutes <= 15 }) { add(claim.step) }
        // What the coach wants most, beside the exam's own practice.
        if input.minutes >= 60, let wish = input.library.filter({ ![.made, .mytext].contains($0.kind) && $0.minutes <= 16 && (builder.wishes[$0.key]?.rank ?? 99) < 9 })
            .min(by: { (builder.wishes[$0.key]?.rank ?? 99) < (builder.wishes[$1.key]?.rank ?? 99) }) { add(DayStep(item: wish, reason: builder.reason(for: wish), block: 0)) }
        if let step = input.milestone, step.item.kind == .levelTest { add(step) }
        let most = max(input.minutes * 23 / 20, input.minutes + 5)
        while result.reduce(0, { $0 + $1.item.minutes }) > most,
              let index = result.lastIndex(where: { ![.coach, .root].contains($0.reason.kind) && ([.grammar, .words, .lesson].contains($0.item.kind) || $0.item.id == "correction") }) { result.remove(at: index) }
        return Decision(steps: result, breaks: [], passedOver: builder.judge.passedOver.filter { ![.lesson, .halfLesson, .milestone, .made, .breadth, .surprise].contains($0) })
    }

    /// Two weak results in a row: what is left becomes shorter and lighter. Nil when there is nothing to lighten.
    static func eased(_ plan: DayPlan, _ input: Input) -> DayPlan? {
        let heavy: Set<StudyItem.Kind> = [.grammar, .contrast, .produce, .writing, .words, .phrases, .mission, .made, .career, .interview, .unitTest]
        let left = plan.steps.filter { !plan.isOver($0) && heavy.contains($0.item.kind) }
        guard let longest = left.max(by: { $0.item.minutes < $1.item.minutes }) else { return nil }
        var result = plan
        result.eased = true
        let builder = Builder(input, goal: 20)
        var light: DayStep?
        // The missed items themselves, or something easy to hear, in place of the hardest step.
        if input.openMistakes > 0, !plan.steps.contains(where: { $0.item.kind == .mistakes }) {
            light = DayStep(item: StudyItem(id: "open", kind: .mistakes, skill: .grammar, level: input.level.rawValue, title: "Your mistakes", titleAr: "تدرّب على أخطائك", minutes: 4),
                            reason: StepReason(kind: .eased), block: longest.block)
        } else if let item = builder.pick([.listening, .reading], [.part, .episode, .story, .game, .activity], room: 8, stretch: true), item.minutes < longest.item.minutes,
                  !plan.steps.contains(where: { $0.id == item.key }) {
            light = DayStep(item: item, reason: StepReason(kind: .eased), block: longest.block)
        }
        guard let index = result.steps.firstIndex(where: { $0.id == longest.id }) else { return nil }
        if let light { result.steps[index] = light } else { result.steps.remove(at: index) }
        // A long afternoon loses a second one.
        if result.minutesLeft > 40, let second = result.steps.filter({ !result.isOver($0) && heavy.contains($0.item.kind) }).max(by: { $0.item.minutes < $1.item.minutes }) {
            result.steps.removeAll { $0.id == second.id }
        }
        guard result.next != nil else { return nil }
        result.updatedAt = .now
        return result
    }

    /// One more step, for whoever has time.
    /// `room`: minutes of the learner's own time that are left. Nil: they only said that they have more.
    static func extra(in plan: DayPlan, _ input: Input, room: Int? = nil) -> DayStep? {
        var input = input
        input.rejected = plan.rejected.union(plan.steps.map(\.id))
        var builder = Builder(input, goal: max(10, input.minutes))
        for step in plan.steps { builder.given[step.item.skill, default: 0] += Double(step.item.minutes) }
        let skills = StudyPlanEngine.skills.filter { $0 != .vocabulary }
        guard let item = room.flatMap({ builder.pick(skills, nil, room: $0, stretch: false) }) ?? builder.pick(skills, nil, room: min(10, room ?? 10), stretch: true) else { return nil }
        return DayStep(item: item, reason: StepReason(kind: .added, detail: item.skill.rawValue), block: plan.steps.map(\.block).max() ?? 0)
    }

    /// What is left of the lesson, or the next one when the day had none: for whoever has a few more minutes after a day that is already complete.
    static func onward(in plan: DayPlan, next: StudyItem?) -> DayStep? {
        guard let next, plan.isFinished, !plan.isExam, plan.stopped != true, [.study, .comeback].contains(plan.kind), plan.feedback != .hard else { return nil }
        let step: DayStep
        if next.part == 2 {
            step = DayStep(item: next, reason: StepReason(kind: .secondHalf), block: 0)
        } else if plan.steps.contains(where: { $0.item.kind == .lesson && plan.done.contains($0.id) }) {
            return nil
        } else if plan.goal < 15 {
            step = DayStep(item: next.firstHalf, reason: StepReason(kind: .firstHalf), block: 0)
        } else {
            step = DayStep(item: next, reason: StepReason(kind: .nextLesson), block: 0)
        }
        return plan.steps.contains { $0.id == step.id } || plan.rejected.contains(step.id) ? nil : step
    }

    /// The best thing to do now among these kinds.
    /// `among`: the rows of the door that asked, for the kinds that are screens.
    static func suggestion(kinds: Set<StudyItem.Kind>, among rows: Set<String>? = nil, _ input: Input) -> DayStep? {
        var input = input
        input.library.removeAll { !kinds.contains($0.kind) || ([.activity, .game].contains($0.kind) && rows?.contains($0.id) == false) }
        let builder = Builder(input, goal: 60)
        let skills = Set(input.library.filter { kinds.contains($0.kind) }.map(\.skill)).sorted { $0.rawValue < $1.rawValue }
        guard !skills.isEmpty, let item = builder.pick(skills, kinds, room: 20, stretch: true) else { return nil }
        return DayStep(item: item, reason: builder.reason(for: item), block: 0)
    }

    /// Ten minutes in all, with whatever is already done.
    static func shortened(_ plan: DayPlan, _ input: Input) -> DayPlan {
        var result = plan, input = input
        let finished = plan.steps.filter { plan.done.contains($0.id) }
        let left = 10 - finished.reduce(0) { $0 + $1.item.minutes }
        result.kind = .short
        result.breaks = []
        result.skipped = []
        input.minutes = max(5, left)
        input.kind = plan.kind == .review ? .review : .study
        input.newWords /= 2
        let kinds = Set(finished.map(\.item.kind))
        let spoke = !kinds.isDisjoint(with: speech)
        let rest = left < 2 ? [] : self.plan(input).steps.filter { !kinds.contains($0.item.kind) && !(spoke && $0.item.kind == .say) }
        result.steps = (finished + rest).map { DayStep(item: $0.item, reason: $0.reason, block: 0, rule: $0.rule) }
        result.updatedAt = .now
        return result
    }
}

extension StudyItem {
    /// Half today. The other half is the first thing on the next study day.
    var firstHalf: StudyItem {
        var half = self
        half.part = 1
        half.minutes = max(3, (minutes + 1) / 2)
        return half
    }

    /// A call can be changed for speaking practice that needs no internet.
    var isReplaceable: Bool { isFromLibrary || kind == .tutor }

    var isFromLibrary: Bool {
        switch kind {
        case .review, .lesson, .check, .unitTest, .unitCheck, .lessonReview, .target, .mistakes, .say, .tutor, .recall, .exam, .project, .levelTest, .stepForm, .probe, .surprise: return false
        default: return true
        }
    }
}
