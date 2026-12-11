import XCTest
@testable import PrayerKit

final class HijriAndOccasionsTests: XCTestCase {
    let calendar = HijriCalendar()

    func testKnownUmmAlQuraDate() {
        // 1 Muharram 1446 AH fell on 7 July 2024 in the Umm Al-Qura calendar.
        XCTAssertEqual(calendar.hijriDate(for: CivilDate(year: 2024, month: 7, day: 7)),
                       HijriDate(year: 1446, month: 1, day: 1))
        XCTAssertEqual(calendar.civilDate(for: HijriDate(year: 1446, month: 1, day: 1)),
                       CivilDate(year: 2024, month: 7, day: 7))
    }

    func testRoundTripOverTwoYears() {
        var day = CivilDate(year: 2026, month: 1, day: 1)
        for _ in 0..<730 {
            let h = calendar.hijriDate(for: day)
            XCTAssertEqual(calendar.civilDate(for: h), day)
            day = day.adding(days: 1)
        }
    }

    func testMonthLengths() {
        for month in 1...12 {
            XCTAssertTrue([29, 30].contains(calendar.daysInMonth(year: 1448, month: month)))
        }
    }

    func testInvalidHijriDayIsRejected() {
        for month in 1...12 where calendar.daysInMonth(year: 1448, month: month) == 29 {
            XCTAssertNil(calendar.civilDate(for: HijriDate(year: 1448, month: month, day: 30)))
            return
        }
    }

    func testAdjustmentShiftsByOneDay() {
        let plusOne = HijriCalendar(adjustmentDays: 1)
        let day = CivilDate(year: 2026, month: 12, day: 11)
        let base = calendar.hijriDate(for: day)
        let shifted = plusOne.hijriDate(for: day)
        XCTAssertEqual(calendar.hijriDate(for: day.adding(days: 1)), shifted)
        XCTAssertNotEqual(base, shifted)
        XCTAssertEqual(plusOne.civilDate(for: shifted), day)
    }

    func testAdjustmentIsClamped() {
        XCTAssertEqual(HijriCalendar(adjustmentDays: 9).adjustmentDays, 2)
        XCTAssertEqual(HijriCalendar(adjustmentDays: -9).adjustmentDays, -2)
    }

    func testOccasionsOfAYear() {
        let all = IslamicOccasions.occasions(inHijriYear: 1448, calendar: calendar)
        func one(_ kind: OccasionKind) -> IslamicOccasion? { all.first { $0.kind == kind } }
        XCTAssertEqual(one(.ashura)?.hijri, HijriDate(year: 1448, month: 1, day: 10))
        XCTAssertEqual(one(.dayOfArafah)?.hijri, HijriDate(year: 1448, month: 12, day: 9))
        XCTAssertTrue(one(.eidAlFitr)?.isFastingProhibited ?? false)
        XCTAssertTrue(one(.eidAlAdha)?.isFastingProhibited ?? false)
        XCTAssertTrue(one(.dayOfArafah)?.isRecommendedFast ?? false)
        // No white days in Ramadan, and 13 Dhul-Hijjah (Tashreeq) is not a white day.
        XCTAssertFalse(all.contains { $0.kind == .whiteDays && $0.hijri.month == 9 })
        XCTAssertFalse(all.contains { $0.kind == .whiteDays && $0.hijri.month == 12 && $0.hijri.day == 13 })
        XCTAssertEqual(all, all.sorted { $0.civil < $1.civil })
    }

    func testUpcomingCrossesYearBoundary() {
        let lastDay = calendar.civilDate(for: HijriDate(year: 1447, month: 12, day: 29))!
        let next = IslamicOccasions.upcoming(from: lastDay, calendar: calendar, limit: 3)
        XCTAssertEqual(next.first?.kind, .islamicNewYear)
    }

    func testOddNights() {
        XCTAssertTrue(IslamicOccasions.isOddNightOfLastTen(hijri: HijriDate(year: 1448, month: 9, day: 27)))
        XCTAssertFalse(IslamicOccasions.isOddNightOfLastTen(hijri: HijriDate(year: 1448, month: 9, day: 26)))
        XCTAssertFalse(IslamicOccasions.isOddNightOfLastTen(hijri: HijriDate(year: 1448, month: 8, day: 27)))
    }

    func testMonthNames() {
        XCTAssertEqual(HijriCalendar.monthName(9, arabic: true), "رمضان")
        XCTAssertEqual(HijriCalendar.monthName(9, arabic: false), "Ramadan")
    }
}
