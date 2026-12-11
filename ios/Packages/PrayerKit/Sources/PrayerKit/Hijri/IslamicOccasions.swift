import Foundation

/// Occasions and recommended fasting days that are agreed upon across the major schools.
///
/// Days whose observance is disputed among scholars are intentionally not included
/// by default; the server can add regional occasions as reviewed content.
public enum OccasionKind: String, Codable, Sendable, CaseIterable {
    case islamicNewYear
    case tasua
    case ashura
    case ramadanStart
    case lastTenNights
    case eidAlFitr
    case shawwalFasting
    case firstTenDhulHijjah
    case dayOfTarwiyah
    case dayOfArafah
    case eidAlAdha
    case daysOfTashreeq
    case whiteDays
}

public struct IslamicOccasion: Codable, Sendable, Hashable, Identifiable {
    public var id: String { "\(kind.rawValue)-\(hijri.year)-\(hijri.month)-\(hijri.day)" }
    public let kind: OccasionKind
    public let hijri: HijriDate
    public let civil: CivilDate
    /// True for days on which fasting is recommended (Sunnah).
    public let isRecommendedFast: Bool
    /// True for days on which fasting is prohibited (the two Eids and Tashreeq).
    public let isFastingProhibited: Bool
}

public enum IslamicOccasions {

    /// Occasions within one Hijri year.
    public static func occasions(inHijriYear year: Int, calendar: HijriCalendar) -> [IslamicOccasion] {
        var result: [IslamicOccasion] = []

        func add(_ kind: OccasionKind, _ month: Int, _ day: Int, fast: Bool = false, prohibited: Bool = false) {
            let h = HijriDate(year: year, month: month, day: day)
            guard let civil = calendar.civilDate(for: h) else { return }
            result.append(IslamicOccasion(kind: kind, hijri: h, civil: civil,
                                          isRecommendedFast: fast, isFastingProhibited: prohibited))
        }

        add(.islamicNewYear, 1, 1)
        add(.tasua, 1, 9, fast: true)
        add(.ashura, 1, 10, fast: true)
        add(.ramadanStart, 9, 1)
        for d in 21...calendar.daysInMonth(year: year, month: 9) { add(.lastTenNights, 9, d) }
        add(.eidAlFitr, 10, 1, prohibited: true)
        for d in 2...7 { add(.shawwalFasting, 10, d, fast: true) }
        for d in 1...7 { add(.firstTenDhulHijjah, 12, d, fast: true) }
        add(.dayOfTarwiyah, 12, 8, fast: true)
        add(.dayOfArafah, 12, 9, fast: true)
        add(.eidAlAdha, 12, 10, prohibited: true)
        for d in 11...13 { add(.daysOfTashreeq, 12, d, prohibited: true) }

        // White days (13, 14, 15 of every month), except where fasting is prohibited
        // (13 Dhul-Hijjah is a day of Tashreeq) and in Ramadan, which is already obligatory.
        for month in 1...12 where month != 9 {
            for day in 13...15 {
                if month == 12 && day == 13 { continue }
                add(.whiteDays, month, day, fast: true)
            }
        }
        return result.sorted { $0.civil < $1.civil }
    }

    /// Occasions on a given civil date.
    public static func occasions(on date: CivilDate, calendar: HijriCalendar) -> [IslamicOccasion] {
        let h = calendar.hijriDate(for: date)
        return occasions(inHijriYear: h.year, calendar: calendar).filter { $0.civil == date }
    }

    /// Upcoming occasions starting from a date, across the year boundary.
    public static func upcoming(from date: CivilDate, calendar: HijriCalendar, limit: Int = 10) -> [IslamicOccasion] {
        let h = calendar.hijriDate(for: date)
        let all = occasions(inHijriYear: h.year, calendar: calendar) + occasions(inHijriYear: h.year + 1, calendar: calendar)
        return Array(all.filter { $0.civil >= date }.prefix(limit))
    }

    /// Odd nights of the last ten of Ramadan: the night before the given day begins at Maghrib.
    public static func isOddNightOfLastTen(hijri: HijriDate) -> Bool {
        hijri.month == 9 && hijri.day >= 21 && hijri.day % 2 == 1
    }
}
