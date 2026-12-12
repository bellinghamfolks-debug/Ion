import XCTest
@testable import PrayerKit

/// Reference values were produced by an independent Python implementation that was
/// itself cross-checked against the `astral` library (see Verification/). Times are UTC.
final class PrayerCalculatorTests: XCTestCase {

    private let utc = TimeZone(identifier: "UTC")!

    private func utcTime(_ date: Date) -> (Int, Int) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let c = cal.dateComponents([.hour, .minute], from: date)
        return (c.hour!, c.minute!)
    }

    private func assertTime(_ date: Date, _ hhmm: String, tolerance: Int = 2,
                            file: StaticString = #filePath, line: UInt = #line) {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        let expected = parts[0] * 60 + parts[1]
        let (h, m) = utcTime(date)
        var diff = abs(h * 60 + m - expected) % 1440
        diff = min(diff, 1440 - diff)
        XCTAssertLessThanOrEqual(diff, tolerance, "got \(h):\(m), expected \(hhmm)", file: file, line: line)
    }

    func testRiyadhUmmAlQura() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 12, day: 11),
            coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753),
            settings: CalculationSettings(method: .ummAlQura))
        assertTime(t.fajr, "02:04")
        assertTime(t.sunrise, "03:27")
        assertTime(t.dhuhr, "08:46")
        assertTime(t.asr, "11:46")
        assertTime(t.maghrib, "14:05")
        // Umm Al-Qura: Isha is 90 minutes after Maghrib outside Ramadan.
        XCTAssertEqual(t.isha.timeIntervalSince(t.maghrib), 90 * 60, accuracy: 1)
    }

    /// GPS altitude must not move sunrise or Maghrib (it did by ~4.5 minutes in Riyadh at 600 m).
    func testAltitudeDoesNotMoveSunriseOrMaghrib() throws {
        let date = CivilDate(year: 2026, month: 12, day: 12)
        let settings = CalculationSettings(method: .ummAlQura)
        let ground = try PrayerCalculator.calculate(date: date, coordinates: Coordinates(latitude: 24.58, longitude: 46.77),
                                                    settings: settings)
        let high = try PrayerCalculator.calculate(date: date, coordinates: Coordinates(latitude: 24.58, longitude: 46.77, elevation: 612),
                                                  settings: settings)
        XCTAssertEqual(high.sunrise, ground.sunrise)
        XCTAssertEqual(high.maghrib, ground.maghrib)
        XCTAssertEqual(high.isha, ground.isha)
        assertTime(ground.sunrise, "03:28")   // 06:28 in Riyadh (astronomical sunrise 06:27:33)
        assertTime(ground.maghrib, "14:06")   // 17:06 in Riyadh (astronomical sunset 17:05:30)
    }

    func testUmmAlQuraRamadanIshaIs120Minutes() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2027, month: 2, day: 20),
            coordinates: Coordinates(latitude: 21.4225, longitude: 39.8262),
            settings: CalculationSettings(method: .ummAlQura), isRamadan: true)
        XCTAssertEqual(t.isha.timeIntervalSince(t.maghrib), 120 * 60, accuracy: 1)
    }

    func testCairoEgyptian() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 6, day: 21),
            coordinates: Coordinates(latitude: 30.0444, longitude: 31.2357),
            settings: CalculationSettings(method: .egyptian))
        assertTime(t.fajr, "01:08")
        assertTime(t.sunrise, "02:54")
        assertTime(t.dhuhr, "09:57")
        assertTime(t.asr, "13:32")
        assertTime(t.maghrib, "16:59")
        assertTime(t.isha, "18:33")
    }

    func testNewYorkISNAAcrossUTCMidnight() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 3, day: 20),
            coordinates: Coordinates(latitude: 40.7128, longitude: -74.0060),
            settings: CalculationSettings(method: .isna))
        assertTime(t.fajr, "09:44")
        assertTime(t.sunrise, "10:59")
        assertTime(t.dhuhr, "17:03")
        assertTime(t.asr, "20:29")
        assertTime(t.maghrib, "23:08")
        assertTime(t.isha, "00:24")
        XCTAssertGreaterThan(t.isha, t.maghrib, "Isha must be after Maghrib even when it falls on the next UTC day")
    }

    func testJakartaMWLSouthernHemisphere() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 9, day: 1),
            coordinates: Coordinates(latitude: -6.2088, longitude: 106.8456),
            settings: CalculationSettings(method: .muslimWorldLeague))
        assertTime(t.fajr, "21:43")
        assertTime(t.sunrise, "22:53")
        assertTime(t.dhuhr, "04:53")
        assertTime(t.asr, "08:11")
        assertTime(t.maghrib, "10:52")
        assertTime(t.isha, "11:58")
    }

    func testHanafiAsrIsLater() throws {
        let place = Coordinates(latitude: 24.8607, longitude: 67.0011)
        let day = CivilDate(year: 2026, month: 1, day: 15)
        let standard = try PrayerCalculator.calculate(date: day, coordinates: place,
                                                      settings: CalculationSettings(method: .karachi, asr: .standard))
        let hanafi = try PrayerCalculator.calculate(date: day, coordinates: place,
                                                    settings: CalculationSettings(method: .karachi, asr: .hanafi))
        assertTime(hanafi.asr, "11:28")
        XCTAssertGreaterThan(hanafi.asr, standard.asr)
    }

    func testOrderingAndNightFractions() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 12, day: 11),
            coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753),
            settings: CalculationSettings())
        let ordered = [t.imsak, t.fajr, t.sunrise, t.dhuhr, t.asr, t.maghrib, t.isha, t.midnight, t.lastThird, t.nextFajr]
        XCTAssertEqual(ordered, ordered.sorted())
        XCTAssertEqual(t.fajr.timeIntervalSince(t.imsak), 10 * 60, accuracy: 1)
        let night = t.nextFajr.timeIntervalSince(t.maghrib)
        XCTAssertEqual(t.midnight.timeIntervalSince(t.maghrib), night / 2, accuracy: 60)
        XCTAssertEqual(t.lastThird.timeIntervalSince(t.maghrib), night * 2 / 3, accuracy: 60)
    }

    func testAdjustmentsShiftTimes() throws {
        let place = Coordinates(latitude: 24.7136, longitude: 46.6753)
        let day = CivilDate(year: 2026, month: 12, day: 11)
        let base = try PrayerCalculator.calculate(date: day, coordinates: place, settings: CalculationSettings())
        var s = CalculationSettings()
        s.adjustments = PrayerAdjustments(fajr: 2, dhuhr: -1, isha: 5)
        let adj = try PrayerCalculator.calculate(date: day, coordinates: place, settings: s)
        XCTAssertEqual(adj.fajr.timeIntervalSince(base.fajr), 120, accuracy: 1)
        XCTAssertEqual(adj.dhuhr.timeIntervalSince(base.dhuhr), -60, accuracy: 1)
        XCTAssertEqual(adj.isha.timeIntervalSince(base.isha), 300, accuracy: 1)
    }

    func testTimesAreWholeMinutes() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 12, day: 11),
            coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753),
            settings: CalculationSettings())
        for (_, time) in t.all {
            XCTAssertEqual(time.timeIntervalSince1970.truncatingRemainder(dividingBy: 60), 0)
        }
    }

    func testHighLatitudeSummerProducesEstimatedTimes() throws {
        // Oslo around the summer solstice: the sun never gets 18° below the horizon.
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 6, day: 21),
            coordinates: Coordinates(latitude: 59.9139, longitude: 10.7522),
            settings: CalculationSettings(method: .muslimWorldLeague, highLatitudeRule: .seventhOfNight))
        XCTAssertTrue(t.usedHighLatitudeEstimate)
        XCTAssertLessThan(t.fajr, t.sunrise)
        XCTAssertGreaterThan(t.isha, t.maghrib)
    }

    func testPolarNightThrows() {
        XCTAssertThrowsError(try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 12, day: 21),
            coordinates: Coordinates(latitude: 78.2232, longitude: 15.6267),
            settings: CalculationSettings())) { error in
            XCTAssertEqual(error as? PrayerCalculationError, .noSunriseOrSunset)
        }
    }

    func testInvalidCoordinatesThrow() {
        XCTAssertThrowsError(try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 1, day: 1),
            coordinates: Coordinates(latitude: 95, longitude: 0),
            settings: CalculationSettings()))
    }

    func testCurrentAndNextPrayer() throws {
        let t = try PrayerCalculator.calculate(
            date: CivilDate(year: 2026, month: 12, day: 11),
            coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753),
            settings: CalculationSettings())
        let afterDhuhr = t.dhuhr.addingTimeInterval(60)
        XCTAssertEqual(t.currentPrayer(at: afterDhuhr), .dhuhr)
        XCTAssertEqual(t.nextPrayer(after: afterDhuhr), .asr)
        XCTAssertNil(t.currentPrayer(at: t.fajr.addingTimeInterval(-60)))
        XCTAssertNil(t.nextPrayer(after: t.isha.addingTimeInterval(60)))
    }

    func testMonthTableHasEveryDay() {
        let days = PrayerCalculator.month(year: 2027, month: 2,
                                          coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753),
                                          settings: CalculationSettings())
        XCTAssertEqual(days.count, 28)
        XCTAssertEqual(days.first?.date, CivilDate(year: 2027, month: 2, day: 1))
    }

    func testSuggestedMethods() {
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "SA"), .ummAlQura)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "EG"), .egyptian)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "US"), .isna)
    }
}
