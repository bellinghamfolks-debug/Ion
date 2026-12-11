import Foundation

/// Kinds of local notifications the app can schedule.
public enum ReminderKind: String, Codable, Sendable, CaseIterable {
    case adhan
    case preReminder
    case jumuah
    case kahf
    case morningAdhkar
    case eveningAdhkar
    case suhoor
    case taraweeh
    case lastThird
    case fastTomorrow
    case laylatAlQadr
    case refreshNeeded
}

/// Per-prayer alert settings.
public struct PrayerAlertPreference: Codable, Sendable, Equatable {
    public var enabled: Bool
    /// Identifier of the sound (an installed ≤30 s file, or "default").
    public var soundID: String
    /// Minutes before the prayer for a gentle heads-up, or nil for none.
    public var preReminderMinutes: Int?

    public init(enabled: Bool = true, soundID: String = "default", preReminderMinutes: Int? = nil) {
        self.enabled = enabled
        self.soundID = soundID
        self.preReminderMinutes = preReminderMinutes
    }
}

/// Everything the user chose about reminders. Nil intervals mean "off".
public struct ReminderPreferences: Codable, Sendable, Equatable {
    /// New installs hear the bundled adhan for the five prayers (sunrise keeps the plain sound).
    public static let defaultAdhanSound = "adhan_beautiful"
    public var fajr = PrayerAlertPreference(soundID: ReminderPreferences.defaultAdhanSound)
    public var sunrise = PrayerAlertPreference(enabled: false)
    public var dhuhr = PrayerAlertPreference(soundID: ReminderPreferences.defaultAdhanSound)
    public var asr = PrayerAlertPreference(soundID: ReminderPreferences.defaultAdhanSound)
    public var maghrib = PrayerAlertPreference(soundID: ReminderPreferences.defaultAdhanSound)
    public var isha = PrayerAlertPreference(soundID: ReminderPreferences.defaultAdhanSound)

    public var jumuahMinutesBeforeDhuhr: Int? = 60
    public var kahfOnFriday: Bool = true
    public var morningAdhkarMinutesAfterFajr: Int? = 30
    public var eveningAdhkarMinutesAfterAsr: Int? = 30
    public var suhoorMinutesBeforeFajr: Int? = 45
    public var taraweehMinutesAfterIsha: Int? = nil
    public var lastThirdReminder: Bool = false
    public var recommendedFastReminders: Bool = true
    public var mondayThursdayReminders: Bool = false
    public var laylatAlQadrReminders: Bool = true

    public init() {}

    public subscript(prayer: Prayer) -> PrayerAlertPreference {
        get {
            switch prayer {
            case .fajr: return fajr
            case .sunrise: return sunrise
            case .dhuhr: return dhuhr
            case .asr: return asr
            case .maghrib: return maghrib
            case .isha: return isha
            }
        }
        set {
            switch prayer {
            case .fajr: fajr = newValue
            case .sunrise: sunrise = newValue
            case .dhuhr: dhuhr = newValue
            case .asr: asr = newValue
            case .maghrib: maghrib = newValue
            case .isha: isha = newValue
            }
        }
    }
}

/// One civil day with everything needed to plan its notifications.
public struct DayContext: Sendable {
    public let times: PrayerTimes
    public let hijri: HijriDate
    /// 1 = Sunday … 7 = Saturday, in the place's time zone.
    public let weekday: Int
    /// Occasions on the following day (used for "fast tomorrow" reminders).
    public let occasionsTomorrow: [IslamicOccasion]
    /// Weekday of the following day.
    public let weekdayTomorrow: Int
    /// Hijri date of the following day.
    public let hijriTomorrow: HijriDate

