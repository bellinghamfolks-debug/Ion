import XCTest
@testable import PrayerKit

/// Times on 12 December 2026 for 25 cities, each with its country's method, as published by the
/// Aladhan prayer-times service (api.aladhan.com/v1/timings, fetched 2026-12-12; UTC, hh:mm).
/// Every time must agree within one minute (seconds and rounding differ between implementations).
/// This caught the GPS-altitude error (Maghrib +4.5 min in Riyadh) and the missing official
/// minutes of Diyanet, Dubai, Morocco, Jordan and Portugal.
final class WorldReferenceTests: XCTestCase {
    private let reference: [(String, Double, Double, CalculationMethod, [String])] = [
        ("Riyadh", 24.7136, 46.6753, .ummAlQura, ["02:04", "03:28", "08:47", "11:46", "14:06", "15:36"]),
        ("Makkah", 21.4225, 39.8262, .ummAlQura, ["02:27", "03:49", "09:14", "12:19", "14:40", "16:10"]),
        ("Dubai", 25.2048, 55.2708, .dubai, ["01:32", "02:55", "08:16", "11:11", "13:33", "14:53"]),
        ("Kuwait", 29.3759, 47.9774, .kuwait, ["02:08", "03:33", "08:42", "11:32", "13:51", "15:13"]),
        ("Doha", 25.2854, 51.5310, .qatar, ["01:48", "03:10", "08:28", "11:26", "13:45", "15:15"]),
        ("Cairo", 30.0444, 31.2357, .egyptian, ["03:09", "04:41", "09:49", "12:38", "14:56", "16:19"]),
        ("Istanbul", 41.0082, 28.9784, .turkey, ["03:40", "05:12", "10:03", "12:22", "14:43", "16:09"]),
        ("Ankara", 39.9334, 32.8597, .turkey, ["03:23", "04:54", "09:47", "12:10", "14:31", "15:55"]),
        ("Tehran", 35.6892, 51.3890, .tehran, ["02:05", "03:35", "08:28", "11:04", "13:42", "14:32"]),
        ("Karachi", 24.8607, 67.0011, .karachi, ["00:46", "02:07", "07:26", "10:25", "12:44", "14:05"]),
        ("Dhaka", 23.8103, 90.4125, .karachi, ["23:10", "00:31", "05:52", "08:53", "11:13", "12:33"]),
        ("Jakarta", -6.2088, 106.8456, .indonesia, ["21:07", "22:32", "04:46", "08:13", "11:01", "12:17"]),
        ("KualaLumpur", 3.1390, 101.6869, .malaysia, ["21:45", "23:08", "05:07", "08:31", "11:05", "12:20"]),
        ("Singapore", 1.3521, 103.8198, .singapore, ["21:33", "22:57", "04:58", "08:23", "11:00", "12:14"]),
        ("Casablanca", 33.5731, -7.5898, .morocco, ["05:51", "07:25", "12:29", "15:05", "17:28", "18:47"]),
        ("Algiers", 36.7538, 3.0588, .algeria, ["05:18", "06:51", "11:41", "14:14", "16:32", "17:59"]),
        ("Tunis", 36.8065, 10.1815, .tunisia, ["04:50", "06:22", "11:13", "13:46", "16:03", "17:36"]),
        ("Amman", 31.9454, 35.9284, .jordan, ["03:00", "04:27", "09:30", "12:15", "14:38", "16:00"]),
        ("Paris", 48.8566, 2.3522, .france, ["06:17", "07:35", "11:44", "13:37", "15:54", "17:11"]),
        ("NewYork", 40.7128, -74.0060, .isna, ["10:49", "12:11", "16:50", "19:11", "21:29", "22:51"]),
        ("Moscow", 55.7558, 37.6173, .russia, ["03:44", "05:50", "09:23", "10:44", "12:56", "14:54"]),
        ("Lisbon", 38.7223, -9.1393, .portugal, ["06:10", "07:45", "12:35", "14:58", "17:18", "18:35"]),
        ("Oslo", 59.9139, 10.7522, .muslimWorldLeague, ["05:25", "08:09", "11:11", "12:07", "14:11", "16:47"]),
        ("Sydney", -33.8688, 151.2093, .muslimWorldLeague, ["16:54", "18:38", "01:49", "05:33", "09:00", "10:37"]),
        ("Johannesburg", -26.2041, 28.0473, .muslimWorldLeague, ["01:38", "03:09", "10:01", "13:27", "16:54", "18:19"]),
    ]

    func testTimesMatchThePublishedReferenceWorldwide() throws {
        let date = CivilDate(year: 2026, month: 12, day: 12)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        for (city, lat, lon, method, expected) in reference {
            // GPS altitude is passed on purpose: it must not change anything.
            let t = try PrayerCalculator.calculate(date: date, coordinates: Coordinates(latitude: lat, longitude: lon, elevation: 600),
                                                   settings: CalculationSettings(method: method))
            let ours = [t.fajr, t.sunrise, t.dhuhr, t.asr, t.maghrib, t.isha]
            for (i, (time, ref)) in zip(ours, expected).enumerated() {
                let c = utc.dateComponents([.hour, .minute], from: time)
                let parts = ref.split(separator: ":").compactMap { Int($0) }
                var diff = abs((c.hour! * 60 + c.minute!) - (parts[0] * 60 + parts[1])) % 1440
                diff = min(diff, 1440 - diff)
                XCTAssertLessThanOrEqual(diff, 1, "\(city) \(method.rawValue) time #\(i): \(c.hour!):\(c.minute!) UTC, reference \(ref)")
            }
        }
    }

    func testSuggestedMethodsForNationalAuthorities() {
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "SA"), .ummAlQura)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "TR"), .turkey)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "MA"), .morocco)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "DZ"), .algeria)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "TN"), .tunisia)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "JO"), .jordan)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "MY"), .malaysia)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "ID"), .indonesia)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "RU"), .russia)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "PT"), .portugal)
        XCTAssertEqual(CalculationMethod.suggested(forCountryCode: "GB"), .muslimWorldLeague)
    }

    /// Settings saved before methods had their own minutes still decode.
    func testOldSavedParametersDecode() throws {
        let json = #"{"fajrAngle":18,"isha":{"angle":{"_0":17}},"maghrib":{"sunset":{}},"dhuhrMinutes":0}"#
        let p = try JSONDecoder().decode(MethodParameters.self, from: Data(json.utf8))
        XCTAssertNil(p.offsets)
        XCTAssertEqual(p.fajrAngle, 18)
    }
}
