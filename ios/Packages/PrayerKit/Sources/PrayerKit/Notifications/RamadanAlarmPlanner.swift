import Foundation

public enum RamadanAlarmKind: String, Codable, Sendable, CaseIterable { case suhoor, imsak, iftar }

/// The user's Ramadan alarms. Nil means off.
public struct RamadanAlarmPreferences: Codable, Sendable, Equatable {
    public var suhoorMinutesBeforeFajr: Int?
    public var imsak: Bool
    public var iftar: Bool

    public init(suhoorMinutesBeforeFajr: Int? = nil, imsak: Bool = false, iftar: Bool = false) {
        self.suhoorMinutesBeforeFajr = suhoorMinutesBeforeFajr; self.imsak = imsak; self.iftar = iftar
    }

    public var isOn: Bool { suhoorMinutesBeforeFajr != nil || imsak || iftar }
}

public struct PlannedRamadanAlarm: Sendable, Equatable {
    public let kind: RamadanAlarmKind
    public let fire: Date
    /// Fajr for suhoor, imsak for imsak, maghrib for iftar.
    public let time: Date
}

public enum RamadanAlarmPlanner {
    public static func build(days: [(times: PrayerTimes, hijri: HijriDate)], preferences: RamadanAlarmPreferences,
                             now: Date) -> [PlannedRamadanAlarm] {
        var out: [PlannedRamadanAlarm] = []
        for day in days where day.hijri.isRamadan {
            if let m = preferences.suhoorMinutesBeforeFajr {
                out.append(PlannedRamadanAlarm(kind: .suhoor, fire: day.times.fajr.addingTimeInterval(-Double(m) * 60), time: day.times.fajr))
            }
            if preferences.imsak { out.append(PlannedRamadanAlarm(kind: .imsak, fire: day.times.imsak, time: day.times.imsak)) }
            if preferences.iftar { out.append(PlannedRamadanAlarm(kind: .iftar, fire: day.times.maghrib, time: day.times.maghrib)) }
        }
        return out.filter { $0.fire > now }.sorted { $0.fire < $1.fire }
    }
}
