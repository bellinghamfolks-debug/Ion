import XCTest
@testable import EnglishNova

/// Keeps the rules of the day few, alive and out of each other's way. Read `DayRules.swift` before changing a number here.
final class DayRuleTests: XCTestCase {
    private func day(_ offset: Int) -> Date { Date(timeIntervalSince1970: 1_790_000_000 + Double(offset) * 86_400) }

    private func item(_ id: String, _ kind: StudyItem.Kind, _ skill: AdvancedSkillDomain, _ minutes: Int, level: String = "A2") -> StudyItem {
        StudyItem(id: id, kind: kind, skill: skill, level: level, title: id, titleAr: id, minutes: minutes)
    }

    private let kinds: [(StudyItem.Kind, AdvancedSkillDomain, Int)] = [
        (.episode, .listening, 9), (.situation, .listening, 7), (.article, .reading, 9), (.story, .reading, 8), (.mission, .speaking, 12), (.drill, .speaking, 8), (.career, .speaking, 10),
        (.talk, .speaking, 4), (.writing, .writing, 15), (.produce, .writing, 14), (.grammar, .grammar, 15), (.contrast, .grammar, 7), (.words, .vocabulary, 6)]

    /// Eight weeks of a learner about whom every rule has something to say; or, when it is quiet, of one who has only lessons.
    private func weeks(_ minutes: Int, quiet: Bool = false, off: Set<DayRule> = []) -> (days: [[String]], longest: [DayRule: Int], asked: Set<DayRule>) {
        var used: [String: Int] = [:], waited: [DayRule: Int] = [:], longest: [DayRule: Int] = [:], asked = Set<DayRule>(), days: [[String]] = [], yesterday = Set<String>()
        var progress = UserProgressSnapshot()
        for number in 0..<56 {
            var input = DayPlanner.Input(minutes: minutes, level: .a2, progress: progress, dueWords: 20)
            input.now = day(number)
            input.off = off
            input.waited = waited
            input.goal = .careerEnglish
            input.yesterday = yesterday
            input.canCall = true
            input.openMistakes = 5
            input.weary = number % 14 < 7 ? ["episode", "contrast"] : []
            input.targets = [LearningTarget(topic: .past, count: 4, since: day(0), successes: 0)]
            input.lessons = (0..<5).map { index in
                var lesson = item("lesson-\(number)-\(index)", .lesson, .grammar, 12)
                if index == 0, number % 5 == 1 { lesson.part = 2; lesson.minutes = 6 }
                return lesson
            }
            var library: [StudyItem] = []
            for (kind, skill, length) in kinds {
                for level in ["A1", "A2", "B1"] {
                    for index in 0..<4 {
                        var one = item("\(kind.rawValue)-\(level)-\(index)", kind, skill, length, level: level)
                        if index == 2 { one.returning = 5 }
                        if number - (used[one.key] ?? -99) > 12 { library.append(one) }
                    }
                }
            }
            library += ["g-a2-02", "g-a2-03"].map { item($0, .grammar, .grammar, 15) }.filter { number - (used[$0.key] ?? -99) > 12 }
            input.library = library
            if quiet {
                input.targets = []
                input.openMistakes = 0
            } else {
                input.library.append(item("made-1", .made, .grammar, 8))
            }
            input.coach = CoachGuide(studiedAt: ISO8601DateFormatter().string(from: day(number)), day: "", message: "", picks: [.init(key: "story:story-A2-3", reason: "r"), .init(key: "produce:produce-A2-3", reason: "r")])
            // One of each kind of check stands in line every day.
            let done = LibraryBookmarks.knowledgeID("old")
            progress.knowledgeStates[done] = KnowledgeState(itemID: done, successes: 1, lastReviewedAt: day(-90))
            progress.knowledgeStates[DelayedMastery.laterID(done)] = KnowledgeState(itemID: done, successes: 1, lastReviewedAt: day(-60))
            for index in [1, 3] { let id = LibraryBookmarks.knowledgeID("article-A2-\(index)"); progress.knowledgeStates[id] = KnowledgeState(itemID: id, lapses: 1, lastReviewedAt: day(-9)) }
            input.progress = progress
            input.checks = quiet ? [] : [item("review-1", .lessonReview, .vocabulary, 5), item("new", .check, .grammar, 4), item("old", .check, .grammar, 4), item("unit", .unitTest, .vocabulary, 8)]
            if number % 9 == 4, !quiet { input.root = DayStep(item: item("g-a1-01", .probe, .grammar, 4), reason: StepReason(kind: .probe), block: 0) }
            if number % 10 == 6 { input.surprise = DayStep(item: item("surprise", .surprise, .vocabulary, 4), reason: StepReason(kind: .surprise), block: 0) }
            if number % 28 == 20 { input.milestone = DayStep(item: item("A2", .project, .speaking, 10), reason: StepReason(kind: .project, count: 1), block: 0) }
            let decision = DayPlanner.decide(input)
            XCTAssertEqual(Set(decision.steps.map(\.id)).count, decision.steps.count, "\(minutes), day \(number)")
            for step in decision.steps { used[step.id] = number }
            yesterday = Set(decision.steps.map(\.item.kind.rawValue))
            waited = Dictionary(uniqueKeysWithValues: decision.passedOver.map { ($0, (waited[$0] ?? 0) + 1) })
            longest.merge(waited) { max($0, $1) }
            asked.formUnion(decision.passedOver)
            days.append(decision.steps.map(\.id))
        }
        return (days, longest, asked)
    }

