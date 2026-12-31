import XCTest
@testable import EnglishNova

/// 3.3: one plan a day, for every length of day, every level and every week.
final class EnglishNova33Tests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return value
    }

    /// 1 October 2026 is a Thursday.
    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.date(from: DateComponents(year: 2026, month: 10, day: 1, hour: 10))!)!
    }

    private func item(_ id: String, _ kind: StudyItem.Kind, _ skill: AdvancedSkillDomain, _ level: String = "A2", _ minutes: Int = 10) -> StudyItem {
        StudyItem(id: id, kind: kind, skill: skill, level: level, title: id, titleAr: id, minutes: minutes)
    }

    private func library() -> [StudyItem] {
        let kinds: [(StudyItem.Kind, AdvancedSkillDomain, Int)] = [
            (.episode, .listening, 9), (.situation, .listening, 7), (.part, .listening, 12), (.article, .reading, 9), (.mission, .speaking, 12), (.drill, .speaking, 8),
            (.talk, .speaking, 4), (.career, .speaking, 12), (.writing, .writing, 15), (.produce, .writing, 14), (.grammar, .grammar, 15), (.contrast, .grammar, 7),
            (.words, .vocabulary, 6), (.phrases, .vocabulary, 8)]
        return kinds.flatMap { kind, skill, minutes in
            ["A1", "A2", "B1", "B2", "C1"].flatMap { level in (0..<8).map { item("\(kind.rawValue)-\(level)-\($0)", kind, skill, level, minutes) } }
        }
    }

    private func input(_ minutes: Int, _ level: CEFRLevel = .a2, kind: DayPlan.Kind = .study, due: Int = 30) -> DayPlanner.Input {
        var input = DayPlanner.Input(minutes: minutes, level: level, kind: kind, progress: UserProgressSnapshot(), dueWords: due, library: library())
        input.lessons = (1...5).map { item("lesson-\($0)", .lesson, .grammar, level.rawValue, 12) }
        input.checks = [item("g-1", .check, .grammar, level.rawValue, 4), item("lesson-0", .lessonReview, .vocabulary, level.rawValue, 5)]
        input.openMistakes = 6
        return input
    }

    // MARK: - Every length of day, at every level

    func testEveryDayFitsItsTimeAndStartsWithReviewAndEndsInSpeech() {
        for minutes in [10, 15, 30, 45, 60, 90, 120, 240] {
            for level in CEFRLevel.allCases {
                let (steps, breaks) = DayPlanner.plan(input(minutes, level))
                let name = "\(minutes) minutes, \(level.rawValue)"
                let total = steps.reduce(0) { $0 + $1.item.minutes } + breaks.reduce(0, +)
                XCTAssertLessThanOrEqual(total, minutes + max(3, minutes / 8), name)
                XCTAssertGreaterThanOrEqual(total, minutes * 8 / 10, name)
                XCTAssertEqual(Set(steps.map(\.id)).count, steps.count, name)
                XCTAssertEqual(steps.first?.item.kind, .review, name)
                XCTAssertTrue(steps.contains { $0.item.kind == .lesson }, name)
                XCTAssertTrue(steps.contains { DayPlanner.speech.contains($0.item.kind) }, name)
                XCTAssertEqual(steps.map(\.block), steps.map(\.block).sorted(), name)
                XCTAssertTrue(steps.allSatisfy { !$0.reason.text.isEmpty && !$0.reason.text.contains("%@") }, name)
            }
        }
    }

    /// The same with the app's own lessons, rules, episodes and articles, for someone who has just begun.
    @MainActor
    func testTheRealContentFillsEveryDayAtEveryLevel() async throws {
        let catalog = try BundledContentLoader().loadCatalog()
        for level in CEFRLevel.allCases {
            let library = await StudyPlanEngine.library(progress: UserProgressSnapshot(), cards: [], level: level)
            let lessons = DayPlanStore.nextLessons(catalog, UserProgressSnapshot(), level: level, limit: 5, places: [:])
            XCTAssertEqual(lessons.count, 5, level.rawValue)
            for minutes in [10, 15, 30, 45, 60, 90, 120, 240] {
                var input = DayPlanner.Input(minutes: minutes, level: level, progress: UserProgressSnapshot(), dueWords: 12, library: library.filter { $0.kind != .talk })
                input.lessons = lessons
                let (steps, breaks) = DayPlanner.plan(input)
                let name = "\(minutes) minutes, \(level.rawValue): " + steps.map { "\($0.item.kind.rawValue) \($0.item.minutes)" }.joined(separator: ", ")
                let total = steps.reduce(0) { $0 + $1.item.minutes } + breaks.reduce(0, +)
                XCTAssertLessThanOrEqual(total, minutes + max(4, minutes / 6), name)
                XCTAssertGreaterThanOrEqual(total, minutes * 3 / 4, name)
                XCTAssertTrue(steps.contains { $0.item.kind == .lesson }, name)
                XCTAssertTrue(steps.contains { DayPlanner.speech.contains($0.item.kind) }, name)
                if minutes >= 60 { XCTAssertGreaterThanOrEqual(Set(steps.map(\.item.skill)).count, 4, name) }
                print("[plan] \(name)")
            }
        }
    }

    func testTenMinutesIsReviewHalfALessonAndTwoSentences() {
        let (steps, breaks) = DayPlanner.plan(input(10))
        XCTAssertEqual(steps.map(\.item.kind), [.review, .lesson, .say])
        XCTAssertEqual(steps[1].item.part, 1)
        XCTAssertTrue(breaks.isEmpty)
    }

    func testTheOtherHalfIsFirstNextTime() {
        var input = input(10)
        input.lessons[0].part = 2
        input.lessons[0].minutes = 6
        let lesson = DayPlanner.plan(input).steps.first { $0.item.kind == .lesson }
        XCTAssertEqual(lesson?.item.part, 2)
        XCTAssertEqual(lesson?.reason.kind, .secondHalf)
    }

    func testLongDaysAreDividedWithRests() {
        XCTAssertEqual(DayPlanner.plan(input(60)).breaks, [3])
        XCTAssertEqual(DayPlanner.plan(input(120)).breaks, [10])
        let four = DayPlanner.plan(input(240))
        XCTAssertEqual(four.breaks.reduce(0, +), 40)
        XCTAssertEqual(Set(four.steps.map(\.block)), [0, 1, 2, 3])
        XCTAssertEqual(Set(four.steps.map(\.item.skill)).count, 6)
    }

    func testALearnerWithNothingToReviewStartsWithTheLesson() {
        var fresh = input(30, .a0, due: 0)
        fresh.checks = []
        fresh.openMistakes = 0
        XCTAssertEqual(DayPlanner.plan(fresh).steps.first?.item.kind, .lesson)
    }

    func testReviewDayHasNothingNew() {
        let steps = DayPlanner.plan(input(60, kind: .review)).steps
        XCTAssertFalse(steps.contains { $0.item.kind == .lesson || $0.item.kind == .grammar || $0.item.kind == .words })
        XCTAssertTrue(steps.contains { $0.item.kind == .review })
    }

    func testTheWeakestSkillGetsMostTime() {
        var progress = UserProgressSnapshot()
        let now = Date.now
        progress.practiceSessions = [AdvancedSkillDomain.listening, .speaking, .reading, .writing, .grammar, .vocabulary].map { skill in
            PracticeSessionRecord(id: UUID().uuidString, domain: skill, sourceID: "t", titleAr: "", level: .a2, score: skill == .reading ? 0.2 : 0.95, minutes: 5,
                                  createdAt: now.addingTimeInterval(-3 * 86_400), details: [])
        }
        func reading(_ progress: UserProgressSnapshot) -> Int {
            var value = input(120)
            value.progress = progress
            return DayPlanner.plan(value).steps.filter { $0.item.skill == .reading }.reduce(0) { $0 + $1.item.minutes }
        }
        XCTAssertGreaterThanOrEqual(reading(progress), reading(UserProgressSnapshot()))
    }

    func testGrammarAndWritingTakeTurns() {
        func language(after yesterday: AdvancedSkillDomain?) -> AdvancedSkillDomain? {
            var value = input(60)
            if let yesterday {
                value.yesterday = [yesterday == .grammar ? "grammar" : "produce"]
                value.progress.practiceSessions = [PracticeSessionRecord(id: "y", domain: yesterday, sourceID: "t", titleAr: "", level: .a2, score: 0.8, minutes: 15,
                                                                         createdAt: Date.now.addingTimeInterval(-86_400), details: [])]
            }
            return DayPlanner.plan(value).steps.map(\.item).first { [.grammar, .contrast, .writing, .produce].contains($0.kind) }?.skill
        }
        XCTAssertEqual(language(after: .writing), .grammar)
        XCTAssertEqual(language(after: .grammar), .writing)
    }

    // MARK: - Changing the day

    private func plan(_ minutes: Int) -> DayPlan {
        let (steps, breaks) = DayPlanner.plan(input(minutes))
        return DayPlan(day: "2026-10-01", kind: .study, goal: minutes, level: "A2", steps: steps, breaks: breaks)
    }

    func testAStepIsReplacedByAnotherOfTheSameSkill() throws {
        let plan = plan(60)
        let step = try XCTUnwrap(plan.steps.first { $0.item.isFromLibrary })
        let other = try XCTUnwrap(DayPlanner.replacement(for: step, in: plan, input(60)))
        XCTAssertEqual(other.item.skill, step.item.skill)
        XCTAssertFalse(plan.steps.map(\.id).contains(other.id))
        let lesson = try XCTUnwrap(plan.steps.first { $0.item.kind == .lesson })
        XCTAssertNil(DayPlanner.replacement(for: lesson, in: plan, input(60)))
    }

    func testAHardDayIsTenMinutesInAll() {
        var plan = plan(60)
        let whole = DayPlanner.shortened(plan, input(60))
        XCTAssertLessThanOrEqual(whole.minutes, 13)
        XCTAssertEqual(whole.kind, .short)
        plan.done = [plan.steps[0].id]
        let rest = DayPlanner.shortened(plan, input(60))
        XCTAssertTrue(rest.done.isSubset(of: Set(rest.steps.map(\.id))))
        XCTAssertLessThan(rest.minutesLeft, 12)
    }

    func testOneMoreStepIsNew() throws {
        let plan = plan(30)
        let extra = try XCTUnwrap(DayPlanner.extra(in: plan, input(30)))
        XCTAssertFalse(plan.steps.map(\.id).contains(extra.id))
    }

    func testRestComesAfterWorkInTheBlockBefore() {
        var plan = plan(120)
        let first = plan.steps.filter { $0.block == 0 }
        guard case .step(let start) = plan.place else { return XCTFail("starts with a step") }
        XCTAssertEqual(start.id, first[0].id)
        plan.done = Set(first.map(\.id))
        guard case .rest(let minutes, let block) = plan.place else { return XCTFail("then rests") }
        XCTAssertEqual(minutes, 10)
        plan.rested = [block]
        guard case .step(let next) = plan.place else { return XCTFail("then goes on") }
        XCTAssertEqual(next.block, 1)
        plan.done = Set(plan.steps.map(\.id))
        XCTAssertEqual(plan.place, .finished)
    }

    func testTheSameDayOnTwoDevices() {
        var phone = plan(60), tablet = phone
        phone.done = [phone.steps[0].id]
        tablet.done = [tablet.steps[1].id]
        tablet.updatedAt = phone.updatedAt.addingTimeInterval(60)
        XCTAssertEqual(phone.merged(with: tablet).done, [phone.steps[0].id, phone.steps[1].id])
        var other = tablet
        other.day = "2026-10-02"
        XCTAssertEqual(phone.merged(with: other), phone)
    }

    @MainActor
    func testChangingTheTimeKeepsWhatIsDone() {
        var old = plan(30)
        old.done = [old.steps[0].id]
        let joined = DayPlanStore.join(old, plan(60))
        XCTAssertEqual(joined.done, old.done)
        XCTAssertEqual(joined.steps.first?.id, old.steps[0].id)
        XCTAssertEqual(joined.goal, 60)
        XCTAssertEqual(joined.steps.filter { $0.item.kind == .review }.count, 1)
    }

    // MARK: - The week

    func testDaysOffReviewDaysAndComingBack() {
        let week = StudyWeek(days: StudyWeek.standardDays(5), review: StudyWeek.standardReview(StudyWeek.standardDays(5)))
        var memory = PlanMemory()
        memory.record(.init(day: "2026-10-01", kind: .study, steps: 4, done: 4))
        func kind(_ offset: Int) -> DayPlan.Kind { DayPlanStore.kind(on: day(offset), week: week, memory: memory, hasBasics: true, calendar: calendar) }
        XCTAssertEqual(kind(1), .rest, "Friday")
        XCTAssertEqual(kind(2), .review, "Saturday")
        XCTAssertEqual(kind(3), .study, "Sunday: the weekend was not missed")
        XCTAssertEqual(kind(6), .comeback, "Wednesday, after three study days without study")
        XCTAssertEqual(DayPlanStore.kind(on: day(2), week: week, memory: memory, hasBasics: false, calendar: calendar), .study, "Nothing to review yet")
        XCTAssertEqual(DayPlanStore.kind(on: day(1), week: week, memory: PlanMemory(), hasBasics: false, calendar: calendar), .study, "The first day is never a day off")
    }

    func testEveryNumberOfDaysMakesAWeek() {
        for count in 3...7 {
            let days = StudyWeek.standardDays(count)
            XCTAssertEqual(days.count, count)
            let review = StudyWeek.standardReview(days)
            XCTAssertEqual(review != nil, count >= 5)
        }
    }

    func testAChosenDayOffKeepsTheStreak() {
        let week = StudyWeek(days: [1, 2, 3, 4, 5], review: nil)
        let state = StreakCalculator.State(streak: 5, freezes: 0, lastStudyDate: day(0))
        let calendar = calendar
        let sunday = StreakCalculator.recordStudy(state, on: day(3), calendar: calendar) { week.isFree($0, calendar: calendar) }
        XCTAssertEqual(sunday.state.streak, 6)
        XCTAssertEqual(StreakCalculator.recordStudy(state, on: day(3), calendar: calendar).state.streak, 1)
    }

    func testRemindersRespectDaysOff() {
        let context = ReminderPlanner.Context(hour: 19, minute: 0, studiedToday: false, streak: 0, dueReviews: 0, openMistakes: 0, nextLessonTitle: nil, freeDays: [6])
        let days = ReminderPlanner.plan(context, now: day(0), calendar: calendar).map { calendar.component(.weekday, from: $0.date) }
        XCTAssertEqual(days.count, ReminderPlanner.horizonDays - 2)
        XCTAssertFalse(days.contains(6))
    }

    // MARK: - Following the learner

    func testTheLoadFollowsWhatTheLearnerSays() {
        var memory = PlanMemory()
        XCTAssertEqual(memory.load, 0)
        memory.record(.init(day: "2026-10-01", kind: .study, steps: 4, done: 4, feedback: .hard))
        XCTAssertEqual(memory.load, -1)
        memory.record(.init(day: "2026-10-02", kind: .study, steps: 4, done: 4, feedback: .easy))
        memory.record(.init(day: "2026-10-03", kind: .study, steps: 4, done: 4, feedback: .easy))
        XCTAssertEqual(memory.load, 1)
        for index in 4...9 { memory.record(.init(day: "2026-10-0\(index)", kind: .study, steps: 4, done: 4, feedback: .easy)) }
        XCTAssertEqual(memory.load, 2, "Never more than two")
    }

    func testOldWordsComeBeforeNewOnes() {
        func card(_ id: String, seen: Bool) -> ReviewCard {
            var card = ReviewCard(word: VocabularyWord(id: id, english: id, arabic: "م", example: "", exampleArabic: "", partOfSpeech: "", phonetic: nil))
            if seen { card.lastReviewedAt = .now.addingTimeInterval(-9 * 86_400); card.repetitions = 3 }
            return card
        }
        let old = (0..<6).map { card("old\($0)", seen: true) }, new = (0..<40).map { card("new\($0)", seen: false) }
        let light = ReviewLoad.pick(due: old + new, all: old + new, minutes: 5, cap: 4)
        XCTAssertEqual(light.ids.filter { $0.hasPrefix("old") }.count, 6)
        XCTAssertEqual(light.ids.filter { $0.hasPrefix("new") }.count, 4)
        let behind = (0..<60).map { card("old\($0)", seen: true) }
        XCTAssertEqual(ReviewLoad.pick(due: behind + new, all: behind + new, minutes: 5, cap: 8).newWords, 0)
    }

    private func mistake(_ wrong: String, _ right: String, daysAgo: Double) -> LearningMistake {
        LearningMistake(id: UUID().uuidString, category: "Writing", source: "s", prompt: UUID().uuidString, learnerAnswer: wrong, correction: right, explanationAr: "",
                        createdAt: .now.addingTimeInterval(-daysAgo * 86_400), reviewCount: 0, resolved: false)
    }

    func testMistakesAreNamed() {
        XCTAssertEqual(LearningTargets.compare(answer: "She work here", correction: "She works here"), .thirdPerson)
        XCTAssertEqual(LearningTargets.compare(answer: "I go to the school yesterday", correction: "I went to the school yesterday"), .past)
        XCTAssertEqual(LearningTargets.compare(answer: "I am at home in Monday", correction: "I am at home on Monday"), .prepositions)
        XCTAssertEqual(LearningTargets.compare(answer: "I saw cat", correction: "I saw a cat"), .articles)
        XCTAssertEqual(LearningTargets.compare(answer: "Where you are going", correction: "Where are you going"), .wordOrder)
        XCTAssertEqual(LearningTargets.compare(answer: "It need oil", correction: "It needs oil"), .thirdPerson, "Not a past, though it ends in -ed")
        XCTAssertEqual(LearningTargets.compare(answer: "I play yesterday", correction: "I played yesterday"), .past)
        XCTAssertNil(LearningTargets.compare(answer: "I agree", correction: "I agree"))
    }

    func testThreeTimesMakesATargetAndTwoDaysEndIt() {
        let twice = [mistake("She work here", "She works here", daysAgo: 9), mistake("He like tea", "He likes tea", daysAgo: 8)]
        XCTAssertTrue(LearningTargets.active(mistakes: twice, sessions: []).isEmpty)
        let thrice = twice + [mistake("It need water", "It needs water", daysAgo: 7)]
        XCTAssertEqual(LearningTargets.active(mistakes: thrice, sessions: []).map(\.topic), [.thirdPerson])
        func right(_ daysAgo: Double) -> PracticeSessionRecord {
            PracticeSessionRecord(id: UUID().uuidString, domain: .grammar, sourceID: TargetTopic.thirdPerson.practiceID, titleAr: "", level: .a1, score: 0.9, minutes: 5,
                                  createdAt: .now.addingTimeInterval(-daysAgo * 86_400), details: [])
        }
        XCTAssertEqual(LearningTargets.active(mistakes: thrice, sessions: [right(5)]).first?.successes, 1)
        XCTAssertTrue(LearningTargets.active(mistakes: thrice, sessions: [right(5), right(3)]).isEmpty)
    }

    func testEveryTargetPointsToRealContent() async {
        let store = LibraryStore.shared
        let known = Set(await store.grammar().map(\.id) + store.contrast().map(\.id) + store.drills().map(\.id))
        let sounds = Set(await store.sounds().map(\.id))
        let lessons = await store.grammar()
        for topic in TargetTopic.allCases {
            XCTAssertTrue(topic.content.isSubset(of: known), "\(topic.rawValue): \(topic.content.subtracting(known))")
            XCTAssertTrue(Set(topic.sounds).isSubset(of: sounds), topic.rawValue)
            if topic.hasPractice, !topic.isSound { XCTAssertGreaterThanOrEqual(LearningTargets.practice(topic, from: lessons).count, 5, topic.rawValue) }
        }
    }

    // MARK: - Rules from the server

    func testUnusableRulesAreRefused() throws {
        let defaults = UserDefaults(suiteName: "rules-\(UUID().uuidString)")!
        XCTAssertTrue(PlanRules.standard.isUsable)
        var broken = PlanRules.standard
        broken.version = 9
        broken.recipes[0].slots = []
        PlanRulesStore.save(try JSONEncoder().encode(broken), defaults: defaults)
        XCTAssertEqual(PlanRulesStore.current(defaults), .standard)
        var newer = PlanRules.standard
        newer.version = 9
        newer.doors = ["games", "unknown"]
        PlanRulesStore.save(try JSONEncoder().encode(newer), defaults: defaults)
        XCTAssertEqual(PlanRulesStore.current(defaults).version, 9)
    }

    // MARK: - A lesson in two halves

    @MainActor
    func testALessonGoesOnFromWhereItWasLeft() throws {
        let catalog = try BundledContentLoader().loadCatalog()
        let lesson = try XCTUnwrap(catalog.levels.first?.units.first?.lessons.first)
        LessonPlaces.clear(lesson.id)
        defer { LessonPlaces.clear(lesson.id) }
        let first = LessonPlayerViewModel(lesson: lesson, keepsPlace: true, stopsAtHalf: true)
        var guardrail = 0
        while first.phase == .lesson, guardrail < 200 {
            first.submit(response: first.current.answer)
            first.continueNext()
            guardrail += 1
        }
        XCTAssertEqual(first.phase, .half)
        let place = try XCTUnwrap(LessonPlaces.place(lesson.id))
        XCTAssertEqual(place.index, place.half)
        let second = LessonPlayerViewModel(lesson: lesson, place: place, keepsPlace: true)
        XCTAssertTrue(second.resumed)
        XCTAssertEqual(second.currentIndex, place.index)
        XCTAssertEqual(second.evidence, first.evidence)
        while second.phase == .lesson, guardrail < 400 {
            second.submit(response: second.current.answer)
            second.continueNext()
            guardrail += 1
        }
        XCTAssertEqual(second.phase, .result)
        XCTAssertNil(LessonPlaces.place(lesson.id), "Nothing to go back to")
    }

    // MARK: - Nothing was lost

    @MainActor
    func testEverythingIsBehindOneOfEightDoors() {
        let doors = PracticeCatalog.doors()
        XCTAssertEqual(doors.map(\.id).count, 8)
        let options = doors.flatMap(\.options).flatMap(\.all)
        XCTAssertEqual(Set(options.map(\.id)).count, options.count)
        for door in doors {
            XCTAssertLessThanOrEqual(door.options.count, PracticeCatalog.mostOptions, door.id.rawValue)
            for option in door.options { XCTAssertLessThanOrEqual(option.parts.count, PracticeCatalog.mostOptions, option.id) }
        }
        let reached = Set(options.map(\.id)).union(options.flatMap(\.covers))
        let before = ["games", "story-adventure", "daily-episode", "grammar-course", "writing-course", "produce", "articles", "situations", "missions", "sound-drills",
                      "library", "audio-lessons", "tracks", "sounds", "rhythm", "echo", "one-minute", "voice-diary", "remedial", "custom", "live-call", "voice", "tutor",
                      "shadowing", "pronunciation", "listening", "scenarios", "writing", "skills", "stories", "sentences", "explain-text", "explain", "five", "dictation",
                      "mock", "ielts6", "prep", "placement", "pathways", "grammar",
                      "letters", "braille", "top-words", "phrases", "contrast", "careers", "step-forms", "own-text"]
        for id in before { XCTAssertTrue(reached.contains(id), id) }
        // A door the server's rules don't name stays, at the end.
        var rules = PlanRules.standard
        rules.doors = ["games"]
        XCTAssertEqual(PracticeCatalog.doors(rules).first?.id, .games)
        XCTAssertEqual(PracticeCatalog.doors(rules).count, 8)
    }

    func testTheFirstWeekOpensADoorADay() {
        let defaults = UserDefaults(suiteName: "week-\(UUID().uuidString)")!
        XCTAssertNil(FirstWeek.doors(defaults), "Someone who used the app before sees everything")
        FirstWeek.begin(defaults, now: .now)
        XCTAssertEqual(FirstWeek.doors(defaults)?.count, 2)
        XCTAssertNil(FirstWeek.newDoor(defaults))
        func later(_ days: Double) -> Date { .now.addingTimeInterval(days * 86_400) }
        XCTAssertEqual(FirstWeek.doors(defaults, now: later(1))?.count, 3)
        XCTAssertNotNil(FirstWeek.newDoor(defaults, now: later(1)))
        XCTAssertEqual(FirstWeek.doors(defaults, now: later(6))?.count, 8)
        XCTAssertNil(FirstWeek.doors(defaults, now: later(7)))
        defaults.set(true, forKey: FirstWeek.allKey)
        XCTAssertNil(FirstWeek.doors(defaults))
    }

    func testQuestionCountsNeedPermission() {
        let defaults = UserDefaults(suiteName: "quality-\(UUID().uuidString)")!
        ItemStats.add("a|1", right: false, defaults: defaults)
        XCTAssertTrue(ItemStats.all(defaults).isEmpty)
        ItemStats.report("a|1", defaults: defaults)
        XCTAssertEqual(ItemStats.all(defaults)["a|1"]?.reported, 1)
        defaults.set(true, forKey: ItemStats.agreedKey)
        ItemStats.add("a|1", right: false, defaults: defaults)
        let sent = ItemStats.all(defaults)
        XCTAssertEqual(sent["a|1"]?.wrong, 1)
        ItemStats.clear(sent, defaults: defaults)
        XCTAssertTrue(ItemStats.all(defaults).isEmpty)
    }

    func testNumbersAgreeWithTheirNouns() {
        XCTAssertEqual([1, 2, 5, 12].map(ArabicCount.steps), ["خطوة واحدة", "خطوتان", "5 خطوات", "12 خطوة"])
        XCTAssertEqual([1, 2, 10, 30].map(ArabicCount.minutes), ["دقيقة واحدة", "دقيقتان", "10 دقائق", "30 دقيقة"])
    }
}
