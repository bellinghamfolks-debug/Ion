import Foundation

/// A Hijri date.
public struct HijriDate: Codable, Sendable, Hashable, Comparable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    public static func < (lhs: HijriDate, rhs: HijriDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public var isRamadan: Bool { month == 9 }
}

/// Hijri conversion based on the Umm Al-Qura calendar built into Foundation,
/// with a user adjustment of up to ±2 days for regional moon-sighting differences.
///
/// The Umm Al-Qura calendar is the official civil calendar of Saudi Arabia.
/// Months that begin by local moon sighting can differ by a day or two in other
/// countries, which is what `adjustmentDays` is for. The adjustment can also be
/// pushed from the server as signed data when an authority announces a sighting.
public struct HijriCalendar: Sendable {
    public var adjustmentDays: Int

    public init(adjustmentDays: Int = 0) {
        self.adjustmentDays = max(-2, min(2, adjustmentDays))
    }

    private var hijri: Calendar {
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private var gregorian: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    /// Hijri date for a civil (Gregorian) date.
    public func hijriDate(for date: CivilDate) -> HijriDate {
        let g = gregorian.date(from: DateComponents(year: date.year, month: date.month, day: date.day, hour: 12))!
        let shifted = gregorian.date(byAdding: .day, value: adjustmentDays, to: g)!
        let c = hijri.dateComponents([.year, .month, .day], from: shifted)
        return HijriDate(year: c.year!, month: c.month!, day: c.day!)
    }

    /// Gregorian date for a Hijri date.
    public func civilDate(for date: HijriDate) -> CivilDate? {
        guard let h = hijri.date(from: DateComponents(year: date.year, month: date.month, day: date.day, hour: 12)) else {
            return nil
        }
        // Validate (Foundation silently rolls over invalid days such as 30 in a 29-day month).
        let back = hijri.dateComponents([.year, .month, .day], from: h)
        guard back.year == date.year, back.month == date.month, back.day == date.day else { return nil }
        let shifted = gregorian.date(byAdding: .day, value: -adjustmentDays, to: h)!
        return CivilDate(shifted, in: gregorian.timeZone)
    }

    /// Number of days (29 or 30) in a Hijri month.
    public func daysInMonth(year: Int, month: Int) -> Int {
        guard let start = hijri.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)),
              let range = hijri.range(of: .day, in: .month, for: start) else { return 30 }
        return range.count
    }

    /// All civil dates of a Hijri month, in order.
    public func days(ofHijriYear year: Int, month: Int) -> [(hijri: HijriDate, civil: CivilDate)] {
        (1...daysInMonth(year: year, month: month)).compactMap { day in
            let h = HijriDate(year: year, month: month, day: day)
            return civilDate(for: h).map { (h, $0) }
        }
    }

    public static let monthNamesArabic = [
        "محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
        "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة"
    ]

    public static let monthNamesEnglish = [
        "Muharram", "Safar", "Rabi al-Awwal", "Rabi al-Thani", "Jumada al-Ula", "Jumada al-Akhirah",
        "Rajab", "Shaban", "Ramadan", "Shawwal", "Dhu al-Qadah", "Dhu al-Hijjah"
    ]

    public static func monthName(_ month: Int, arabic: Bool) -> String {
        let list = arabic ? monthNamesArabic : monthNamesEnglish
        return list[(max(1, min(12, month))) - 1]
    }
}
