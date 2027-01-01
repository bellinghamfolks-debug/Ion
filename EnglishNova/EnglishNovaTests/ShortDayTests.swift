import XCTest
@testable import EnglishNova

/// Ten minutes a day: complete in themselves, honest about where they lead, and never the end for somebody who has more time.
final class ShortDayTests: XCTestCase {
    private func lesson(_ id: String = "lesson", part: Int? = nil, minutes: Int = 11) -> StudyItem {
        StudyItem(id: id, kind: .lesson, skill: .grammar, level: "A1", title: id, titleAr: id, minutes: minutes, part: part)
    }

    private func plan(_ items: [StudyItem], goal: Int = 10, kind: DayPlan.Kind = .study, done: Bool = true) -> DayPlan {
        var plan = DayPlan(day: "2027-01-10", kind: kind, goal: goal, level: "A1", steps: items.map { DayStep(item: $0, reason: StepReason(kind: .daily), block: 0) })
        if done { plan.done = Set(plan.steps.map(\.id)) }
        return plan
    }

    private let say = StudyItem(id: "say", kind: .say, skill: .speaking, level: "A1", title: "say", titleAr: "say", minutes: 2)

    func testTheRestOfTheLessonIsOfferedAfterTheDayAndNotBefore() throws {
        let half = lesson(part: 1, minutes: 6), rest = lesson(part: 2, minutes: 5)
        let step = try XCTUnwrap(DayPlanner.onward(in: plan([half, say]), next: rest))
        XCTAssertEqual(step.item, rest)
        XCTAssertEqual(step.reason.kind, .secondHalf)
        XCTAssertNil(step.rule, "the learner chose it, no rule did")
        XCTAssertNil(DayPlanner.onward(in: plan([half, say], done: false), next: rest), "the day comes first")
        var more = plan([half, say])
        more.steps.append(step)
        more.skipped = [step.id]
        XCTAssertNil(DayPlanner.onward(in: more, next: rest), "put away once is enough for today")
    }

    func testADayWithoutALessonCanStillBeginOne() {
        let check = StudyItem(id: "g-a1-05", kind: .check, skill: .grammar, level: "A1", title: "c", titleAr: "c", minutes: 4)
        XCTAssertEqual(DayPlanner.onward(in: plan([check, say]), next: lesson())?.item.part, 1, "half of it on a ten-minute day")
        XCTAssertNil(DayPlanner.onward(in: plan([check, say], goal: 30), next: lesson())?.item.part)
        XCTAssertNotNil(DayPlanner.onward(in: plan([check, say], goal: 30), next: lesson()))
        XCTAssertNil(DayPlanner.onward(in: plan([lesson("first"), say]), next: lesson("second")), "one lesson a day is a whole day")
        XCTAssertNil(DayPlanner.onward(in: plan([check, say]), next: nil), "the level has no more lessons")
    }

    func testNobodyIsPushedOnAHardOrALightDay() {
        let rest = lesson(part: 2, minutes: 5)
        for kind in [DayPlan.Kind.review, .short, .rest] { XCTAssertNil(DayPlanner.onward(in: plan([say], kind: kind), next: rest), kind.rawValue) }
        var hard = plan([say])
        hard.feedback = .hard
        XCTAssertNil(DayPlanner.onward(in: hard, next: rest))
    }

    private func memory(_ extras: [Int?], feedback: DayFeedback? = nil) -> PlanMemory {
        var memory = PlanMemory()
        for (index, extra) in extras.enumerated() {
            memory.record(.init(day: String(format: "2027-01-%02d", index + 1), kind: .study, steps: 3, done: 3, feedback: index == extras.count - 1 ? feedback : nil, extra: extra))
        }
        return memory
    }