    public init(times: PrayerTimes, hijri: HijriDate, weekday: Int,
                occasionsTomorrow: [IslamicOccasion], weekdayTomorrow: Int, hijriTomorrow: HijriDate) {
        self.times = times
        self.hijri = hijri
        self.weekday = weekday
        self.occasionsTomorrow = occasionsTomorrow
        self.weekdayTomorrow = weekdayTomorrow
        self.hijriTomorrow = hijriTomorrow
    }
}

/// A notification to schedule. The app turns it into a UNNotificationRequest
/// with localized text; the identifier is stable so the schedule can be reconciled.
public struct PlannedNotification: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let fireDate: Date
    public let kind: ReminderKind
    public let prayer: Prayer?
    public let minutes: Int?
    public let soundID: String?
    public let isRamadan: Bool
    public let occasion: OccasionKind?
    /// Adhan alerts are time-sensitive (may break through Focus if the user allows it).
    public let timeSensitive: Bool
}

/// Plans local notifications within iOS's limit of 64 pending requests per app.
///
/// iOS keeps at most 64 scheduled local notifications per app and silently drops
/// the rest. The planner therefore keeps the soonest ones within a budget, and if
/// it had to cut later ones, it schedules one last notification asking the user to
/// open the app so the schedule can be extended. The app also re-plans every time
/// it becomes active, on background refresh, and after a location change.
public enum NotificationPlanner {
    public static let systemLimit = 64

