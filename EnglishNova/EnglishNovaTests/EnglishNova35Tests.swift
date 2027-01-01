import XCTest
@testable import EnglishNova

/// 3.5: what is known, what lies under a mistake, what stays, and a year of days for very different learners.
final class EnglishNova35Tests: XCTestCase {
    private func day(_ offset: Double) -> Date { Date(timeIntervalSince1970: 1_790_000_000 + offset * 86_400) }

    private func word(_ english: String, example: String = "", part: String = "noun") -> VocabularyWord {
        VocabularyWord(id: english, english: english, arabic: "معنى " + english, example: example, exampleArabic: "مثال", partOfSpeech: part, phonetic: nil)
    }

    // MARK: - Knowing

    func testMasteryIsAskedAgainAndCanBeLost() {
        let id = "library:g-x"
        var states: [String: KnowledgeState] = [:]
        func record(_ key: String, _ score: Double, _ offset: Double) { states[key] = MasteryEngine.updatedState(current: states[key], itemID: key, score: score, now: day(offset)) }
        func stage(_ offset: Double) -> DelayedMastery.Stage { DelayedMastery.stage(id, in: states, now: day(offset)) }
        func grade(_ offset: Double) -> KnowledgeGrade { KnowledgeGrade.of(id, in: states, now: day(offset)) }
        let later = DelayedMastery.laterID(id)
        XCTAssertEqual(grade(0), .unseen)
        record(id, 0.9, 0)
        XCTAssertEqual(grade(1), .helped)
        XCTAssertEqual(stage(3.1), .due)
        record(later, 0.9, 3.1)
        XCTAssertEqual(stage(10), .mastered)
        XCTAssertEqual(grade(10), .alone)
        XCTAssertEqual(stage(18), .recheck, "two weeks after the second check")
        XCTAssertTrue(stage(18).isMastered)
        record(later, 0.9, 18)
        XCTAssertEqual(grade(19), .applied)
        XCTAssertEqual(stage(60), .mastered)
        XCTAssertEqual(stage(64), .recheck, "six weeks after that")
        record(later, 1, 64)
        XCTAssertEqual(grade(70), .kept)
        XCTAssertEqual(stage(180), .mastered)
        XCTAssertEqual(stage(185), .recheck)

        record(later, 0.3, 185)
        XCTAssertLessThan(grade(186), .alone, "forgetting is seen")
        XCTAssertEqual(stage(186.1), .due)
        record(later, 0.3, 186.5)
        XCTAssertEqual(stage(188), .learning, "forgotten twice in a row: it is taught again")
        record(id, 0.9, 189)
        XCTAssertEqual(stage(193), .due)
        XCTAssertEqual(states[later]?.recalls?.map(\.right), [true, true, false], "only what came back after days")

        // A surprise question that went wrong brings the check forward.
        record(later, 0.9, 193)
        XCTAssertEqual(stage(195), .mastered)
        record(DelayedMastery.slipID(id), 0, 196)
        XCTAssertEqual(stage(196), .recheck)
    }

    func testTwiceInOneEveningIsOnce() {
        var state = MasteryEngine.updatedState(current: nil, itemID: "x", score: 1, now: day(0))
        state = MasteryEngine.updatedState(current: state, itemID: "x", score: 1, now: day(0.05))
        XCTAssertEqual(state.kept, 1)
        XCTAssertEqual(MasteryEngine.updatedState(current: state, itemID: "x", score: 1, now: day(1)).kept, 2)
    }

    func testWhatOlderVersionsSavedIsStillRead() throws {
        let old = #"{"itemID":"later:x","difficulty":5,"stabilityDays":3,"successes":2,"lapses":0,"nextReviewAt":0,"lastReviewedAt":0}"#
        let state = try JSONDecoder().decode(KnowledgeState.self, from: Data(old.utf8))
        XCTAssertEqual(state.kept, 1)
        XCTAssertNil(state.recalls)
        let card = ReviewCard(word: word("calm"))
        XCTAssertNil(try JSONDecoder().decode(ReviewCard.self, from: JSONEncoder().encode(card)).facets)
    }

    // MARK: - Four sides of a word

    func testAWordIsAskedFromEverySide() {
        var card = ReviewCard(word: word("consider", example: "Please consider my idea."))
        XCTAssertEqual(WordCheck.facet(for: card), .read)
        var seen: [WordFacet] = [], now = day(0)
        for _ in 0..<9 {
            let facet = WordCheck.facet(for: card)
            seen.append(facet)
            card = WordCheck.reviewed(card, facet: facet, grade: .good, right: true, now: now)
            now = card.dueDate.addingTimeInterval(60)
        }
        XCTAssertEqual(Set(seen), Set(WordFacet.allCases), "\(seen)")
        XCTAssertLessThan(try XCTUnwrap(seen.firstIndex(of: .heard)), try XCTUnwrap(seen.firstIndex(of: .written)))
        XCTAssertGreaterThanOrEqual(KnowledgeGrade.of(card), .applied)
        XCTAssertFalse((card.recalls ?? []).isEmpty)
        XCTAssertFalse(WordCheck.isTypable("How long does it take to get there?"))
    }