    func testALongerDayIsSuggestedOnlyToWhoeverKeepsGoingOn() {
        XCTAssertEqual(memory([5, 5, 6]).longerDay(than: 10, today: "2027-01-03", asked: nil), 15)
        XCTAssertEqual(memory([nil, 5, 5, 6]).longerDay(than: 30, today: "2027-01-04", asked: nil), 45)
        XCTAssertNil(memory([5, 5]).longerDay(than: 10, today: "2027-01-02", asked: nil), "two days are not a habit")
        XCTAssertNil(memory([5, nil, 6]).longerDay(than: 10, today: "2027-01-03", asked: nil))
        XCTAssertNil(memory([5, 5, 6]).longerDay(than: 60, today: "2027-01-03", asked: nil), "an hour is enough")
        XCTAssertNil(memory([5, 5, 6], feedback: .hard).longerDay(than: 10, today: "2027-01-03", asked: nil))
        XCTAssertNil(memory([5, 5, 6]).longerDay(than: 10, today: "2027-01-04", asked: nil), "asked at the end of such a day, not on another")
        let long = memory(Array(repeating: 5, count: 20))
        XCTAssertNil(long.longerDay(than: 10, today: "2027-01-16", asked: "2027-01-03"), "not twice in two weeks")
        XCTAssertEqual(long.longerDay(than: 10, today: "2027-01-20", asked: "2027-01-03"), 15)
    }

    func testWhatWasAddedSurvivesAnotherDevice() {
        var mine = plan([say, lesson(part: 2)]), other = plan([say, lesson(part: 2)])
        mine.added = ["lesson:lesson#2", "gone"]
        other.updatedAt = mine.updatedAt.addingTimeInterval(5)
        XCTAssertEqual(mine.merged(with: other).added, ["lesson:lesson#2"])
        XCTAssertNil(other.merged(with: plan([say])).added)
    }

    func testTheTimeOfALevelIsSaidHonestly() {
        let week = StudyWeek.standardDays(7), five = StudyWeek.standardDays(5)
        func months(_ minutes: Int, _ days: Set<Int>) -> Double { 60 / RoadAhead.planned(minutes: minutes, days: days.count) * 7 / 30.4 }
        XCTAssertGreaterThan(months(10, five), months(15, five))
        XCTAssertGreaterThan(months(15, five), months(30, five))
        XCTAssertGreaterThan(months(5, five), months(10, five))
        XCTAssertGreaterThan(months(10, five), months(10, week))
        XCTAssertGreaterThan(RoadAhead.planned(minutes: 120, days: 5, level: .a1), RoadAhead.planned(minutes: 120, days: 5, level: .b1), "beginners take two lessons on long days")
        // Five days a week have five study days; the sixth is for review.
        XCTAssertEqual(RoadAhead.levelTime(minutes: 30, days: five, level: .a2), LE("3 أشهر ونصف", "3.5 months"))
        XCTAssertEqual(RoadAhead.levelTime(minutes: 10, days: five, level: .a2), LE("10 أشهر", "10 months"))
        XCTAssertEqual(RoadAhead.levelTime(minutes: 90, days: five, level: .a1), LE("شهرين", "2 months"))
    }

    // MARK: - Time really spent

    override func tearDown() { StudyClock.reset(); super.tearDown() }