    /// One in, one out. If this fails because of a new rule, look first for the rule it can replace or join.
    func testTheRulesStayFew() {
        XCTAssertLessThanOrEqual(DayRule.allCases.count, DayRule.limit)
        for rule in DayRule.allCases { XCTAssertEqual(rule.power == .claim, rule.urgency.first > 0, "\(rule.rawValue): only what asks for a place has an urgency") }
        XCTAssertEqual(DayRule.allCases.map(\.power.rawValue), DayRule.allCases.map(\.power.rawValue).sorted { a, b in ["claim", "order", "size"].firstIndex(of: a)! < ["claim", "order", "size"].firstIndex(of: b)! })
    }

    /// A rule that can be switched off without anybody noticing is only weight.
    func testEveryRuleChangesSomething() {
        let lengths = [10, 45, 60, 120, 240], usual = Dictionary(uniqueKeysWithValues: lengths.map { ($0, weeks($0).days) })
        let calm = weeks(10, quiet: true).days
        for rule in DayRule.allCases {
            let isAlive = lengths.contains { weeks($0, off: [rule]).days != usual[$0] } || weeks(10, quiet: true, off: [rule]).days != calm
            XCTAssertTrue(isAlive, "\(rule.rawValue) changes nothing: remove it")
        }
    }

    /// The fault that nobody saw for two versions: one rule always first, and another never heard.
    func testNoRuleBlocksAnother() {
        for minutes in [10, 15, 30, 45, 60, 90, 120, 240] {
            for quiet in [false, true] {
                for (rule, days) in weeks(minutes, quiet: quiet).longest { XCTAssertLessThanOrEqual(days, 30, "\(minutes) minutes: \(rule.rawValue) waited \(days) days") }
            }
            if minutes == 10 { XCTAssertLessThanOrEqual(weeks(10, quiet: true).longest[.breadth] ?? 0, 12, "what it asks for has to fit the place it asks for") }
            let result = weeks(minutes)
            let lessons = result.days.filter { $0.contains { $0.hasPrefix("lesson:") } }.count
            XCTAssertGreaterThanOrEqual(lessons, 24, "\(minutes) minutes: the lessons still lead")
        }
    }

    func testTheJudgeGivesPlacesByUrgencyAndPatience() {
        func claim(_ rule: DayRule, _ id: String, _ places: Set<PlanRules.Role> = [.language]) -> DayClaim {
            DayClaim(rule: rule, step: DayStep(item: item(id, .check, .grammar, 4), reason: StepReason(kind: .check), block: 0), places: places)
        }
        let claims = [claim(.lessonReview, "a"), claim(.lessonReview, "b"), claim(.recheck, "c"), claim(.secondCheck, "d"), claim(.root, "e", [.mistakes])]
        var fresh = Judge(claims, waited: [:])
        XCTAssertEqual(fresh.next(for: .language)?.rule, .secondCheck)
        XCTAssertEqual(fresh.next(for: .language)?.rule, .lessonReview, "a tie is decided by the list")
        XCTAssertEqual(fresh.next(for: .language)?.rule, .recheck, "a second step of the same rule waits for the others")
        XCTAssertEqual(fresh.next(for: .language)?.step.item.id, "b")
        XCTAssertNil(fresh.next(for: .language))
        XCTAssertEqual(fresh.passedOver, [.root])
        var patient = Judge(claims, waited: [.recheck: 5])
        XCTAssertEqual(patient.next(for: .language)?.rule, .recheck)
        var off = Judge(claims, waited: [:], off: [.secondCheck])
        XCTAssertEqual(off.next(for: .language)?.rule, .lessonReview)
        // The order in which engines were written makes no difference.
        var turned = Judge(claims.reversed(), waited: [:])
        XCTAssertEqual(turned.next(for: .language)?.rule, .secondCheck)
        XCTAssertEqual(turned.next(for: .language)?.rule, .lessonReview)
    }

