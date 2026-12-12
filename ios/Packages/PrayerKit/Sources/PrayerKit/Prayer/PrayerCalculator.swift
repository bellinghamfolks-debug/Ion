import Foundation

/// A point on Earth. Elevation (metres) is kept for reference; prayer times use the standard horizon.
public struct Coordinates: Codable, Sendable, Equatable, Hashable {
    public var latitude: Double
    public var longitude: Double
    public var elevation: Double

    public init(latitude: Double, longitude: Double, elevation: Double = 0) {
        self.latitude = latitude
        self.longitude = longitude
        self.elevation = elevation
    }

    public var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

/// A simple civil date (year, month, day) independent of time zones.
public struct CivilDate: Codable, Sendable, Hashable, Comparable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    /// The civil date of `date` as seen in `timeZone`.
    public init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    public func adding(days: Int) -> CivilDate {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.date(from: DateComponents(year: year, month: month, day: day))!
        let next = calendar.date(byAdding: .day, value: days, to: start)!
        return CivilDate(next, in: calendar.timeZone)
    }

    /// 0h of this date in `timeZone`.
    public func startDate(in timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    public static func < (lhs: CivilDate, rhs: CivilDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

/// The prayer times of one civil day at one place.
public struct PrayerTimes: Codable, Sendable, Equatable {
    public let date: CivilDate
    public let imsak: Date
    public let fajr: Date
    public let sunrise: Date
    public let dhuhr: Date
    public let asr: Date
    public let maghrib: Date
    public let isha: Date
    /// Islamic midnight: halfway between Maghrib and the next Fajr.
    public let midnight: Date
    /// Start of the last third of the night (between Maghrib and the next Fajr).
    public let lastThird: Date
    /// Fajr of the following day, which ends the night.
    public let nextFajr: Date
    /// True when Fajr or Isha were estimated by a high-latitude rule.
    public let usedHighLatitudeEstimate: Bool

    public func time(for prayer: Prayer) -> Date {
        switch prayer {
        case .fajr: return fajr
        case .sunrise: return sunrise
        case .dhuhr: return dhuhr
        case .asr: return asr
        case .maghrib: return maghrib
        case .isha: return isha
        }
    }

    /// The period the moment falls in (Fajr, Sunrise, …), or nil before today's Fajr.
    public func currentPrayer(at moment: Date) -> Prayer? {
        Prayer.allCases.last { time(for: $0) <= moment }
    }

    /// The next time strictly after `moment` today, or nil after Isha.
    public func nextPrayer(after moment: Date) -> Prayer? {
        Prayer.allCases.first { time(for: $0) > moment }
    }

    public var all: [(prayer: Prayer, time: Date)] {
        Prayer.allCases.map { ($0, time(for: $0)) }
    }
}

public enum PrayerCalculationError: Error, Equatable {
    /// Sun does not rise or set on this date at this latitude (polar day or night).
    case noSunriseOrSunset
    case invalidCoordinates
}

/// Computes prayer times fully offline.
public enum PrayerCalculator {

    /// Calculates the times of `date` at `coordinates`.
    ///
    /// Times are returned as absolute instants; display them in the place's time zone.
    /// - Parameter isRamadan: affects methods whose Isha interval changes in Ramadan (Umm Al-Qura).
    public static func calculate(date: CivilDate,
                                 coordinates: Coordinates,
                                 settings: CalculationSettings,
                                 isRamadan: Bool = false) throws -> PrayerTimes {
        guard coordinates.isValid else { throw PrayerCalculationError.invalidCoordinates }
        let today = try rawDay(date: date, coordinates: coordinates, settings: settings, isRamadan: isRamadan)
        let tomorrow = try rawDay(date: date.adding(days: 1), coordinates: coordinates, settings: settings, isRamadan: isRamadan)

        let night = tomorrow.fajr.timeIntervalSince(today.maghrib)
        let midnight = today.maghrib.addingTimeInterval(night / 2)
        let lastThird = today.maghrib.addingTimeInterval(night * 2 / 3)

        return PrayerTimes(date: date,
                           imsak: today.imsak,
                           fajr: today.fajr,
                           sunrise: today.sunrise,
                           dhuhr: today.dhuhr,
                           asr: today.asr,
                           maghrib: today.maghrib,
                           isha: today.isha,
                           midnight: roundToMinute(midnight),
                           lastThird: roundToMinute(lastThird),
                           nextFajr: tomorrow.fajr,
                           usedHighLatitudeEstimate: today.estimated)
    }

    /// Convenience: the times for each day of a Gregorian month.
    public static func month(year: Int, month: Int, coordinates: Coordinates,
                             settings: CalculationSettings,
                             isRamadan: (CivilDate) -> Bool = { _ in false }) -> [PrayerTimes] {
        var result: [PrayerTimes] = []
        var day = CivilDate(year: year, month: month, day: 1)
        while day.month == month {
            if let times = try? calculate(date: day, coordinates: coordinates, settings: settings, isRamadan: isRamadan(day)) {
                result.append(times)
            }
            day = day.adding(days: 1)
        }
        return result
    }

    // MARK: - Core

    private struct RawDay {
        var imsak: Date, fajr: Date, sunrise: Date, dhuhr: Date, asr: Date, maghrib: Date, isha: Date
        var estimated: Bool
    }

    private static func rawDay(date: CivilDate, coordinates: Coordinates,
                               settings: CalculationSettings, isRamadan: Bool) throws -> RawDay {
        let p = settings.effectiveParameters
        let lat = coordinates.latitude
        let lng = coordinates.longitude
        let jdate = SolarMath.julianDate(year: date.year, month: date.month, day: date.day) - lng / (15 * 24)
        // Sunrise and sunset at the standard 0.833° (refraction and the sun's radius), whatever the
        // altitude. The dip of the horizon only applies to an observer above the land around them
        // (a tower, a mountain top); a city on a plateau (Riyadh, ~600 m) sees a horizon at its own
        // height. Applying it from GPS altitude moved sunrise ~4.5 minutes earlier and Maghrib
        // ~4.5 minutes later than the official Umm al-Qura times.
        let riseSetAngle = 0.833

        func midDay(_ t: Double) -> Double {
            let eqt = SolarMath.sunPosition(julianDate: jdate + t).equation
            return SolarMath.fixHour(12 - eqt)
        }

        func sunAngleTime(_ angle: Double, _ t: Double, ccw: Bool) -> Double {
            let decl = SolarMath.sunPosition(julianDate: jdate + t).declination
            let noon = midDay(t)
            let cosArg = (-SolarMath.dsin(angle) - SolarMath.dsin(decl) * SolarMath.dsin(lat))
                / (SolarMath.dcos(decl) * SolarMath.dcos(lat))
            guard cosArg >= -1, cosArg <= 1 else { return .nan }
            let hourAngle = SolarMath.darccos(cosArg) / 15
            return noon + (ccw ? -hourAngle : hourAngle)
        }

        func asrTime(_ factor: Double, _ t: Double) -> Double {
            let decl = SolarMath.sunPosition(julianDate: jdate + t).declination
            let angle = -SolarMath.darccot(factor + SolarMath.dtan(abs(lat - decl)))
            return sunAngleTime(angle, t, ccw: false)
        }

        // Initial guesses (local solar hours), refined by iteration.
        var fajr = 5.0, sunrise = 6.0, dhuhr = 12.0, asr = 13.0, sunset = 18.0, maghrib = 18.0, isha = 18.0
        for _ in 0..<2 {
            func portion(_ h: Double, _ fallback: Double) -> Double { (h.isNaN ? fallback : h) / 24 }
            let nFajr = sunAngleTime(p.fajrAngle, portion(fajr, 5), ccw: true)
            let nSunrise = sunAngleTime(riseSetAngle, portion(sunrise, 6), ccw: true)
            let nDhuhr = midDay(portion(dhuhr, 12))
            let nAsr = asrTime(settings.asr.shadowFactor, portion(asr, 13))
            let nSunset = sunAngleTime(riseSetAngle, portion(sunset, 18), ccw: false)
            var nMaghrib = nSunset
            if case .angle(let a) = p.maghrib { nMaghrib = sunAngleTime(a, portion(maghrib, 18), ccw: false) }
            var nIsha = Double.nan
            if case .angle(let a) = p.isha { nIsha = sunAngleTime(a, portion(isha, 18), ccw: false) }
            fajr = nFajr; sunrise = nSunrise; dhuhr = nDhuhr; asr = nAsr
            sunset = nSunset; maghrib = nMaghrib; isha = nIsha
        }

        guard !sunrise.isNaN, !sunset.isNaN, !dhuhr.isNaN else { throw PrayerCalculationError.noSunriseOrSunset }

        dhuhr += Double(p.dhuhrMinutes) / 60

        // High latitude handling.
        var estimated = false
        let nightLength = SolarMath.fixHour(sunrise - sunset)
        func nightPortion(_ angle: Double) -> Double {
            let rule = settings.highLatitudeRule == .none ? HighLatitudeRule.seventhOfNight : settings.highLatitudeRule
            switch rule {
            case .middleOfNight: return nightLength / 2
            case .seventhOfNight, .none: return nightLength / 7
            case .twilightAngle: return nightLength * angle / 60
            }
        }
        let applyRule = settings.highLatitudeRule != .none

        let fajrPortion = nightPortion(p.fajrAngle)
        if fajr.isNaN || (applyRule && SolarMath.fixHour(sunrise - fajr) > fajrPortion) {
            fajr = sunrise - fajrPortion
            estimated = true
        }
        if case .angle(let a) = p.isha {
            let ishaPortion = nightPortion(a)
            if isha.isNaN || (applyRule && SolarMath.fixHour(isha - sunset) > ishaPortion) {
                isha = sunset + ishaPortion
                estimated = true
            }
        }
        if case .angle(let a) = p.maghrib {
            let mPortion = nightPortion(a)
            if maghrib.isNaN || (applyRule && SolarMath.fixHour(maghrib - sunset) > mPortion) {
                maghrib = sunset + mPortion
            }
        }
        // The authority's own minutes (Diyanet, Dubai, Morocco, Jordan…), before Isha is
        // counted from Maghrib (Portugal: Maghrib = sunset + 3, Isha 77 minutes after it).
        let o = p.offsets ?? PrayerAdjustments()
        fajr += Double(o.fajr) / 60
        sunrise += Double(o.sunrise) / 60
        dhuhr += Double(o.dhuhr) / 60
        asr += Double(o.asr) / 60
        maghrib += Double(o.maghrib) / 60
        if case .minutesAfterMaghrib(let minutes, let ramadanMinutes) = p.isha {
            let m = isRamadan ? (ramadanMinutes ?? minutes) : minutes
            isha = maghrib + Double(m) / 60
        }
        isha += Double(o.isha) / 60

        // Convert local solar hours to absolute instants (UT), which avoids any
        // daylight-saving ambiguity: the display layer formats in the place's time zone.
        let utcMidnight = CivilDate(year: date.year, month: date.month, day: date.day)
            .startDate(in: TimeZone(identifier: "UTC")!)
        func instant(_ hours: Double, _ adjustMinutes: Int) -> Date {
            let ut = hours - lng / 15
            return roundToMinute(utcMidnight.addingTimeInterval(ut * 3600 + Double(adjustMinutes) * 60))
        }

        let a = settings.adjustments
        let fajrDate = instant(fajr, a.fajr)
        return RawDay(
            imsak: fajrDate.addingTimeInterval(-Double(settings.imsakMinutesBeforeFajr) * 60),
            fajr: fajrDate,
            sunrise: instant(sunrise, a.sunrise),
            dhuhr: instant(dhuhr, a.dhuhr),
            asr: instant(asr, a.asr),
            maghrib: instant(maghrib, a.maghrib),
            isha: instant(isha, a.isha),
            estimated: estimated)
    }

    static func roundToMinute(_ date: Date) -> Date {
        Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 60).rounded() * 60)
    }
}