    func testTheClockStandsStillWhileTheAppIsAway() {
        StudyClock.reset()
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }
        XCTAssertEqual(StudyClock.minutes(usual: 15, at: at(0)), 15, "nothing was measured")
        StudyClock.begin(at: at(0))
        XCTAssertEqual(StudyClock.minutes(usual: 15, at: at(5)), 5, "five minutes are five minutes")
        StudyClock.begin(at: at(5))
        StudyClock.leave(at: at(8))
        StudyClock.leave(at: at(9))
        StudyClock.comeBack(at: at(68))
        XCTAssertEqual(StudyClock.minutes(usual: 15, at: at(70)), 5, "an hour in a pocket is not study")
        XCTAssertEqual(StudyClock.minutes(usual: 4, at: at(70.1)), 1, "the same minutes are not counted twice")
        StudyClock.begin(at: at(71))
        XCTAssertEqual(StudyClock.minutes(usual: 6, at: at(200)), 12, "a screen left open says nothing")
    }

    func testWhoeverIsFastKeepsTheirTime() {
        let items = [StudyItem(id: "review", kind: .review, skill: .vocabulary, level: "A1", title: "r", titleAr: "r", minutes: 3), lesson(minutes: 10), say]
        var day = plan(items, goal: 15)
        day.took = [items[0].key: 1, items[1].key: 4, items[2].key: 0.5]
        XCTAssertEqual(day.target, 15)
        XCTAssertEqual(day.timeLeft(studied: day.spent), 9)
        XCTAssertNil(day.timeLeft(studied: 12), "less than four minutes is nothing to begin with")
        let more = StudyItem(id: "talk", kind: .talk, skill: .speaking, level: "A1", title: "t", titleAr: "t", minutes: 9)
        day.steps.append(DayStep(item: more, reason: StepReason(kind: .added), block: 0))
        day.added = [more.key]
        XCTAssertNil(day.timeLeft(studied: day.spent), "the day isn't over while a step waits")
        day.done.insert(more.key)
        day.took?[more.key] = 9
        XCTAssertEqual(day.target, 15, "what was added doesn't make the day longer")
        XCTAssertNil(day.timeLeft(studied: day.spent))
        day.took = [:]
        day.feedback = .hard
        XCTAssertNil(day.timeLeft(studied: 2))
        XCTAssertNil(plan(items, goal: 15, kind: .review).timeLeft(studied: 2), "a light day stays light")
    }

    func testWhoeverIsSlowDoesNotOweTheRest() {
        let items = [lesson(minutes: 10), say, StudyItem(id: "g", kind: .grammar, skill: .grammar, level: "A1", title: "g", titleAr: "g", minutes: 8)]
        var day = plan(items, goal: 20, done: false)
        XCTAssertFalse(day.isOverTime(studied: 25), "nothing is finished yet")
        day.done = [items[0].key]
        XCTAssertFalse(day.isOverTime(studied: 12))
        XCTAssertTrue(day.isOverTime(studied: 20))
        day.done = Set(items.map(\.key))
        XCTAssertFalse(day.isOverTime(studied: 40))
        day.stopped = true
        XCTAssertNil(day.timeLeft(studied: 0))
        XCTAssertNil(DayPlanner.onward(in: day, next: lesson("next")))
    }

    func testTheDaysReachTheLearnersRealSpeed() {
        var memory = PlanMemory()
        let grammar = StudyItem(id: "g", kind: .grammar, skill: .grammar, level: "A1", title: "g", titleAr: "g", minutes: 15)
        // Nine minutes for what the app expects to take fifteen.
        for _ in 0..<25 { memory.timed(.grammar, planned: memory.paced(grammar).minutes, actual: 9) }
        XCTAssertEqual(Double(memory.paced(grammar).minutes), 9, accuracy: 1)
    }

    func testTheTimeIsTheLearnersAndNotTheSumOfTheSteps() {
        func facts(_ minutes: Int) -> DayFacts {
            DayFacts(minutes: minutes, load: 0, due: 0, newWords: 0, openMistakes: 0, checks: 0, memory: 1, targets: [], levels: [:], weights: [:], waited: [:], coach: false)
        }
        var day = plan([lesson(part: 1, minutes: 6), say])
        XCTAssertEqual(day.target, 8)
        day.facts = facts(10)
        XCTAssertEqual(day.target, 10, "ten minutes were chosen, whatever the steps add up to")
        XCTAssertEqual(day.timeLeft(studied: 3), 7)
        day.eased = true
        XCTAssertEqual(day.target, 8, "a lighter day stays lighter")
        var long = plan([lesson(minutes: 12), say], goal: 60)
        long.facts = facts(45)
        long.breaks = [3]
        XCTAssertEqual(long.target, 42, "a day after an absence is shorter, and rests are not study")
    }
}
