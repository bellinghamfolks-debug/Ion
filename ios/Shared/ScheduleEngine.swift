import Foundation
import PrayerKit

/// A computed view of "where we are" in the prayer day, shared by app, widgets and watch.
public struct PrayerMoment: Sendable, Equatable {
    public let today: PrayerTimes
    public let tomorrow: PrayerTimes
    public let current: Prayer?
    public let next: Prayer
    public let nextTime: Date
    /// Start of the current period (for progress bars).
    public let periodStart: Date
    public let hijri: HijriDate
    public let timeZone: TimeZone

    /// 0...1 progress from the current prayer to the next.
    public func progress(at now: Date) -> Double {
        let total = nextTime.timeIntervalSince(periodStart)
        guard total > 0 else { return 0 }
        return min(1, max(0, now.timeIntervalSince(periodStart) / total))
    }
}

public enum ScheduleEngine {

    public static func times(for date: CivilDate, settings: SharedSettings) -> PrayerTimes? {
        guard let loc = settings.location else { return nil }
        let isRamadan = settings.hijriCalendar.hijriDate(for: date).isRamadan
        return try? PrayerCalculator.calculate(date: date, coordinates: loc.coordinates,
                                               settings: settings.calculation, isRamadan: isRamadan)
    }

    /// The moment at `now`, or nil when no location is set or the sun does not rise or set there today.
    public static func moment(at now: Date, settings: SharedSettings) -> PrayerMoment? {
        guard let loc = settings.location else { return nil }
        let zone = loc.timeZone
        let day = CivilDate(now, in: zone)
        guard let today = times(for: day, settings: settings),
              let tomorrow = times(for: day.adding(days: 1), settings: settings) else { return nil }
        let hijri = settings.hijriCalendar.hijriDate(for: day)

        if let next = today.nextPrayer(after: now) {
            let current = today.currentPrayer(at: now)
            let start: Date
            if let current { start = today.time(for: current) }
            else if let yesterday = times(for: day.adding(days: -1), settings: settings) { start = yesterday.isha }
            else { start = now }
            return PrayerMoment(today: today, tomorrow: tomorrow, current: current, next: next,
                                nextTime: today.time(for: next), periodStart: start, hijri: hijri, timeZone: zone)
        }
        // After Isha: next is tomorrow's Fajr.
        return PrayerMoment(today: today, tomorrow: tomorrow, current: .isha, next: .fajr,
                            nextTime: tomorrow.fajr, periodStart: today.isha, hijri: hijri, timeZone: zone)
    }

    /// Every prayer instant in the coming `days` days, used to build widget timelines.
    public static func upcomingInstants(from now: Date, days: Int, settings: SharedSettings) -> [(Prayer, Date)] {
        guard let loc = settings.location else { return [] }
        let start = CivilDate(now, in: loc.timeZone)
        var result: [(Prayer, Date)] = []
        for i in 0..<max(1, days) {
            guard let t = times(for: start.adding(days: i), settings: settings) else { continue }
            result.append(contentsOf: t.all.filter { $0.time > now }.map { ($0.prayer, $0.time) })
        }
        return result
    }
}