    func testNotWritingAWordIsNotForgettingIt() {
        var card = ReviewCard(word: word("receive"), repetitions: 4, lastReviewedAt: day(-20))
        card.stabilityDays = 20
        let failed = WordCheck.reviewed(card, facet: .written, grade: .again, right: false, now: day(0))
        XCTAssertEqual(failed.stabilityDays, 14, accuracy: 0.01)
        XCTAssertEqual(failed.repetitions, 4)
        XCTAssertEqual(failed.dueDate, day(1))
        XCTAssertEqual(failed.facets?["written"]?.wrong, 1)
        XCTAssertEqual(failed.recalls?.last?.right, false)
        XCTAssertLessThan(WordCheck.reviewed(card, facet: .read, grade: .again, right: false, now: day(0)).stabilityDays, 8)
    }

    func testATypedAnswerIsMarkedFairly() {
        XCTAssertEqual(WordCheck.mark(" To Receive. ", for: "receive"), .good)
        XCTAssertEqual(WordCheck.mark("recieve", for: "receive"), .hard)
        XCTAssertEqual(WordCheck.mark("receve", for: "receive"), .hard)
        XCTAssertEqual(WordCheck.mark("cat", for: "car"), .again)
        XCTAssertEqual(WordCheck.mark("", for: "car"), .again)
        XCTAssertEqual(WordCheck.gap(word("car", example: "My car is new.")), "My ____ is new.")
        XCTAssertNil(WordCheck.gap(word("car", example: "I like scary films.")))
    }

    // MARK: - What lies under a mistake

    func testTheMapOfRulesIsRealAndHasNoCircles() async {
        let ids = Set(await LibraryStore.shared.grammar().map(\.id))
        for (rule, below) in RuleMap.base {
            XCTAssertTrue(ids.contains(rule), rule)
            for next in below {
                XCTAssertTrue(ids.contains(next), next)
                XCTAssertFalse(RuleMap.under(next).contains(rule), "\(rule) stands on itself")
                XCTAssertLessThanOrEqual(next.dropFirst(2).prefix(2), rule.dropFirst(2).prefix(2), "\(rule) stands on something taught later")
            }
        }
        XCTAssertEqual(RuleMap.under("g-b1-08").first, "g-a1-01", "the deepest first")
        XCTAssertTrue(RuleMap.under("g-b1-08").contains("g-a2-03"))
    }

    func testTheCauseIsCheckedBeforeItIsTreated() {
        var states: [String: KnowledgeState] = [:]
        func know(_ rule: String) {
            let id = LibraryBookmarks.knowledgeID(rule)
            states[id] = MasteryEngine.updatedState(current: nil, itemID: id, score: 0.9, now: day(-30))
            states[DelayedMastery.laterID(id)] = MasteryEngine.updatedState(current: nil, itemID: id, score: 0.9, now: day(-5))
        }
        func probe(_ rule: String, _ score: Double, _ offset: Double) { states[Diagnosis.probeID(rule)] = MasteryEngine.updatedState(current: states[Diagnosis.probeID(rule)], itemID: rule, score: score, now: day(offset)) }
        // The past simple question stands on the present one, and on irregular verbs.
        XCTAssertEqual(Diagnosis.next(for: ["g-a2-04"], in: states, now: day(0)), .probe("g-a1-01"))
        know("g-a1-01"); know("g-a1-05"); know("g-a2-02"); know("g-a1-06")
        XCTAssertEqual(Diagnosis.next(for: ["g-a2-04"], in: states, now: day(0)), .probe("g-a2-03"))
        probe("g-a2-03", 1, 0)
        XCTAssertNil(Diagnosis.next(for: ["g-a2-04"], in: states, now: day(1)), "what is below is firm: work on the rule itself")
        probe("g-a2-03", 0.25, 1)
        XCTAssertEqual(Diagnosis.next(for: ["g-a2-04"], in: states, now: day(2)), .relearn("g-a2-03"))
        let id = LibraryBookmarks.knowledgeID("g-a2-03")
        states[id] = MasteryEngine.updatedState(current: nil, itemID: id, score: 0.9, now: day(2))
        XCTAssertNil(Diagnosis.next(for: ["g-a2-04"], in: states, now: day(3)), "studied since: its own checks look after it")
        XCTAssertEqual(Diagnosis.suspects(targets: [LearningTarget(topic: .past, count: 4, since: day(0), successes: 0)], states: [:], level: .a2), ["g-a2-04"])
    }

    func testMistakesThatBlockUnderstandingComeFirst() {
        func mistake(_ wrong: String, _ right: String, _ offset: Double) -> LearningMistake {
            LearningMistake(id: UUID().uuidString, category: "", source: "", prompt: "", learnerAnswer: wrong, correction: right, explanationAr: "", createdAt: day(offset), reviewCount: 0, resolved: false)
        }
        let list = (0..<3).flatMap { [mistake("I have car", "I have a car", Double($0)), mistake("Where you are going", "Where are you going", Double($0))] }
        XCTAssertEqual(LearningTargets.active(mistakes: list, sessions: [], now: day(4)).map(\.topic), [.wordOrder, .articles])
        XCTAssertEqual(LearningTargets.history(mistakes: list, sessions: []).found, 2)
        XCTAssertEqual(LearningTargets.history(mistakes: list, sessions: []).solved, 0)
    }

    // MARK: - The arithmetic

