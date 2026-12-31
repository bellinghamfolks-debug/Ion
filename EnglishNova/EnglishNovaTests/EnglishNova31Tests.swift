import XCTest
@testable import EnglishNova

/// The 3.1 courses: written answers, delayed mastery, the daily plan and the eight-week measurement.
@MainActor
final class EnglishNova31Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func task(_ kind: ProduceTask.Kind, _ given: String, _ answers: [String]) -> ProduceTask {
        ProduceTask(kind: kind, ask: "اكتب", given: given, answers: answers, why: "لأن")
    }

    // MARK: - Content

    func testEveryCourseFileDecodesAndEveryWrittenAnswerIsAccepted() async {
        let store = LibraryStore.shared
        let grammar = await store.grammar(), writing = await store.writing(), sets = await store.produceSets()
        let articles = await store.articles(), situations = await store.situations(), missions = await store.missions(), drills = await store.drills()
        XCTAssertGreaterThanOrEqual(grammar.count, 60)
        XCTAssertGreaterThanOrEqual(writing.count, 60)
        XCTAssertGreaterThanOrEqual(sets.count, 30)
        XCTAssertGreaterThanOrEqual(articles.count, 60)
        XCTAssertGreaterThanOrEqual(situations.count, 40)
        XCTAssertGreaterThanOrEqual(missions.count, 80)
        XCTAssertGreaterThanOrEqual(drills.count, 20)
        var tasks: [ProduceTask] = grammar.flatMap(\.produce)
        tasks += grammar.flatMap(\.later)
        tasks += writing.flatMap(\.produce)
        tasks += sets.flatMap(\.produce)
        XCTAssertGreaterThanOrEqual(tasks.count, 1_500)
        for item in tasks {
            for answer in item.answers { XCTAssertEqual(AnswerChecker.check(answer, for: item), .right, "\(item.ask) \(answer)") }
            if !item.given.isEmpty, item.kind != .fill { XCTAssertNotEqual(AnswerChecker.check(item.given, for: item), .right, item.given) }
        }
        for quiz in articles.flatMap(\.quiz) + situations.flatMap(\.quiz) + grammar.flatMap(\.quiz) {
            XCTAssertTrue(quiz.choices.contains(quiz.answer), quiz.q)
        }
        for mission in missions {
            XCTAssertEqual(mission.goals.count, 3, mission.id)
            XCTAssertEqual(mission.rounds, mission.rounds.sorted(by: >), mission.id)
        }
    }

    func testEveryWritingModelPassesItsOwnChecklist() async {
        for lesson in await LibraryStore.shared.writing() {
            let text = lesson.good.joined(separator: "\n\n")
            for check in lesson.checks { XCTAssertNotEqual(WritingCheck.passes(check.test, in: text), false, "\(lesson.id): \(check.test)") }
        }
    }

    // MARK: - Marking a sentence

    func testContractionsSpellingAndPunctuationDoNotMatter() {
        let item = task(.tr, "", ["She's my favorite teacher."])
        XCTAssertEqual(AnswerChecker.check("she is my favourite teacher", for: item), .right)
        XCTAssertEqual(AnswerChecker.check("She’s my favorite teacher!", for: item), .right)
        XCTAssertEqual(AnswerChecker.check("I cannot find 3 keys", for: task(.tr, "", ["I can't find three keys."])), .right)
        XCTAssertEqual(AnswerChecker.check("It is Sara car", for: task(.tr, "", ["It's Sara's car."])), .close(missing: ["sara's"], extra: ["sara"]))
    }

    func testANearMissSaysWhereAndAWrongSentenceDoesNot() {
        let item = task(.re, "She goes to school by bus.", ["She doesn't go to school by bus."])
        XCTAssertEqual(AnswerChecker.check("She goes to school by bus.", for: item), .wrong)
        XCTAssertEqual(AnswerChecker.check("Cats like warm places", for: item), .wrong)
        guard case .close(let missing, let extra) = AnswerChecker.check("She doesn't goes to school by bus", for: item) else { return XCTFail("a near miss") }
        XCTAssertEqual(missing, ["go"])
        XCTAssertEqual(extra, ["goes"])
        XCTAssertFalse(ProduceBlock.hint(.close(missing: missing, extra: extra), kind: .re).contains("go "), "The hint must not give the answer away")
    }

    func testShortFormsAndPunctuationAreMarkedWhenTheyAreTheQuestion() {
        let short = task(.re, "I am late.", ["I'm late."])
        XCTAssertNotEqual(AnswerChecker.check("I am late", for: short), .right)
        XCTAssertEqual(AnswerChecker.check("I'm late", for: short), .right)
        let marks = task(.pt, "where is ali", ["Where is Ali?"])
        XCTAssertNotEqual(AnswerChecker.check("Where is ali?", for: marks), .right)
        XCTAssertEqual(AnswerChecker.check("Where is Ali?", for: marks), .right)
    }

    func testWritingChecks() {
        let text = "I like tea because it is warm. My sister doesn’t."
        XCTAssertEqual(WritingCheck.passes("words 5-12", in: text), true)
        XCTAssertEqual(WritingCheck.passes("has so / because", in: text), true)
        XCTAssertEqual(WritingCheck.passes("has cause", in: text), false)
        XCTAssertEqual(WritingCheck.passes("none doesn't", in: text), false)
        XCTAssertEqual(WritingCheck.passes("sentences 2", in: text), true)
        XCTAssertEqual(WritingCheck.passes("capitals", in: text + " yes."), false)
        XCTAssertEqual(WritingCheck.passes("paragraphs 2", in: "One.\n\nTwo."), true)
        XCTAssertNil(WritingCheck.passes("self", in: text))
    }

    // MARK: - Mastery

    func testMasteryNeedsASecondSuccessDaysLater() {
        var states: [String: KnowledgeState] = [:]
        func record(_ id: String, _ score: Double, day: Double) {
            states[id] = MasteryEngine.updatedState(current: states[id], itemID: id, score: score, now: now.addingTimeInterval(day * 86_400))
        }
        func stage(_ day: Double) -> DelayedMastery.Stage { DelayedMastery.stage("x", in: states, now: now.addingTimeInterval(day * 86_400)) }
        XCTAssertEqual(stage(0), .new)
        record("x", 0.4, day: 0)
        XCTAssertEqual(stage(0), .learning)
        record("x", 0.9, day: 0)
        XCTAssertEqual(stage(1), .waiting(now.addingTimeInterval(3 * 86_400)))
        XCTAssertEqual(stage(3.1), .due)
        record(DelayedMastery.laterID("x"), 0.5, day: 3.1)
        XCTAssertNotEqual(stage(3.2), .due, "A failed check waits a day")
        XCTAssertEqual(stage(4.2), .due)
        record(DelayedMastery.laterID("x"), 0.8, day: 4.2)
        XCTAssertEqual(stage(5), .mastered)
    }

    // MARK: - The daily plan

    private func item(_ id: String, _ kind: StudyItem.Kind, _ skill: AdvancedSkillDomain, _ level: String = "A2", _ minutes: Int = 10) -> StudyItem {
        StudyItem(id: id, kind: kind, skill: skill, level: level, title: id, titleAr: id, minutes: minutes)
    }

    private func library() -> [StudyItem] {
        let kinds: [(StudyItem.Kind, AdvancedSkillDomain)] = [(.episode, .listening), (.mission, .speaking), (.article, .reading), (.writing, .writing), (.grammar, .grammar), (.words, .vocabulary)]
        return kinds.flatMap { kind, skill in ["A1", "A2", "B1"].flatMap { level in (0..<12).map { item("\(kind.rawValue)-\(level)-\($0)", kind, skill, level) } } }
    }

    private func session(_ domain: AdvancedSkillDomain, _ score: Double, daysAgo: Double) -> PracticeSessionRecord {
        PracticeSessionRecord(id: UUID().uuidString, domain: domain, sourceID: "t-\(domain.rawValue)", titleAr: "", level: .a2, score: score, minutes: 5,
                              createdAt: now.addingTimeInterval(-daysAgo * 86_400), details: [])
    }

    func testPlanFillsFourHoursWithoutRepeatingAndCoversEverySkill() {
        var input = StudyPlanEngine.Input(minutes: 240, level: .a2, progress: UserProgressSnapshot(), dueWords: 30, library: library(), now: now)
        input.lessons = [item("lesson-1", .lesson, .grammar), item("lesson-2", .lesson, .grammar)]
        input.checks = [item("g-1", .check, .grammar, "A2", 4)]
        let plan = StudyPlanEngine.plan(input)
        let total = plan.reduce(0) { $0 + $1.minutes }
        XCTAssertGreaterThanOrEqual(total, 237)
        XCTAssertLessThanOrEqual(total, 246)
        XCTAssertEqual(Set(plan.map(\.key)).count, plan.count)
        XCTAssertEqual(Set(plan.map(\.skill)).count, 6)
        XCTAssertEqual(Array(plan.prefix(3).map(\.kind)), [.review, .check, .lesson])
        XCTAssertTrue(plan.allSatisfy { $0.level == "A2" }, "Enough at the learner's level, so nothing from another")
    }

    func testPlanGivesTheWeakestSkillMostTime() {
        var progress = UserProgressSnapshot()
        progress.practiceSessions = [session(.listening, 0.95, daysAgo: 3), session(.speaking, 0.95, daysAgo: 3), session(.reading, 0.95, daysAgo: 3),
                                     session(.writing, 0.2, daysAgo: 3), session(.grammar, 0.95, daysAgo: 3), session(.vocabulary, 0.95, daysAgo: 3)]
        let plan = StudyPlanEngine.plan(StudyPlanEngine.Input(minutes: 120, level: .a2, progress: progress, library: library(), now: now))
        func minutes(_ skill: AdvancedSkillDomain) -> Int { plan.filter { $0.skill == skill }.reduce(0) { $0 + $1.minutes } }
        for skill in StudyPlanEngine.skills where skill != .writing { XCTAssertGreaterThan(minutes(.writing), minutes(skill), skill.rawValue) }
    }

    func testShortPlanStaysShort() {
        var input = StudyPlanEngine.Input(minutes: 10, level: .a2, progress: UserProgressSnapshot(), dueWords: 40, library: library(), now: now)
        input.lessons = [item("lesson-1", .lesson, .grammar, "A2", 8)]
        let plan = StudyPlanEngine.plan(input)
        XCTAssertLessThanOrEqual(plan.reduce(0) { $0 + $1.minutes }, 16)
        XCTAssertTrue(plan.contains { $0.kind == .lesson })
    }

    func testTheRealLibraryOffersNothingFinished() async {
        var progress = UserProgressSnapshot()
        let grammar = await LibraryStore.shared.grammar()
        let done = LibraryBookmarks.knowledgeID(grammar[0].id)
        progress.knowledgeStates[done] = MasteryEngine.updatedState(current: nil, itemID: done, score: 1, now: .now.addingTimeInterval(-5 * 86_400))
        let items = await StudyPlanEngine.library(progress: progress, cards: [], level: .a1)
        XCTAssertGreaterThan(items.count, 500)
        XCTAssertEqual(Set(items.map(\.key)).count, items.count)
        XCTAssertFalse(items.contains { $0.id == grammar[0].id })
        let checks = await StudyPlanEngine.checks(progress: progress, catalog: nil)
        XCTAssertEqual(checks.map(\.id), [grammar[0].id])
        XCTAssertFalse(items.contains { $0.kind == .foundation })
    }

    func testPlanIsKeptForTheDay() {
        let defaults = UserDefaults(suiteName: "plan-test-\(UUID().uuidString)")!
        let items = [item("a", .article, .reading)]
        StudyPlanStore.save(items, minutes: 60, level: .a2, defaults: defaults)
        XCTAssertEqual(StudyPlanStore.today(minutes: 60, level: .a2, defaults: defaults), items)
        XCTAssertNil(StudyPlanStore.today(minutes: 90, level: .a2, defaults: defaults))
        XCTAssertNil(StudyPlanStore.today(minutes: 60, level: .b1, defaults: defaults))
    }

    // MARK: - Meeting words again

    func testAReviewWordIsFoundInAnotherForm() async {
        let piece = LibraryPiece(id: "test-returning", level: "A2", title: "T", titleAr: "ت",
                                 lines: [LibraryLine(speaker: "", voice: "narrator", text: "She carried the boxes and gave up at noon.", ar: "")], quiz: [], words: [])
        func card(_ english: String) -> ReviewCard {
            ReviewCard(word: VocabularyWord(id: english, english: english, arabic: "م", example: "", exampleArabic: "", partOfSpeech: "", phonetic: nil))
        }
        let found = await LibraryStore.shared.returning([card("carry"), card("box"), card("river"), card("gave up")], in: piece)
        XCTAssertEqual(found.map(\.word.english), ["carry", "box", "gave up"])
    }

    // MARK: - Every eight weeks

    func testMeasurementIsDueAfterEightWeeksAndComparesWithTheLastOne() throws {
        var progress = UserProgressSnapshot()
        XCTAssertFalse(ProgressMeasure.isDue(progress, now: now), "Nobody is measured again before a first test")
        func entry(_ daysAgo: Double, _ level: String, _ reading: String, _ ability: Double) throws -> PlacementHistoryEntry {
            let date = now.addingTimeInterval(-daysAgo * 86_400).timeIntervalSinceReferenceDate
            return try JSONDecoder().decode(PlacementHistoryEntry.self, from: Data(#"{"date":\#(date),"level":"\#(level)","ability":\#(ability),"confidence":0.8,"skills":{"reading":"\#(reading)"}}"#.utf8))
        }
        progress.placementHistory = [try entry(120, "A2", "A2", 2)]
        XCTAssertTrue(ProgressMeasure.isDue(progress, now: now))
        progress.placementHistory.append(try entry(10, "B1", "B1", 3))
        XCTAssertFalse(ProgressMeasure.isDue(progress, now: now))
        progress.activity = [DailyActivity(date: now.addingTimeInterval(-60 * 86_400), minutes: 90, exercises: 3, points: 5), DailyActivity(date: now.addingTimeInterval(-200 * 86_400), minutes: 500, exercises: 3, points: 5)]
        let value = try XCTUnwrap(ProgressMeasure.compare(progress, cards: []))
        XCTAssertEqual(value.minutes, 90)
        XCTAssertEqual(value.skills, [.init(id: "reading", before: "A2", after: "B1")])
    }

    // MARK: - The whole app knows the courses

    func testSearchFindsEveryKindOfContent() async {
        let store = LibraryStore.shared
        let entries = await store.searchEntries()
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        XCTAssertGreaterThan(entries.count, 3000)
        for (title, id) in [(await store.grammar()[3].title, await store.grammar()[3].id), (await store.missions()[5].titleAr, await store.missions()[5].id),
                            (await store.articles()[7].title, await store.articles()[7].id), (await store.situations()[2].titleAr, await store.situations()[2].id)] {
            let found = await store.search(title)
            XCTAssertTrue(found.contains { $0.entries.contains { $0.item.id == id } }, title)
        }
        let word = await store.extraWords()[40]
        let sets = await store.search(word.w.uppercased())
        XCTAssertTrue(sets.contains { $0.kind == .words && $0.entries.contains { $0.item.title == word.w } }, word.w)
        let nothing = await store.search("zzqqxx")
        XCTAssertTrue(nothing.isEmpty)
        XCTAssertEqual(LibrarySearch.fold("إِلى المَدرسة"), LibrarySearch.fold("الي المدرسه"))
    }

    func testAMissedSentenceAcceptsEveryRightAnswer() async throws {
        let store = LibraryStore.shared
        let written = await store.writtenTasks()
        let all = await store.grammar().flatMap(\.produce)
        let task = try XCTUnwrap(all.first { $0.kind == .tr && Set($0.answers.map { AnswerChecker.plain($0) }).count > 1 })
        let mistake = LearningMistake(id: "produce|1", category: "", source: "", prompt: task.mistakePrompt, learnerAnswer: "x", correction: task.answers[0],
                                      explanationAr: "", createdAt: now, reviewCount: 0, resolved: false)
        let items = RemedialPracticeEngine.items(mistakes: [mistake], catalog: nil, written: written)
        let item = try XCTUnwrap(items.first)
        for answer in task.answers { XCTAssertTrue(item.isCorrect(answer), answer) }
        XCTAssertFalse(item.isCorrect("something else entirely"))
    }

    func testCourseProgressCountsRulesOnlyAfterTheSecondCheck() {
        func state(_ id: String, daysAgo: Double) -> KnowledgeState {
            MasteryEngine.updatedState(current: nil, itemID: id, score: 1, now: now.addingTimeInterval(-daysAgo * 86_400))
        }
        var states: [String: KnowledgeState] = [:]
        for id in ["library:a", "library:b", DelayedMastery.laterID("library:a")] { states[id] = state(id, daysAgo: 4) }
        let rules = CourseProgress.make(.grammar, ids: ["a", "b", "c"], states: states, now: now)
        XCTAssertEqual([rules.total, rules.done, rules.waiting], [3, 1, 1])
        let articles = CourseProgress.make(.article, ids: ["a", "b", "c"], states: states, now: now)
        XCTAssertEqual([articles.total, articles.done, articles.waiting], [3, 2, 0])
        XCTAssertEqual(Set(CourseBadge.all.map(\.id)).count, CourseBadge.all.count)
        XCTAssertEqual(Set(CourseBadge.all.map(\.title)).count, CourseBadge.all.count)
    }

    func testEveryBadgeCanBeEarned() async {
        let courses = await CourseProgress.all(level: nil, states: [:])
        for badge in CourseBadge.all { XCTAssertLessThanOrEqual(badge.goal, courses.first { $0.kind == badge.kind }?.total ?? 0, badge.id) }
    }

    func testTheTutorGetsTheWholeRule() async {
        for lesson in await LibraryStore.shared.grammar() {
            let text = GrammarLessonView.scenario(lesson)
            XCTAssertLessThan(text.count, 490, lesson.id)
            XCTAssertTrue(text.contains(lesson.title), lesson.id)
        }
    }

    func testGapsAreSaidAndNumbered() {
        XCTAssertFalse("The door ____ locked.".spokenGaps.contains("____"))
        XCTAssertFalse("The door ____ locked.".spokenGaps.contains("1"))
        let two = "I ____ never ____ coffee.".spokenGaps
        XCTAssertTrue(two.contains("1") && two.contains("2") && !two.contains("____"), two)
    }

    /// The learner is told what to write: a task that asks for a number of words has answers of that length.
    func testAnswersKeepTheLengthTheTaskAsksFor() async {
        let store = LibraryStore.shared
        let grammar = await store.grammar(), sets = await store.produceSets()
        for task in grammar.flatMap({ $0.produce + $0.later }) + sets.flatMap(\.produce) where task.kind == .fill {
            for (words, count) in [("بكلمة واحدة", 1), ("الكلمتين الناقصتين", 2)] where task.ask.contains(words) {
                for answer in task.answers { XCTAssertEqual(answer.split(separator: " ").count, count, "\(task.ask): \(answer)") }
            }
        }
    }
}