    public static func build(days: [DayContext], preferences prefs: ReminderPreferences,
                             now: Date, budget: Int = 60) -> [PlannedNotification] {
        var all: [PlannedNotification] = []

        func key(_ date: CivilDate) -> String {
            String(format: "%04d%02d%02d", date.year, date.month, date.day)
        }

        for day in days {
            let t = day.times
            let ramadan = day.hijri.isRamadan
            let dk = key(t.date)

            for prayer in Prayer.allCases {
                let pref = prefs[prayer]
                guard pref.enabled else { continue }
                let time = t.time(for: prayer)
                all.append(PlannedNotification(id: "adhan-\(dk)-\(prayer.rawValue)", fireDate: time, kind: .adhan,
                                               prayer: prayer, minutes: nil, soundID: pref.soundID,
                                               isRamadan: ramadan, occasion: nil, timeSensitive: prayer.isObligatory))
                if let m = pref.preReminderMinutes, m > 0 {
                    all.append(PlannedNotification(id: "pre-\(dk)-\(prayer.rawValue)", fireDate: time.addingTimeInterval(-Double(m) * 60),
                                                   kind: .preReminder, prayer: prayer, minutes: m, soundID: "default",
                                                   isRamadan: ramadan, occasion: nil, timeSensitive: false))
                }
            }

            let isFriday = day.weekday == 6
            if isFriday, let m = prefs.jumuahMinutesBeforeDhuhr {
                all.append(PlannedNotification(id: "jumuah-\(dk)", fireDate: t.dhuhr.addingTimeInterval(-Double(m) * 60),
                                               kind: .jumuah, prayer: .dhuhr, minutes: m, soundID: "default",
                                               isRamadan: ramadan, occasion: nil, timeSensitive: false))
            }
            if isFriday, prefs.kahfOnFriday {
                // Two hours after sunrise on Friday.
                all.append(PlannedNotification(id: "kahf-\(dk)", fireDate: t.sunrise.addingTimeInterval(2 * 3600),
                                               kind: .kahf, prayer: nil, minutes: nil, soundID: "default",
                                               isRamadan: ramadan, occasion: nil, timeSensitive: false))
            }
            if let m = prefs.morningAdhkarMinutesAfterFajr {
                all.append(PlannedNotification(id: "morning-\(dk)", fireDate: t.fajr.addingTimeInterval(Double(m) * 60),
                                               kind: .morningAdhkar, prayer: nil, minutes: m, soundID: "default",
                                               isRamadan: ramadan, occasion: nil, timeSensitive: false))
            }
            if let m = prefs.eveningAdhkarMinutesAfterAsr {
                all.append(PlannedNotification(id: "evening-\(dk)", fireDate: t.asr.addingTimeInterval(Double(m) * 60),
                                               kind: .eveningAdhkar, prayer: nil, minutes: m, soundID: "default",
                                               isRamadan: ramadan, occasion: nil, timeSensitive: false))
            }
            if ramadan, let m = prefs.suhoorMinutesBeforeFajr {
                all.append(PlannedNotification(id: "suhoor-\(dk)", fireDate: t.fajr.addingTimeInterval(-Double(m) * 60),
                                               kind: .suhoor, prayer: .fajr, minutes: m, soundID: "default",
                                               isRamadan: true, occasion: nil, timeSensitive: true))
            }
            if ramadan, let m = prefs.taraweehMinutesAfterIsha {
                all.append(PlannedNotification(id: "taraweeh-\(dk)", fireDate: t.isha.addingTimeInterval(Double(m) * 60),
                                               kind: .taraweeh, prayer: .isha, minutes: m, soundID: "default",
                                               isRamadan: true, occasion: nil, timeSensitive: false))
            }
            if prefs.lastThirdReminder {
                all.append(PlannedNotification(id: "lastthird-\(dk)", fireDate: t.lastThird,
                                               kind: .lastThird, prayer: nil, minutes: nil, soundID: "default",
                                               isRamadan: ramadan, occasion: nil, timeSensitive: false))
            }

            // The night of an odd day in the last ten of Ramadan begins at Maghrib of the previous day.
            if prefs.laylatAlQadrReminders, IslamicOccasions.isOddNightOfLastTen(hijri: day.hijriTomorrow) {
                all.append(PlannedNotification(id: "qadr-\(dk)", fireDate: t.maghrib.addingTimeInterval(30 * 60),
                                               kind: .laylatAlQadr, prayer: nil, minutes: nil, soundID: "default",
                                               isRamadan: true, occasion: .lastTenNights, timeSensitive: false))
            }

            // Recommended fasts tomorrow: reminder 30 minutes after Isha.
            if prefs.recommendedFastReminders {
                let fastKinds: [OccasionKind] = [.tasua, .ashura, .dayOfArafah, .whiteDays, .shawwalFasting]
                if let occ = day.occasionsTomorrow.first(where: { fastKinds.contains($0.kind) && $0.isRecommendedFast }) {
                    all.append(PlannedNotification(id: "fast-\(dk)", fireDate: t.isha.addingTimeInterval(30 * 60),
                                                   kind: .fastTomorrow, prayer: nil, minutes: nil, soundID: "default",
                                                   isRamadan: ramadan, occasion: occ.kind, timeSensitive: false))
                } else if prefs.mondayThursdayReminders,
                          (day.weekdayTomorrow == 2 || day.weekdayTomorrow == 5),
                          !day.hijriTomorrow.isRamadan,
                          !day.occasionsTomorrow.contains(where: { $0.isFastingProhibited }) {
                    all.append(PlannedNotification(id: "fast-\(dk)", fireDate: t.isha.addingTimeInterval(30 * 60),
                                                   kind: .fastTomorrow, prayer: nil, minutes: nil, soundID: "default",
                                                   isRamadan: ramadan, occasion: nil, timeSensitive: false))
                }
            }
        }

        let upcoming = all.filter { $0.fireDate > now }.sorted { $0.fireDate < $1.fireDate }
        let cappedBudget = max(1, min(budget, systemLimit))
        guard upcoming.count > cappedBudget else { return upcoming }

        var kept = Array(upcoming.prefix(cappedBudget - 1))
        let lastDate = kept.last?.fireDate ?? now
        kept.append(PlannedNotification(id: "refresh-needed", fireDate: lastDate.addingTimeInterval(60),
                                        kind: .refreshNeeded, prayer: nil, minutes: nil, soundID: "default",
                                        isRamadan: false, occasion: nil, timeSensitive: false))
        return kept
    }
}