    func testBeliefFollowsTheEvidence() {
        let once = Belief.updated(Belief.prior, score: 1), wrong = Belief.updated(0.9, score: 0)
        XCTAssertGreaterThan(once, 0.9, "several sentences right, typed, are hard to guess")
        XCTAssertLessThan(wrong, 0.4)
        XCTAssertGreaterThan(wrong, 0.005, "but a bad day is not proof of nothing")
        XCTAssertEqual(Belief.updated(0.5, score: 0.5), 0.5, accuracy: 0.25, "half right says little")
        XCTAssertGreaterThan(Belief.doubt(0.5), Belief.doubt(0.8))
        var states: [String: KnowledgeState] = [:]
        XCTAssertEqual(Belief.ofRule("g-a2-03", in: states, now: day(0)), Belief.prior, accuracy: 0.001)
        // The present perfect was mastered, so its past participles are there too, although nobody asked.
        states[DelayedMastery.laterID(LibraryBookmarks.knowledgeID("g-b1-01"))] = MasteryEngine.updatedState(current: nil, itemID: "x", score: 1, now: day(-1))
        XCTAssertGreaterThan(Belief.ofRule("g-a2-03", in: states, now: day(0)), 0.35)
        states[Diagnosis.probeID("g-a2-03")] = MasteryEngine.updatedState(current: nil, itemID: "x", score: 0.2, now: day(-1))
        XCTAssertLessThan(Belief.ofRule("g-a2-03", in: states, now: day(0)), 0.35)
    }

    func testTheScheduleLearnsHowThisPersonForgets() {
        // Asked when nine in ten should be remembered.
        func recalls(_ right: Int, of total: Int) -> [Recall] { (0..<total).map { Recall(at: day(Double($0)), days: 10, right: $0 < right, expected: 0.9) } }
        XCTAssertEqual(Forgetting.factor(recalls(5, of: 10)), 1, "too little to say")
        XCTAssertEqual(Forgetting.factor(recalls(108, of: 120)), 1, accuracy: 0.08)
        XCTAssertLessThan(Forgetting.factor(recalls(80, of: 120)), 0.75)
        XCTAssertGreaterThan(Forgetting.factor(recalls(118, of: 120)), 1.25)
        let card = ReviewCard(word: word("calm"), repetitions: 3, lastReviewedAt: day(-10), stabilityDays: 10)
        let usual = AdaptiveReviewEngine.reviewed(card, grade: .good, now: day(0)), slow = AdaptiveReviewEngine.reviewed(card, grade: .good, now: day(0), factor: 1.4)
        XCTAssertEqual(slow.dueDate.timeIntervalSince(day(0)) / usual.dueDate.timeIntervalSince(day(0)), 1.4, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(usual.recalls?.last?.expected), 0.9, accuracy: 0.01)
        let id = "library:x", states = [id: KnowledgeState(itemID: id, successes: 1, lastReviewedAt: day(-20)), DelayedMastery.laterID(id): KnowledgeState(itemID: id, successes: 1, lastReviewedAt: day(-12))]
        XCTAssertEqual(DelayedMastery.stage(id, in: states, now: day(0), factor: 1), .mastered)
        XCTAssertEqual(DelayedMastery.stage(id, in: states, now: day(0), factor: 0.7), .recheck)
    }

    func testYesterdayCountsMoreThanLastMonth() throws {
        let average = try XCTUnwrap(Recency.average([(1, day(0)), (0, day(-10))], now: day(0)))
        XCTAssertEqual(average, 2.0 / 3, accuracy: 0.001)
        XCTAssertNil(Recency.average([], now: day(0)))
    }

    func testTheTimeIsSpentOnTheBestSet() {
        func option(_ index: Int, _ minutes: Int, _ value: Double, _ group: String) -> Budget.Option { .init(index: index, minutes: minutes, value: value, group: group) }
        // The best single step would leave ten minutes empty.
        let options = [option(0, 15, 16, "grammar"), option(1, 14, 13, "produce"), option(2, 11, 12, "contrast"), option(3, 25, 20, "writing")]
        XCTAssertEqual(Set(Budget.best(options, minutes: 25, limit: 3)), [1, 2])
        XCTAssertEqual(Budget.best(options, minutes: 25, limit: 1), [3])
        XCTAssertEqual(Budget.best([option(0, 5, 3, "a"), option(1, 6, 4, "a")], minutes: 20, limit: 3), [1], "one of each kind")
        XCTAssertTrue(Budget.best(options, minutes: 5, limit: 3).isEmpty)
        // Against every combination there is.
        var generator = SeededGenerator(seed: 11)
        for _ in 0..<40 {
            let list = (0..<7).map { option($0, Int.random(in: 4...16, using: &generator), Double.random(in: 1...20, using: &generator), "g\($0 % 5)") }
            var most = 0.0
            for mask in 0..<(1 << list.count) {
                let set = list.indices.filter { mask & (1 << $0) != 0 }.map { list[$0] }
                if set.count <= 3, Set(set.map(\.group)).count == set.count, set.reduce(0, { $0 + $1.minutes }) <= 28 { most = max(most, set.reduce(0) { $0 + $1.value }) }
            }
            XCTAssertEqual(Budget.best(list, minutes: 28, limit: 3).reduce(0) { $0 + list[$1].value }, most, accuracy: 0.0001)
        }
    }

    // MARK: - The day changes with the learner

    private func item(_ id: String, _ kind: StudyItem.Kind, _ skill: AdvancedSkillDomain, _ minutes: Int = 10, level: String = "A2") -> StudyItem {
        StudyItem(id: id, kind: kind, skill: skill, level: level, title: id, titleAr: id, minutes: minutes)
    }

