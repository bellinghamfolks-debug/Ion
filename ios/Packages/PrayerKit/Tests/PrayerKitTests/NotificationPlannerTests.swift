import XCTest
@testable import PrayerKit

final class NotificationPlannerTests: XCTestCase {
    private let riyadh = Coordinates(latitude: 24.7136, longitude: 46.6753)
    private let zone = TimeZone(identifier: "Asia/Riyadh")!

    private func days(from start: CivilDate, count: Int) throws -> [DayContext] {
        let hijri = HijriCalendar()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return try (0..<count).map { i in
            let d = start.adding(days: i)
            let h = hijri.hijriDate(for: d)
            let next = d.adding(days: 1)
            let times = try PrayerCalculator.calculate(date: d, coordinates: riyadh, settings: CalculationSettings(), isRamadan: h.isRamadan)
            return DayContext(times: times, hijri: h,
                              weekday: cal.component(.weekday, from: d.startDate(in: zone).addingTimeInterval(43200)),
                              occasionsTomorrow: IslamicOccasions.occasions(on: next, calendar: hijri),
                              weekdayTomorrow: cal.component(.weekday, from: next.startDate(in: zone).addingTimeInterval(43200)),
                              hijriTomorrow: hijri.hijriDate(for: next))
        }
    }

    func testRespectsBudgetAndAddsRefreshReminder() throws {
        let start = CivilDate(year: 2026, month: 12, day: 11)
        let ctx = try days(from: start, count: 20)
        let now = start.startDate(in: zone)
        let plan = NotificationPlanner.build(days: ctx, preferences: ReminderPreferences(), now: now, budget: 60)
        XCTAssertEqual(plan.count, 60)
        XCTAssertEqual(plan.last?.kind, .refreshNeeded)
        XCTAssertEqual(plan.map(\.fireDate), plan.map(\.fireDate).sorted())
        XCTAssertEqual(Set(plan.map(\.id)).count, plan.count, "identifiers must be unique")
    }

    func testNeverExceedsSystemLimit() throws {
        let start = CivilDate(year: 2026, month: 12, day: 11)
        let plan = NotificationPlanner.build(days: try days(from: start, count: 30), preferences: ReminderPreferences(),
                                             now: start.startDate(in: zone), budget: 500)
        XCTAssertLessThanOrEqual(plan.count, NotificationPlanner.systemLimit)
    }

    func testSkipsPastAndDisabledPrayers() throws {
        let start = CivilDate(year: 2026, month: 12, day: 11)
        let ctx = try days(from: start, count: 1)
        var prefs = ReminderPreferences()
        prefs.asr.enabled = false
        let now = ctx[0].times.dhuhr.addingTimeInterval(60)
        let plan = NotificationPlanner.build(days: ctx, preferences: prefs, now: now)
        XCTAssertFalse(plan.contains { $0.kind == .adhan && $0.prayer == .asr })
        XCTAssertFalse(plan.contains { $0.kind == .adhan && $0.prayer == .dhuhr })
        XCTAssertTrue(plan.contains { $0.kind == .adhan && $0.prayer == .maghrib })
        XCTAssertTrue(plan.allSatisfy { $0.fireDate > now })
    }

    func testPreReminderTiming() throws {
        let start = CivilDate(year: 2026, month: 12, day: 11)
        let ctx = try days(from: start, count: 1)
        var prefs = ReminderPreferences()
        prefs.isha.preReminderMinutes = 15
        let plan = NotificationPlanner.build(days: ctx, preferences: prefs, now: start.startDate(in: zone))
        let pre = try XCTUnwrap(plan.first { $0.kind == .preReminder && $0.prayer == .isha })
        XCTAssertEqual(ctx[0].times.isha.timeIntervalSince(pre.fireDate), 15 * 60, accuracy: 1)
    }

    func testFridayReminders() throws {
        // 11 December 2026 is a Friday.
        let start = CivilDate(year: 2026, month: 12, day: 11)
        let ctx = try days(from: start, count: 1)
        XCTAssertEqual(ctx[0].weekday, 6)
        let plan = NotificationPlanner.build(days: ctx, preferences: ReminderPreferences(), now: start.startDate(in: zone))
        XCTAssertTrue(plan.contains { $0.kind == .jumuah })
        XCTAssertTrue(plan.contains { $0.kind == .kahf })
    }

    func testSuhoorOnlyInRamadan() throws {
        let hijri = HijriCalendar()
        let ramadanDay = try XCTUnwrap(hijri.civilDate(for: HijriDate(year: 1448, month: 9, day: 5)))
        let ramadan = NotificationPlanner.build(days: try days(from: ramadanDay, count: 1), preferences: ReminderPreferences(),
                                                now: ramadanDay.startDate(in: zone).addingTimeInterval(-86400))
        XCTAssertTrue(ramadan.contains { $0.kind == .suhoor })
        let normal = NotificationPlanner.build(days: try days(from: CivilDate(year: 2026, month: 12, day: 11), count: 1),
                                               preferences: ReminderPreferences(),
                                               now: CivilDate(year: 2026, month: 12, day: 10).startDate(in: zone))
        XCTAssertFalse(normal.contains { $0.kind == .suhoor })
    }
}
