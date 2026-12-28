import Foundation
import Observation
import SwiftUI
import UIKit
import PrayerKit
#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
#endif

/// The user's choices for prayer alarms. Kept on every iOS version; alarms need iOS 26.1.
struct PrayerAlarmPreferences: Codable, Equatable {
    var enabled = false
    /// `Prayer.rawValue`s.
    var prayers: Set<String> = Set(Prayer.allCases.filter(\.isObligatory).map(\.rawValue))
    /// 0 = at the prayer time.
    var minutesBefore = 0
    /// The adhan voice chosen for notifications; otherwise the system alarm sound.
    var adhanSound = true
    /// Snooze length, or nil for no snooze button.
    var snoozeMinutes: Int? = 10

    static let storageKey = "alarms.prayer.v1" // l10n-ignore (UserDefaults key)

    static var saved: PrayerAlarmPreferences {
        get {
            guard let data = UserDefaults.standard.data(forKey: storageKey),
                  let value = try? JSONDecoder().decode(PrayerAlarmPreferences.self, from: data) else { return PrayerAlarmPreferences() }
            return value
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { UserDefaults.standard.set(data, forKey: storageKey) }
        }
    }

    func includes(_ prayer: Prayer) -> Bool { prayers.contains(prayer.rawValue) }

    /// Alarms made with other choices (or another language) are replaced.
    var signature: String { "\(minutesBefore)|\(adhanSound)|\(snoozeMinutes ?? 0)|\(L10n.languageCode)" }
}

/// Prayer alarms that ring like the Clock app's (through silent mode and Focus, stopped from the
/// Lock Screen), for the prayers the user picks. Prayer times move every day, so the next few
/// days are scheduled as one-off alarms and the set is brought up to date whenever the app opens,
/// refreshes in the background, or anything that changes the times or the choices changes.
@MainActor
@Observable
final class PrayerAlarmCenter {
    static let shared = PrayerAlarmCenter()

    enum Access: Equatable { case unsupported, notDetermined, allowed, denied }

    var preferences = PrayerAlarmPreferences.saved {
        didSet { if preferences != oldValue { PrayerAlarmPreferences.saved = preferences } }
    }
    /// Suhoor, imsak and iftar alarms; they ring on the days of Ramadan only.
    var ramadan = PrayerAlarmCenter.savedRamadan {
        didSet {
            if ramadan != oldValue, let data = try? JSONEncoder().encode(ramadan) {
                UserDefaults.standard.set(data, forKey: Self.ramadanKey)
            }
        }
    }
    private(set) var access: Access = .unsupported
    private(set) var next: (prayer: Prayer, date: Date)?
    private(set) var nextRamadan: PlannedRamadanAlarm?
    private(set) var scheduled = 0
    private(set) var limitReached = false

    private var syncing = false
    private var pending: SharedSettings?

    /// Days ahead kept scheduled; the app normally tops it up every day.
    private let horizonDays = 6
    private let mapKey = "alarms.prayer.map" // l10n-ignore (UserDefaults key)
    private static let ramadanKey = "alarms.ramadan.v1" // l10n-ignore (UserDefaults key)

    private static var savedRamadan: RamadanAlarmPreferences {
        guard let data = UserDefaults.standard.data(forKey: ramadanKey),
              let value = try? JSONDecoder().decode(RamadanAlarmPreferences.self, from: data) else { return RamadanAlarmPreferences() }
        return value
    }

    private init() { refreshAccess() }

