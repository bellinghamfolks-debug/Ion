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
        XCTAssertGreaterThan(months(10, five), months(10, week))
        for minutes in [5, 10, 15, 30, 60, 240] { XCTAssertFalse(RoadAhead.levelTime(minutes: minutes, days: five).hasPrefix("0")) }
    }
}