    private func input(_ minutes: Int) -> DayPlanner.Input {
        let kinds: [(StudyItem.Kind, AdvancedSkillDomain, Int)] = [
            (.episode, .listening, 9), (.article, .reading, 9), (.mission, .speaking, 12), (.talk, .speaking, 4), (.writing, .writing, 15), (.produce, .writing, 14),
            (.grammar, .grammar, 15), (.contrast, .grammar, 7), (.words, .vocabulary, 6)]
        var input = DayPlanner.Input(minutes: minutes, level: .a2, progress: UserProgressSnapshot(), dueWords: 30,
                                     library: kinds.flatMap { kind, skill, length in (0..<6).map { item("\(kind.rawValue)-\($0)", kind, skill, length) } })
        input.lessons = (1...5).map { item("lesson-\($0)", .lesson, .grammar, 12) }
        input.now = day(0)
        return input
    }

    func testChecksRootsAndSurprisesFindTheirPlace() {
        for minutes in [30, 45, 60, 90, 120, 240] {
            var value = input(minutes)
            value.checks = [item("g-a1-05", .check, .grammar, 4)]
            XCTAssertTrue(DayPlanner.plan(value).steps.contains { $0.item.kind == .check }, "\(minutes): old knowledge is asked about on ordinary days too")
            value.root = DayStep(item: item("g-a1-01", .probe, .grammar, 4), reason: StepReason(kind: .probe, detail: "past"), block: 0)
            value.surprise = DayStep(item: item("surprise", .surprise, .vocabulary, 4), reason: StepReason(kind: .surprise), block: 0)
            let (steps, breaks) = DayPlanner.plan(value), names = steps.map(\.item.kind.rawValue)
            XCTAssertTrue(names.contains("probe"), "\(minutes): \(names)")
            XCTAssertEqual(steps[1].item.kind, .surprise)
            XCTAssertLessThanOrEqual(steps.reduce(0) { $0 + $1.item.minutes } + breaks.reduce(0, +), minutes + max(9, minutes / 6), "\(minutes): \(names)")
            XCTAssertTrue(steps.allSatisfy { !$0.reason.text.isEmpty && !$0.reason.text.contains("%@") })
            value.root = DayStep(item: item("g-a1-01", .grammar, .grammar, 15), reason: StepReason(kind: .root), block: 0)
            XCTAssertTrue(DayPlanner.plan(value).steps.contains { $0.reason.kind == .root }, "\(minutes)")
        }
    }

    func testAHardDayBecomesLighterInTheMiddle() throws {
        XCTAssertTrue(DayPlanStore.isStruggling([0.4, 0.5]))
        XCTAssertTrue(DayPlanStore.isStruggling([0.55, 0.6, 0.5]))
        XCTAssertFalse(DayPlanStore.isStruggling([0.4]))
        XCTAssertFalse(DayPlanStore.isStruggling([0.9, 0.3, 0.3]))
        var value = input(90)
        let made = DayPlanner.plan(value)
        var plan = DayPlan(day: "2026-09-21", kind: .study, goal: 90, level: "A2", steps: made.steps, breaks: made.breaks)
        plan.done = [plan.steps[0].id, plan.steps[1].id]
        value.openMistakes = 3
        let lighter = try XCTUnwrap(DayPlanner.eased(plan, value))
        XCTAssertLessThan(lighter.minutesLeft, plan.minutesLeft)
        XCTAssertEqual(lighter.done, plan.done)
        XCTAssertNotNil(lighter.next)
        XCTAssertEqual(lighter.eased, true)
        XCTAssertEqual(try JSONDecoder().decode(DayPlan.self, from: JSONEncoder().encode(lighter)), lighter)
        // Nothing heavy is left.
        plan.done = Set(plan.steps.filter { [.grammar, .writing, .produce, .contrast, .mission, .words].contains($0.item.kind) }.map(\.id))
        XCTAssertNil(DayPlanner.eased(plan, value))
    }

    func testTheAppLearnsTheLearnersOwnSpeedAndWhatTheyPutAway() {
        var memory = PlanMemory()
        let article = item("a", .article, .reading, 10)
        XCTAssertEqual(memory.paced(article).minutes, 10)
        for _ in 0..<8 { memory.timed(.article, planned: 10, actual: 15) }
        XCTAssertGreaterThanOrEqual(memory.paced(article).minutes, 14)
        memory.timed(.grammar, planned: 10, actual: 90)
        XCTAssertNil(memory.pace?["grammar"], "a screen left open says nothing")
        let now = Date.now, keys = [6.0, 4, 1].map { DayPlanStore.dayKey(now.addingTimeInterval(-$0 * 86_400)) }
        memory.refuse(.episode, on: keys[0])
        XCTAssertTrue(memory.tiredOf(now).later.isEmpty)
        memory.refuse(.episode, on: keys[1])
        XCTAssertEqual(memory.tiredOf(now).later, ["episode"])
        XCTAssertTrue(memory.tiredOf(now).resting.isEmpty)
        memory.refuse(.episode, on: keys[2])
        XCTAssertEqual(memory.tiredOf(now).resting, ["episode"])
        XCTAssertTrue(memory.tiredOf(now.addingTimeInterval(20 * 86_400)).later.isEmpty, "and it comes back")
        XCTAssertEqual(PlanMemory().merged(with: memory).refused?["episode"]?.count, 3)
    }