    func refreshAccess() {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            switch AlarmManager.shared.authorizationState {
            case .authorized: access = .allowed
            case .denied: access = .denied
            case .notDetermined: access = .notDetermined
            @unknown default: access = .notDetermined
            }
            return
        }
        #endif
        access = .unsupported
    }

    /// Asks once; true when alarms may ring.
    func requestAccess() async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            _ = try? await AlarmManager.shared.requestAuthorization()
            refreshAccess()
            DiagnosticLog.shared.record("alarms", "permission \(access)")
            return access == .allowed
        }
        #endif
        return false
    }

    /// True when the adhan notification of this prayer should be left out (its alarm rings then).
    func replacesNotification(for prayer: Prayer) -> Bool {
        preferences.enabled && access == .allowed && preferences.minutesBefore == 0 && preferences.includes(prayer)
    }

    /// True when the suhoor notification should be left out (its alarm rings then).
    var replacesSuhoorNotification: Bool { access == .allowed && ramadan.suhoorMinutesBeforeFajr != nil }

    /// Brings the scheduled alarms in line with the choices and the prayer times. Safe to call
    /// often: alarms already scheduled for the same moment are kept.
    func sync(settings: SharedSettings) async {
        if syncing { pending = settings; return }
        syncing = true
        defer { syncing = false }
        var current: SharedSettings? = settings
        while let s = current {
            pending = nil
            await apply(settings: s)
            current = pending
        }
    }

    private func apply(settings: SharedSettings) async {
        #if canImport(AlarmKit)
        guard #available(iOS 26.1, *) else { return }
        refreshAccess()
        let manager = AlarmManager.shared
        var map = UserDefaults.standard.dictionary(forKey: mapKey) as? [String: String] ?? [:]
        let live = Set(((try? manager.alarms) ?? []).map(\.id))

        // What should be scheduled: key = prayer, moment and the choices that shape the alarm.
        var wanted: [String: Wanted] = [:]
        let prefs = preferences
        if prefs.enabled, access == .allowed, settings.location != nil {
            let now = Date()
            for (prayer, time) in ScheduleEngine.upcomingInstants(from: now, days: horizonDays, settings: settings)
            where prefs.includes(prayer) {
                let fire = time.addingTimeInterval(-Double(prefs.minutesBefore) * 60)
                guard fire > now.addingTimeInterval(15) else { continue }
                wanted["\(prayer.rawValue)@\(Int(fire.timeIntervalSince1970))#\(prefs.signature)"] =
                    Wanted(prayer: prayer, ramadan: nil, fire: fire, time: time,
                           title: prefs.minutesBefore == 0
                               ? (prayer == .sunrise ? L10n.t("alarms.title.sunrise") : L10n.t("alarms.title.at", prayer.localizedName))
                               : L10n.t("alarms.title.before", prayer.localizedName, prefs.minutesBefore),
                           short: prayer.localizedName, adhan: prefs.adhanSound)
            }
        }
        if ramadan.isOn, access == .allowed, let location = settings.location {
            let now = Date(), today = CivilDate(now, in: location.timeZone), hijri = settings.hijriCalendar
            let days = (0..<horizonDays).compactMap { i -> (times: PrayerTimes, hijri: HijriDate)? in
                let d = today.adding(days: i)
                return ScheduleEngine.times(for: d, settings: settings).map { ($0, hijri.hijriDate(for: d)) }
            }
            for a in RamadanAlarmPlanner.build(days: days, preferences: ramadan, now: now.addingTimeInterval(15)) {
                // The maghrib alarm already rings at that moment.
                if a.kind == .iftar, prefs.enabled, prefs.minutesBefore == 0, prefs.includes(.maghrib) { continue }
                let name = L10n.t("ramadanAlarm.\(a.kind.rawValue)")
                let title = a.kind == .suhoor
                    ? L10n.t("ramadanAlarm.suhoor.title", ramadan.suhoorMinutesBeforeFajr ?? 0)
                    : L10n.t("ramadanAlarm.\(a.kind.rawValue).title")
                wanted["\(a.kind.rawValue)@\(Int(a.fire.timeIntervalSince1970))#\(ramadan.suhoorMinutesBeforeFajr ?? 0)|\(prefs.signature)"] =
                    Wanted(prayer: a.kind == .iftar ? .maghrib : .fajr, ramadan: a, fire: a.fire, time: a.time, title: title, short: name,
                           adhan: a.kind == .iftar && prefs.adhanSound)
            }
        }

        // Cancel what is no longer wanted, and any alarm of the app the map does not know.
        let known = Set(map.values.compactMap(UUID.init(uuidString:)))
        for (key, idString) in map where wanted[key] == nil || !(UUID(uuidString: idString).map(live.contains) ?? false) {
            if let id = UUID(uuidString: idString) { try? manager.cancel(id: id) }
            map[key] = nil
        }
        for id in live where !known.contains(id) { try? manager.cancel(id: id) }

        // Schedule what is missing, soonest first.
        limitReached = false
        var failed = 0
        for (key, item) in wanted.sorted(by: { $0.value.fire < $1.value.fire }) where map[key] == nil {
            let id = UUID()
            do {
                _ = try await manager.schedule(id: id, configuration: configuration(item, prefs: prefs, settings: settings))
                map[key] = id.uuidString
            } catch AlarmManager.AlarmError.maximumLimitReached {
                limitReached = true
                break
            } catch {
                failed += 1
            }
        }
        UserDefaults.standard.set(map, forKey: mapKey)

        let upcoming = wanted.filter { map[$0.key] != nil }.values.sorted { $0.fire < $1.fire }
        scheduled = upcoming.count
        next = upcoming.first { $0.ramadan == nil }.map { ($0.prayer, $0.fire) }
        nextRamadan = upcoming.first { $0.ramadan != nil }?.ramadan
        DiagnosticLog.shared.record("alarms", prefs.enabled || ramadan.isOn
            ? "scheduled \(scheduled)" + (failed > 0 ? ", \(failed) failed" : "") + (limitReached ? ", limit reached" : "")
            : "off")
        #endif
    }

    /// One alarm to be scheduled.
    private struct Wanted {
        let prayer: Prayer
        let ramadan: PlannedRamadanAlarm?
        let fire: Date
        let time: Date
        let title: String
        /// The name shown while it is snoozed.
        let short: String
        let adhan: Bool
    }

    #if canImport(AlarmKit)
    @available(iOS 26.1, *)
    private func configuration(_ item: Wanted, prefs: PrayerAlarmPreferences,
                               settings: SharedSettings) -> AlarmManager.AlarmConfiguration<PrayerAlarmMetadata> {
        let title = item.title
        let snooze = prefs.snoozeMinutes
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            secondaryButton: snooze == nil ? nil : AlarmButton(text: LocalizedStringResource(stringLiteral: L10n.t("alarms.snoozeButton")),
                                                               textColor: .white, systemImageName: "zzz"),
            secondaryButtonBehavior: snooze == nil ? nil : .countdown)
        let presentation = AlarmPresentation(
            alert: alert,
            countdown: snooze == nil ? nil : AlarmPresentation.Countdown(title: LocalizedStringResource(stringLiteral: L10n.t("alarms.snoozing", item.short))))
        let attributes = AlarmAttributes<PrayerAlarmMetadata>(
            presentation: presentation,
            metadata: PrayerAlarmMetadata(prayer: item.prayer.rawValue, title: title, prayerTime: item.time),
            tintColor: MihrabPalette.emeraldLight)
        return AlarmManager.AlarmConfiguration(
            countdownDuration: snooze.map { Alarm.CountdownDuration(preAlert: nil, postAlert: Double($0) * 60) },
            schedule: .fixed(item.fire),
            attributes: attributes,
            sound: item.adhan ? adhanSound(settings: settings) : .default)
    }

    /// The adhan clip chosen for notifications, when the user wants the adhan.
    @available(iOS 26.1, *)
    private func adhanSound(settings: SharedSettings) -> AlertConfiguration.AlertSound {
        let five = Prayer.allCases.filter(\.isObligatory)
        let id = five.lazy.map { settings.reminders[$0].soundID }.first { $0.hasPrefix("adhan_") }
            ?? UserDefaults.standard.string(forKey: "adhan.lastVoice") // l10n-ignore (UserDefaults key)
            ?? ReminderPreferences.defaultAdhanSound
        guard let file = AdhanLibrary.shared.sound(id: id)?.fileName else { return .default }
        return .named(file)
    }
    #endif

    /// Removes every prayer alarm (alarms turned off, or "Erase all my data").
    func cancelAll() {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            for alarm in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: alarm.id) }
        }
        #endif
        UserDefaults.standard.removeObject(forKey: mapKey)
        scheduled = 0
        next = nil
        nextRamadan = nil
    }
}
