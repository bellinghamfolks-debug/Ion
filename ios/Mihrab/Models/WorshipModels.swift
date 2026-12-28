import Foundation
import SwiftData
import PrayerKit

// All models follow CloudKit's rules (optional or defaulted properties, no unique
// constraints) so the same store can sync through the user's private iCloud database.

enum PrayerStatus: String, Codable, CaseIterable, Identifiable {
    case onTime, late, missed, madeUp
    var id: String { rawValue }
    var counts: Bool { self == .onTime || self == .late || self == .madeUp }
}

@Model
final class PrayerLog {
    var dayKey: String = ""
    var prayer: String = ""
    var statusRaw: String = PrayerStatus.onTime.rawValue
    var inCongregation: Bool = false
    var loggedAt: Date = Date()

    init(dayKey: String, prayer: String, status: PrayerStatus, inCongregation: Bool = false) {
        self.dayKey = dayKey; self.prayer = prayer; self.statusRaw = status.rawValue; self.inCongregation = inCongregation
    }

    var status: PrayerStatus { PrayerStatus(rawValue: statusRaw) ?? .onTime }
}

enum VoluntaryKind: String, Codable, CaseIterable, Identifiable {
    case rawatib, duha, witr, tahajjud, taraweeh
    var id: String { rawValue }
}

@Model
final class VoluntaryLog {
    var dayKey: String = ""
    var kindRaw: String = VoluntaryKind.rawatib.rawValue
    var rakahs: Int = 0
    var loggedAt: Date = Date()

    init(dayKey: String, kind: VoluntaryKind, rakahs: Int) {
        self.dayKey = dayKey; self.kindRaw = kind.rawValue; self.rakahs = rakahs
    }
    var kind: VoluntaryKind { VoluntaryKind(rawValue: kindRaw) ?? .rawatib }
}

enum FastKind: String, Codable, CaseIterable, Identifiable {
    case ramadan, voluntary, makeUp, vow
    var id: String { rawValue }
}

@Model
final class FastLog {
    var dayKey: String = ""
    var kindRaw: String = FastKind.ramadan.rawValue
    var completed: Bool = true
    var note: String = ""

    init(dayKey: String, kind: FastKind, completed: Bool = true) {
        self.dayKey = dayKey; self.kindRaw = kind.rawValue; self.completed = completed
    }
    var kind: FastKind { FastKind(rawValue: kindRaw) ?? .voluntary }
}

@Model
final class QuranSession {
    var dayKey: String = ""
    var pagesRead: Int = 0
    var ayahsRead: Int = 0
    var seconds: Int = 0
    var startedAt: Date = Date()

    init(dayKey: String, pagesRead: Int, ayahsRead: Int, seconds: Int) {
        self.dayKey = dayKey; self.pagesRead = pagesRead; self.ayahsRead = ayahsRead; self.seconds = seconds
    }
}

@Model
final class QuranBookmark {
    var surah: Int = 1
    var ayah: Int = 1
    var note: String = ""
    var colorName: String = "accent"
    var createdAt: Date = Date()

    init(surah: Int, ayah: Int, note: String = "", colorName: String = "accent") {
        self.surah = surah; self.ayah = ayah; self.note = note; self.colorName = colorName
    }
}

/// Reading history; the newest entry is the position restored on launch.
@Model
final class ReadingHistory {
    var surah: Int = 1
    var ayah: Int = 1
    var page: Int = 1
    var readAt: Date = Date()

    init(surah: Int, ayah: Int, page: Int) { self.surah = surah; self.ayah = ayah; self.page = page }
}

@Model
final class KhatmaPlan {
    var title: String = ""
    var startDate: Date = Date()
    var targetDays: Int = 30
    var startPage: Int = 1
    var currentPage: Int = 1
    var totalPages: Int = 604
    var completedAt: Date?
    var isRamadanPlan: Bool = false
    /// Where today's reading began, so today's share stays put while pages are read.
    var dayKey: String = ""
    var dayStartPage: Int = 0

    init(title: String, targetDays: Int, startPage: Int = 1, totalPages: Int = 604, isRamadanPlan: Bool = false) {
        self.title = title; self.targetDays = targetDays; self.startPage = startPage; self.currentPage = startPage
        self.totalPages = totalPages; self.isRamadanPlan = isRamadanPlan
    }

    var progress: Double { Double(currentPage - startPage) / Double(max(1, totalPages - startPage + 1)) }