    func testDaysGrowBackAfterALongAbsence() {
        func memory(_ gap: Double, after: Int) -> (PlanMemory, Date) {
            var memory = PlanMemory()
            func add(_ offset: Double, _ kind: DayPlan.Kind) { memory.record(.init(day: DayPlanStore.dayKey(day(offset)), kind: kind, steps: 3, done: 3)) }
            add(0, .study)
            add(gap, .comeback)
            for number in 0..<after { add(gap + 1 + Double(number), .study) }
            return (memory, day(gap + 1 + Double(after)))
        }
        for (after, expected) in [(0, 0.75), (1, 0.9), (2, 1.0)] {
            let (value, now) = memory(20, after: after)
            XCTAssertEqual(value.share(on: now), expected)
        }
        let (short, now) = memory(4, after: 0)
        XCTAssertEqual(short.share(on: now), 1)
    }

    func testEachSkillIsPractisedAtItsOwnLevel() {
        var progress = UserProgressSnapshot()
        var entry = PlacementResult(recommendedLevel: .b1, ability: 3, confidence: 0.8, responses: [],
                                    skills: [PlacementSkillResult(skill: .reading, score: 0.9, answered: 6, level: .b2), PlacementSkillResult(skill: .listening, score: 0.4, answered: 6, level: .a1)], completedAt: day(-10))
        entry.speaking = PlacementProductiveResult(level: .a2, score: 0.5, feedbackAr: "")
        progress.placementHistory = [PlacementHistoryEntry(result: entry)]
        let levels = SkillLevels.map(progress, level: .b1, now: day(0))
        XCTAssertEqual(levels[.reading], .b2)
        XCTAssertEqual(levels[.listening], .a2, "never more than one level away")
        XCTAssertEqual(levels[.speaking], .a2)
        XCTAssertNil(levels[.writing])
        XCTAssertNil(ProvenLevel.of(progress)?.skills[.writing], "not tested is not proved")
        for number in 0..<6 {
            progress.practiceSessions.append(PracticeSessionRecord(id: "\(number)", domain: .writing, sourceID: "x", titleAr: "", level: .b1, score: 0.95, minutes: 5, createdAt: day(-1), details: []))
        }
        XCTAssertEqual(SkillLevels.map(progress, level: .b1, now: day(0))[.writing], .b2)
        var value = StudyPlanEngine.Input(level: .b1, progress: progress, now: day(0))
        value.levels = levels
        let open = ["A2", "B1", "B2"].map { item("r-" + $0, .article, .reading, level: $0) }
        XCTAssertEqual(StudyPlanEngine.best(open, input: value, kinds: [:])?.id, "r-B2")
    }

    // MARK: - Levels, tests and the road

    func testTwoTestsThatSaidNotYetAreNotAMasteredLevel() throws {
        let a1 = try XCTUnwrap(BundledContentLoader().loadCatalog().levels.first { $0.level == .a1 })
        var progress = UserProgressSnapshot()
        for lesson in a1.units.flatMap(\.lessons) { progress.lessons[lesson.id] = LessonProgress(lessonID: lesson.id, completedAt: day(0), bestScore: 0.8, attempts: 1, earnedPoints: 1) }
        func test(_ ability: Double, _ offset: Double) -> PlacementHistoryEntry {
            PlacementHistoryEntry(result: PlacementResult(recommendedLevel: .a1, ability: ability, confidence: 0.8, responses: [], skills: [], completedAt: day(offset)))
        }
        progress.placementHistory = [test(0.7, 2), test(0.8, 17)]
        let place = Journey.place(level: a1, progress: progress, now: day(18))
        XCTAssertEqual(place.move, .a2)
        XCTAssertFalse(place.isProven)
        progress.placementHistory = [test(1.3, 2)]
        XCTAssertTrue(Journey.place(level: a1, progress: progress, now: day(18)).isProven)
    }

    func testTheSameQuestionsAreNotAskedInTheNextTest() {
        func run(_ seen: Set<String>, seed: UInt64) -> [String] {
            var engine = AdaptivePlacementEngine(questions: PlacementQuestionBank.all, startingLevel: .a2, seed: seed, seen: seen)
            var ids: [String] = []
            while !engine.shouldFinish, let question = engine.nextQuestion() {
                ids.append(question.id)
                engine.submit(question: question, selectedAnswer: ids.count % 3 == 0 ? "" : question.answer)
            }
            return ids
        }
        let first = run([], seed: 7), second = run(Set(first), seed: 8)
        XCTAssertGreaterThanOrEqual(second.count, 12)
        XCTAssertLessThanOrEqual(Set(first).intersection(second).count, 2)
    }

