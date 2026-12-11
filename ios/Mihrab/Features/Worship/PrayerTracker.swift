import Foundation
import SwiftData
import PrayerKit

/// Reads and writes prayer, fasting and Quran logs. Tracking is private and optional.
struct PrayerTracker {
    let context: ModelContext
    let zone: TimeZone

    func logs(dayKey: String) -> [PrayerLog] {
        let d = dayKey
        return (try? context.fetch(FetchDescriptor<PrayerLog>(predicate: #Predicate { $0.dayKey == d }))) ?? []
    }

    func status(_ prayer: Prayer, dayKey: String) -> PrayerStatus? {
        logs(dayKey: dayKey).first { $0.prayer == prayer.rawValue }?.status
    }

    func set(_ prayer: Prayer, on date: Date, status: PrayerStatus?, inCongregation: Bool = false) {
        let key = DayKey.key(date, zone: zone)
        for log in logs(dayKey: key) where log.prayer == prayer.rawValue { context.delete(log) }
        if let status { context.insert(PrayerLog(dayKey: key, prayer: prayer.rawValue, status: status, inCongregation: inCongregation)) }
        try? context.save()
        let done = logs(dayKey: key).filter { $0.status.counts }.count
        Task { @MainActor in WidgetBridge.updateTodayProgress(prayedCount: done, day: key) }
    }

    func completedCount(dayKey: String) -> Int { logs(dayKey: dayKey).filter { $0.status.counts }.count }

    /// Per-day completion (0...5) for the last `days` days, oldest first.
    func history(days: Int, endingAt end: Date) -> [(dayKey: String, date: Date, count: Int)] {
        (0..<days).reversed().map { i in
            let date = end.addingTimeInterval(Double(-i) * 86_400)
            let key = DayKey.key(date, zone: zone)
            return (key, date, completedCount(dayKey: key))
        }
    }

    /// Consecutive days, ending today or yesterday, with all five prayers logged.
    func streak(endingAt end: Date) -> Int {
        var count = 0
        var date = end
        if completedCount(dayKey: DayKey.key(date, zone: zone)) < 5 { date = date.addingTimeInterval(-86_400) }
        while completedCount(dayKey: DayKey.key(date, zone: zone)) >= 5 {
            count += 1
            date = date.addingTimeInterval(-86_400)
        }
        return count
    }

    func quranPages(dayKey: String) -> Int {
        let d = dayKey
        let sessions = (try? context.fetch(FetchDescriptor<QuranSession>(predicate: #Predicate { $0.dayKey == d }))) ?? []
        return sessions.reduce(0) { $0 + $1.pagesRead }
    }

    func recordReading(pages: Int, ayahs: Int, seconds: Int, at date: Date = Date()) {
        guard pages > 0 || ayahs > 0 else { return }
        context.insert(QuranSession(dayKey: DayKey.key(date, zone: zone), pagesRead: pages, ayahsRead: ayahs, seconds: seconds))
        try? context.save()
    }

    func fast(dayKey: String) -> FastLog? {
        let d = dayKey
        return try? context.fetch(FetchDescriptor<FastLog>(predicate: #Predicate { $0.dayKey == d })).first
    }

    func setFast(dayKey: String, kind: FastKind?) {
        if let existing = fast(dayKey: dayKey) { context.delete(existing) }
        if let kind { context.insert(FastLog(dayKey: dayKey, kind: kind)) }
        try? context.save()
    }

    func dhikrCount(dayKey: String, id: String) -> Int {
        let d = dayKey, i = id
        return (try? context.fetch(FetchDescriptor<DhikrLog>(predicate: #Predicate { $0.dayKey == d && $0.dhikrID == i })))?
            .reduce(0) { $0 + $1.count } ?? 0
    }

    func addDhikr(id: String, count: Int, at date: Date = Date()) {
        let key = DayKey.key(date, zone: zone)
        let d = key, i = id
        if let existing = try? context.fetch(FetchDescriptor<DhikrLog>(predicate: #Predicate { $0.dayKey == d && $0.dhikrID == i })).first {
            existing.count += count
            existing.updatedAt = Date()
        } else {
            context.insert(DhikrLog(dayKey: key, dhikrID: id, count: count))
        }
        try? context.save()
    }
}