    /// Whole days since the plan began, in the place's time zone.
    func dayIndex(on date: Date, zone: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: startDate), to: cal.startOfDay(for: date)).day ?? 0)
    }

    /// Today's share: what was missed is spread over the days that are left.
    func pace(on date: Date, zone: TimeZone) -> KhatmaPace {
        let isToday = dayKey == DayKey.key(date, zone: zone) && dayStartPage >= startPage
        return KhatmaPlanner.pace(startPage: startPage, totalPages: totalPages, targetDays: targetDays,
                                  dayIndex: dayIndex(on: date, zone: zone),
                                  pageAtDayStart: isToday ? min(dayStartPage, currentPage) : currentPage, currentPage: currentPage)
    }

    /// Moves to the next page to read, remembering where the day began.
    func move(to page: Int, on date: Date = Date(), zone: TimeZone) {
        let key = DayKey.key(date, zone: zone)
        if dayKey != key { dayKey = key; dayStartPage = currentPage }
        currentPage = min(max(startPage, page), totalPages + 1)
        completedAt = currentPage > totalPages ? (completedAt ?? date) : nil
    }

    /// The deadline moves so that the rest takes this many days from today.
    func extend(days: Int, on date: Date = Date(), zone: TimeZone) { targetDays = dayIndex(on: date, zone: zone) + max(1, days) }
}

@Model
final class DhikrLog {
    var dayKey: String = ""
    var dhikrID: String = ""
    var count: Int = 0
    var updatedAt: Date = Date()

    init(dayKey: String, dhikrID: String, count: Int) { self.dayKey = dayKey; self.dhikrID = dhikrID; self.count = count }
}

@Model
final class DhikrGoal {
    var phrase: String = ""
    var dailyTarget: Int = 100
    var isActive: Bool = true
    var createdAt: Date = Date()

    init(phrase: String, dailyTarget: Int) { self.phrase = phrase; self.dailyTarget = dailyTarget }
}

/// What was ticked in a guide or a daily programme (the last ten nights, the ten days, umrah…).
@Model
final class RoutineLog {
    /// The day, or "" for a guide that is ticked once.
    var dayKey: String = ""
    var guide: String = ""
    /// Item ids separated by commas.
    var itemsRaw: String = ""
    var updatedAt: Date = Date()

    init(dayKey: String, guide: String) { self.dayKey = dayKey; self.guide = guide }

    var items: Set<String> {
        get { Set(itemsRaw.split(separator: ",").map(String.init)) }
        set { itemsRaw = newValue.sorted().joined(separator: ","); updatedAt = Date() }
    }
}

/// A passage being memorised, with when it is due again and the words that slip.
@Model
final class HifzItem {
    var surah: Int = 1
    var from: Int = 1
    var to: Int = 1
    var intervalDays: Int = 0
    var ease: Double = 2.3
    var repetitions: Int = 0
    var lapses: Int = 0
    var dueAt: Date = Date()
    var lastReviewed: Date?
    /// "ayah:word" of the places that slipped, newest last.
    var weakRaw: String = ""
    var createdAt: Date = Date()

    init(surah: Int, from: Int, to: Int) { self.surah = surah; self.from = from; self.to = to }

    var schedule: HifzSchedule {
        get { HifzSchedule(intervalDays: intervalDays, ease: ease, repetitions: repetitions, lapses: lapses) }
        set { intervalDays = newValue.intervalDays; ease = newValue.ease; repetitions = newValue.repetitions; lapses = newValue.lapses }
    }

    func review(_ grade: HifzGrade, weak: [String], at date: Date = Date()) {
        schedule = schedule.reviewed(grade)
        lastReviewed = date
        dueAt = Calendar.current.startOfDay(for: date).addingTimeInterval(Double(intervalDays) * 86_400 + (intervalDays == 0 ? 0 : 3600))
        weakRaw = weak.suffix(40).joined(separator: ",")
    }

    var weak: [String] { weakRaw.split(separator: ",").map(String.init) }
    func isDue(at date: Date) -> Bool { dueAt <= date }
}

enum WorshipSchema {
    static let models: [any PersistentModel.Type] = [
        PrayerLog.self, VoluntaryLog.self, FastLog.self, QuranSession.self, QuranBookmark.self,
        ReadingHistory.self, KhatmaPlan.self, DhikrLog.self, DhikrGoal.self, RoutineLog.self, HifzItem.self,
    ]

    static let syncPreferenceKey = "sync.iCloudEnabled"

    /// The one store, shared by the screens, Siri and the watch.
    static let shared = makeContainer()

    /// Local store, or the same store synced through the user's private iCloud database
    /// when they turned sync on (takes effect on next launch).
    static func makeContainer() -> ModelContainer {
        let schema = Schema(models)
        let useCloud = UserDefaults.standard.bool(forKey: syncPreferenceKey)
        let config: ModelConfiguration
        if useCloud, let container = AppConfig.iCloudContainer {
            config = ModelConfiguration(schema: schema, cloudKitDatabase: .private(container))
        } else {
            config = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        }
        do { return try ModelContainer(for: schema, configurations: [config]) }
        catch {
            // Fall back to a local store rather than failing to launch.
            let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            if let c = try? ModelContainer(for: schema, configurations: [local]) { return c }
            return try! ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        }
    }
}

enum DayKey {
    static func key(_ date: Date, zone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