    func testTheRoadAheadFollowsTheLearnersPace() throws {
        let a2 = try XCTUnwrap(BundledContentLoader().loadCatalog().levels.first { $0.level == .a2 }), path = a2.units.flatMap(\.lessons)
        let week = StudyWeek(days: [1, 2, 3, 4, 5], review: 7)
        let new = RoadAhead.make(course: a2, progress: UserProgressSnapshot(), cards: [], rules: [], week: week, minutes: 45, now: day(0))
        XCTAssertFalse(new.isMeasured)
        XCTAssertEqual(new.lessonsPerWeek, 5)
        XCTAssertTrue(new.stops.contains { if case .levelTest = $0.kind { return true } else { return false } }, "sixty lessons at five a week are twelve weeks")
        var progress = UserProgressSnapshot()
        for (index, lesson) in path.prefix(8).enumerated() { progress.lessons[lesson.id] = LessonProgress(lessonID: lesson.id, completedAt: day(-27 + Double(index) * 3), bestScore: 0.8, attempts: 1, earnedPoints: 1) }
        let slow = RoadAhead.make(course: a2, progress: progress, cards: [], rules: [], week: week, minutes: 45, now: day(0))
        XCTAssertTrue(slow.isMeasured)
        XCTAssertEqual(slow.lessonsPerWeek, 2, accuracy: 0.2)
        XCTAssertFalse(slow.stops.contains { if case .levelTest = $0.kind { return true } else { return false } })
        XCTAssertEqual(slow.stops.map(\.span.rawValue), slow.stops.map(\.span.rawValue).sorted())
        XCTAssertEqual(Set(slow.stops.map(\.id)).count, slow.stops.count)
        XCTAssertTrue(slow.stops.allSatisfy { !$0.text.isEmpty && !$0.text.contains("%@") })
    }

    func testSurprisesAskOnlyOldThings() async {
        let lessons = await LibraryStore.shared.grammar()
        var cards = (0..<12).map { index -> ReviewCard in
            var card = ReviewCard(word: word("word" + String(UnicodeScalar(UInt8(97 + index)))), repetitions: 4, lastReviewedAt: day(-20))
            card.stabilityDays = 30
            return card
        }
        XCTAssertTrue(Surprise.isDue(cards: cards, lessons: lessons, states: [:], now: day(0)))
        let states = [Surprise.resultID: KnowledgeState(itemID: "x", successes: 1, lastReviewedAt: day(-2))]
        XCTAssertFalse(Surprise.isDue(cards: cards, lessons: lessons, states: states, now: day(0)))
        XCTAssertTrue(Surprise.isDue(cards: cards, lessons: lessons, states: states, now: day(15)))
        let asks = Surprise.asks(cards: cards, lessons: lessons, states: [:], now: day(0))
        XCTAssertEqual(asks.count, 7)
        XCTAssertTrue(asks.allSatisfy { $0.card != nil && !$0.task.answers.isEmpty })
        XCTAssertEqual(asks, Surprise.asks(cards: cards, lessons: lessons, states: [:], now: day(0)), "the same questions if the screen is opened again")
        for index in cards.indices { cards[index].stabilityDays = 3 }
        XCTAssertFalse(Surprise.isDue(cards: cards, lessons: lessons, states: [:], now: day(0)))
    }

    func testOnlyWhatCameBackLaterCountsAsProof() {
        var card = ReviewCard(word: word("calm"), repetitions: 3, lastReviewedAt: day(-1))
        card.recalls = (0..<8).map { Recall(at: day(-Double($0)), days: 7, right: $0 != 0) } + [Recall(at: day(0), days: 70, right: true)]
        let proof = Proof.make(cards: [card], progress: UserProgressSnapshot(), mistakes: [], now: day(0))
        XCTAssertEqual(proof.kept[0].percent, 88)
        XCTAssertTrue(proof.kept[0].isEnough)
        XCTAssertFalse(proof.kept[2].isEnough, "one answer is no percentage")
        XCTAssertEqual(proof.produced, 0)
        XCTAssertEqual(proof.recognised, 1)
    }

    // MARK: - A year

    private struct Learner {
        let name: String
        let minutes: Int
        let week: Set<Int>
        let start: CEFRLevel
        /// How often each skill goes right.
        let skill: [AdvancedSkillDomain: Double]
        var other = 0.8
        var away: Range<Int> = 0..<0
    }

    private struct Year {
        var kinds: [StudyItem.Kind: Int] = [:]
        var reasons: [StepReason.Kind: Int] = [:]
        var levels: [CEFRLevel] = []
        var lessons = 0
        /// The day on which the first level was left behind.
        var left: Int?
        var progress = UserProgressSnapshot()
        /// Minutes of each skill in every four weeks.
        var share: [[AdvancedSkillDomain: Int]] = []
        var problems: [String] = []
        /// The longest that each rule had to wait for a place.
        var waited: [DayRule: Int] = [:]
    }