    func testWaitingIsCountedFromTheDaysThemselves() {
        var memory = PlanMemory()
        func add(_ key: String, _ passed: [DayRule], done: Int = 2) { memory.record(.init(day: key, kind: .study, steps: 3, done: done, passedOver: passed.map(\.rawValue))) }
        add("2027-01-01", [.recheck, .made])
        add("2027-01-02", [.recheck])
        add("2027-01-03", [.recheck, .made])
        add("2027-01-04", [], done: 0)
        XCTAssertEqual(memory.waited(before: "2027-01-05"), [.recheck: 3, .made: 1])
        XCTAssertEqual(memory.waited(before: "2027-01-02"), [.recheck: 1, .made: 1])
        XCTAssertTrue(PlanMemory().waited(before: "2027-01-02").isEmpty)
    }

    // MARK: - The record of the day

    func testTheRecordExplainsTheDayWithoutSayingWhatTheLearnerWrote() throws {
        let now = Date.now, key = DayPlanStore.dayKey(now)
        var input = DayPlanner.Input(minutes: 60, level: .a2, progress: UserProgressSnapshot(), dueWords: 12, library: kinds.flatMap { kind, skill, length in (0..<4).map { item("\(kind.rawValue)-\($0)", kind, skill, length) } })
        input.lessons = [item("lesson-1", .lesson, .grammar, 12)]
        input.checks = [item("g-a1-05", .check, .grammar, 4)]
        let decision = DayPlanner.decide(input)
        XCTAssertEqual(decision.steps.first { $0.item.kind == .lesson }?.rule, "lesson")
        XCTAssertEqual(decision.steps.first { $0.item.kind == .check }?.rule, "secondCheck")
        XCTAssertNil(decision.steps.first { $0.item.kind == .episode || $0.item.kind == .article }?.rule, "chosen from the library")
        var plan = DayPlan(day: key, kind: .study, goal: 60, level: "A2", steps: decision.steps)
        let check = try XCTUnwrap(plan.steps.first { $0.item.kind == .check })
        plan.done = [check.id]
        plan.skipped = [try XCTUnwrap(plan.steps.last).id]
        plan.rejected = ["episode:gone"]
        plan.took = [check.id: 6.5]
        plan.feedback = .hard
        plan.passedOver = ["unitTest"]
        var progress = UserProgressSnapshot()
        progress.practiceSessions = [PracticeSessionRecord(id: "1", domain: .grammar, sourceID: check.item.resultID, titleAr: "سر", level: .a2, score: 0.876, minutes: 4, createdAt: now, details: ["a private sentence"])]
        let record = DayJournal.make(plan, progress: progress, cards: [], minutes: 31, version: "3.6.0 (79)")
        let step = try XCTUnwrap(record.steps.first { $0.key == check.id })
        XCTAssertEqual(step, DayJournal.Step(key: check.id, skill: "grammar", reason: step.reason, rule: "secondCheck", minutes: 4, took: 6.5, state: .done, score: 0.88))
        XCTAssertEqual(record.steps.filter { $0.state == .skipped }.count, 1)
        XCTAssertEqual(record.steps.last, DayJournal.Step(key: "episode:gone", state: .changed))
        XCTAssertEqual(record.feedback, "hard")
        XCTAssertNotNil(record.beliefs["g-a1-05"])
        XCTAssertEqual(record.kept.count, 3)
        let text = String(decoding: try JSONEncoder().encode(record), as: UTF8.self)
        XCTAssertFalse(text.contains("private"))
        XCTAssertFalse(text.contains("سر"))
        XCTAssertLessThan(text.utf8.count, 12_000)
    }

    func testDaysWaitForTheInternetAndAreSentOnceEach() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "journal-\(UUID().uuidString)"))
        func write(_ day: String, _ feedback: DayFeedback? = nil) {
            var plan = DayPlan(day: day, kind: .study, goal: 30, level: "A1", steps: [DayStep(item: item("x", .lesson, .grammar, 12), reason: StepReason(kind: .nextLesson), block: 0)])
            plan.feedback = feedback
            DayJournal.write(plan, progress: UserProgressSnapshot(), cards: [], minutes: 0, defaults: defaults)
        }
        for number in 1...40 { write(String(format: "2027-%02d-%02d", number > 28 ? 2 : 1, number > 28 ? number - 28 : number)) }
        XCTAssertEqual(DayJournal.all(defaults).count, 31, "a month without the internet is kept, and no more")
        let waiting = DayJournal.waiting(defaults)
        XCTAssertEqual(waiting.count, 31)
        DayJournal.sent(waiting, defaults)
        XCTAssertTrue(DayJournal.waiting(defaults).isEmpty)
        write("2027-02-12", .easy)
        XCTAssertEqual(Array(DayJournal.waiting(defaults).keys), ["2027-02-12"], "a day that changed goes again")
        DayJournal.forget(defaults)
        XCTAssertTrue(DayJournal.all(defaults).isEmpty)
    }
}