    /// Three hundred and sixty-five days with the app's real content and its real rules, and a learner who is right only as often as their skill allows.
    @MainActor
    private func year(_ learner: Learner, days: Int = 365, oneLevel: Bool = false) async throws -> Year {
        let catalog = try BundledContentLoader().loadCatalog(), rules = await LibraryStore.shared.grammar()
        var result = Year(), memory = PlanMemory(), level = learner.start, generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed(learner.name)), mistakes: [LearningMistake] = []
        let week = StudyWeek(days: learner.week, review: StudyWeek.standardReview(learner.week))
        result.levels = [level]
        for number in 0..<days where !learner.away.contains(number) {
            let now = day(Double(number))
            var progress = result.progress
            let done = progress.lessons.values.filter { $0.completedAt != nil }.count
            let kind = DayPlanStore.kind(on: now, week: week, memory: memory, hasBasics: done >= 3)
            guard kind != .rest else { continue }
            let place = Journey.place(level: catalog.levels.first { $0.level == level }, progress: progress, moved: Set(memory.moved ?? []), canCall: true, now: now)
            if let next = place.move {
                if result.left == nil { result.left = number }
                if oneLevel { break }
                memory.move(from: level.rawValue)
                if next != level { level = next; result.levels.append(next) }
            }
            let share = kind == .comeback ? 0.5 : (kind == .study ? memory.share(on: now) : 1), minutes = share < 1 ? max(10, Int(Double(learner.minutes) * share)) : learner.minutes
            var input = DayPlanner.Input(minutes: minutes, level: level, kind: kind == .review ? .review : .study, progress: progress, dueWords: min(60, done * 3))
            input.now = now
            input.canCall = true
            input.load = memory.load
            input.openMistakes = min(9, mistakes.count)
            input.targets = LearningTargets.active(mistakes: mistakes, sessions: progress.practiceSessions, now: now)
            input.lessons = DayPlanStore.nextLessons(catalog, progress, level: level, limit: input.load < 0 ? 1 : 5, places: [:])
            input.checks = await StudyPlanEngine.checks(progress: progress, catalog: catalog, now: now)
            input.library = await StudyPlanEngine.library(progress: progress, cards: [], level: level, now: now)
            input.levels = SkillLevels.map(progress, level: level, now: now)
            input.yesterday = Set(memory.days.last?.activities ?? [])
            input.milestone = place.move == nil ? place.step : nil
            input.waited = memory.waited(before: DayPlanStore.dayKey(now))
            result.waited.merge(input.waited) { max($0, $1) }
            if kind == .study, let next = Diagnosis.next(for: Diagnosis.suspects(targets: input.targets, states: progress.knowledgeStates, level: level), in: progress.knowledgeStates, now: now) {
                switch next {
                case .probe(let id): input.root = rules.first { $0.id == id }.map { DayStep(item: Diagnosis.item($0, probe: true), reason: StepReason(kind: .probe), block: 0) }
                case .relearn(let id): input.root = rules.first { $0.id == id }.map { DayStep(item: Diagnosis.item($0, probe: false), reason: StepReason(kind: .root), block: 0) }
                }
            }
            let decision = DayPlanner.decide(input), steps = decision.steps, breaks = decision.breaks, total = steps.reduce(0) { $0 + $1.item.minutes } + breaks.reduce(0, +)
            if steps.isEmpty { result.problems.append("day \(number) is empty") }
            let big = steps.map(\.item.minutes).max() ?? 0
            if total > max(minutes + max(10, minutes / 5), big + 8) { result.problems.append("day \(number): \(total) minutes instead of \(minutes): \(steps.map(\.item.kind.rawValue))") }
            if Set(steps.map(\.id)).count != steps.count { result.problems.append("day \(number): the same step twice") }
            if steps.contains(where: { $0.reason.text.isEmpty }) { result.problems.append("day \(number): a step without a reason") }

            var scores: [Double] = []
            let part = number / 28
            while result.share.count <= part { result.share.append([:]) }
            for step in steps {
                let item = step.item, chance = learner.skill[item.skill] ?? learner.other
                let score = min(1, max(0, chance + Double.random(in: -0.25...0.25, using: &generator)))
                result.kinds[item.kind, default: 0] += 1
                result.reasons[step.reason.kind, default: 0] += 1
                if item.kind != .lesson { result.share[part][item.skill, default: 0] += item.minutes }
                switch item.kind {
                case .review, .say, .recall, .tutor, .talk: progress.knowledgeStates[item.resultID] = MasteryEngine.updatedState(current: progress.knowledgeStates[item.resultID], itemID: item.id, score: 0.7, now: now); continue
                case .lesson:
                    // Half today, half next time: counted as done on the second day.
                    if item.part == nil || Bool.random(using: &generator) {
                        progress.lessons[item.id] = LessonProgress(lessonID: item.id, completedAt: now, bestScore: max(0.6, score), attempts: 1, earnedPoints: 10)
                        result.lessons += 1
                    }
                case .project:
                    if let open = Journey.projectParts.first(where: { progress.knowledgeStates[Journey.projectID(level, $0)] == nil }) {
                        progress.knowledgeStates[Journey.projectID(level, open)] = KnowledgeState(itemID: open, successes: 1, lastReviewedAt: now)
                    }
                case .levelTest:
                    let ability = Double(AdaptivePlacementEngine.index(of: level)) + (score - 0.6)
                    progress.placementHistory.append(PlacementHistoryEntry(result: PlacementResult(recommendedLevel: level, ability: ability, confidence: 0.8, responses: [], skills: [], completedAt: now)))
                case .lessonReview:
                    progress.lessonReviews[item.id] = LessonReviewEngine.updatedState(lessonID: item.id, current: progress.lessonReviews[item.id], score: score, now: now)
                default:
                    progress.knowledgeStates[item.resultID] = MasteryEngine.updatedState(current: progress.knowledgeStates[item.resultID], itemID: item.resultID, score: score, now: now)
                }
                scores.append(score)
                progress.practiceSessions.insert(PracticeSessionRecord(id: UUID().uuidString, domain: item.skill, sourceID: item.resultID, titleAr: "", level: CEFRLevel(rawValue: item.level) ?? level,
                                                                       score: score, minutes: item.minutes, createdAt: now, details: []), at: 0)
                if item.skill == .grammar, score < 0.6 {
                    mistakes.append(LearningMistake(id: UUID().uuidString, category: "", source: "", prompt: "", learnerAnswer: "Yesterday I go home", correction: "Yesterday I went home", explanationAr: "",
                                                    createdAt: now, reviewCount: 0, resolved: false))
                }
            }
            progress.practiceSessions = Array(progress.practiceSessions.prefix(1_000))
            result.progress = progress
            memory.record(.init(day: DayPlanStore.dayKey(now), kind: kind, steps: steps.count, done: steps.count, feedback: nil, score: scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count),
                                activities: Array(Set(steps.map(\.item.kind.rawValue))).sorted(), passedOver: decision.passedOver.map(\.rawValue)))
        }
        for (rule, days) in result.waited where days > 30 { result.problems.append("\(rule.rawValue) waited \(days) study days") }
        return result
    }

    @MainActor
    func testAYearForAStrongLearnerWithAnHourADay() async throws {
        let result = try await year(Learner(name: "strong", minutes: 60, week: [1, 2, 3, 4, 5], start: .a1, skill: [:], other: 0.88))
        XCTAssertEqual(result.problems, [])
        XCTAssertGreaterThanOrEqual(result.levels.count, 3, "\(result.levels.map(\.rawValue)), \(result.lessons) lessons")
        XCTAssertGreaterThan(result.reasons[.recheck] ?? 0, 10, "old rules are asked about for the whole year")
        XCTAssertGreaterThan(result.reasons[.check] ?? 0, 15, "and new ones get their second check")
        XCTAssertGreaterThan(result.kinds[.lessonReview] ?? 0, 15, "without pushing out the lessons")
        XCTAssertGreaterThanOrEqual(result.kinds[.levelTest] ?? 0, 2)
        // Nothing starves: every skill has its share in every four weeks.
        for (index, share) in result.share.dropLast().enumerated() {
            let total = Double(max(1, share.values.reduce(0, +)))
            for skill in [AdvancedSkillDomain.listening, .speaking, .reading, .writing, .grammar] {
                XCTAssertGreaterThan(Double(share[skill] ?? 0) / total, 0.02, "\(skill.rawValue) in part \(index): \(share)")
            }
        }
        let kept = result.progress.knowledgeStates.keys.filter { $0.hasPrefix("library:g-") && KnowledgeGrade.of($0, in: result.progress.knowledgeStates, now: day(365)) >= .applied }.count
        XCTAssertGreaterThan(kept, 5)
    }

    @MainActor
    func testAYearForABusyLearnerWhoIsWeakInGrammarAndGoesAway() async throws {
        let result = try await year(Learner(name: "busy", minutes: 30, week: [1, 3, 5, 7], start: .a2, skill: [.grammar: 0.52, .speaking: 0.6], other: 0.78, away: 120..<150))
        XCTAssertEqual(result.problems, [])
        XCTAssertGreaterThan(result.lessons, 60, "nobody is held back for ever")
        XCTAssertGreaterThan(result.kinds[.probe] ?? 0, 0, "the rule under the mistake is looked at")
        XCTAssertGreaterThan((result.kinds[.check] ?? 0) + (result.kinds[.lessonReview] ?? 0), 10)
    }

    @MainActor
    func testHalfAYearOfTenMinutesFromTheVeryBeginning() async throws {
        let result = try await year(Learner(name: "beginner", minutes: 10, week: [1, 2, 3, 4, 5, 6, 7], start: .a0, skill: [:], other: 0.75), days: 180)
        XCTAssertEqual(result.problems, [])
        XCTAssertGreaterThan(result.lessons, 40)
        XCTAssertGreaterThan(result.kinds.keys.count, 8)
    }

    /// The first questions tell the learner how long a level takes at their pace. That number has to be what really happens.
    @MainActor
    func testThePromisedPaceIsTheRealOne() async throws {
        for minutes in [10, 15, 30] {
            let days = 126, result = try await year(Learner(name: "pace", minutes: minutes, week: [1, 2, 3, 4, 5], start: .a1, skill: [:], other: 0.78), days: days)
            let real = Double(result.lessons) / Double(days) * 7, promised = RoadAhead.planned(minutes: minutes, days: 5)
            print("PACE \(minutes) minutes: \(result.lessons) lessons in \(days) days, \(real) a week, promised \(promised)")
            XCTAssertGreaterThan(real / promised, 0.8, "\(minutes) minutes: \(real) lessons a week, not \(promised)")
            XCTAssertLessThan(real / promised, 1.4, "\(minutes) minutes: \(real) lessons a week, not \(promised)")
        }
    }

    /// How long each level takes at each daily time. Prints a table; the numbers in `RoadAhead.planned` come from it.
    @MainActor
    func testHowLongEachLevelTakes() async throws {
        for (level, times) in [(CEFRLevel.a1, [10, 15, 30, 45, 60, 90, 120, 240]), (.a2, [10, 15, 30, 45, 60, 90, 120, 240]), (.b2, [30, 60])] {
            for minutes in times {
                let result = try await year(Learner(name: "level", minutes: minutes, week: [1, 2, 3, 4, 5], start: level, skill: [:], other: 0.78), days: 420, oneLevel: true)
                print("LEVEL \(level.rawValue) \(minutes) minutes: \(result.left ?? -1) days, \(result.lessons) lessons")
                XCTAssertNotNil(result.left, "\(level.rawValue) never ends with \(minutes) minutes")
            }
        }
    }
}
