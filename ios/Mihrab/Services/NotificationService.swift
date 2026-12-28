import Foundation
import UserNotifications
import PrayerKit
import OSLog

/// Schedules prayer and worship reminders with UNUserNotificationCenter.
@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()
    private let center = UNUserNotificationCenter.current()
    private let log = Logger(subsystem: "Mihrab", category: "notifications")

    static let categoryPrayer = "PRAYER"
    static let actionPrayed = "MARK_PRAYED"

    func configure() {
        center.delegate = self
        let prayed = UNNotificationAction(identifier: Self.actionPrayed, title: L10n.t("notif.action.prayed"), options: [])
        let category = UNNotificationCategory(identifier: Self.categoryPrayer, actions: [prayed], intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted { await MainActor.run { PushRegistration.requestIfAllowed() } }
        return granted
    }

    /// Rebuilds the whole schedule. Called on launch, on foreground, after settings or
    /// location change, and from background refresh.
    func reschedule(settings: SharedSettings, now: Date = Date()) async {
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral,
              let location = settings.location else { return }
        let zone = location.timeZone
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let hijri = settings.hijriCalendar
        let start = CivilDate(now, in: zone)

        var days: [DayContext] = []
        for i in 0..<14 {
            let d = start.adding(days: i)
            let next = d.adding(days: 1)
            guard let times = ScheduleEngine.times(for: d, settings: settings) else { continue }
            let noon = d.startDate(in: zone).addingTimeInterval(12 * 3600)
            let nextNoon = next.startDate(in: zone).addingTimeInterval(12 * 3600)
            days.append(DayContext(times: times, hijri: hijri.hijriDate(for: d),
                                   weekday: cal.component(.weekday, from: noon),
                                   occasionsTomorrow: IslamicOccasions.occasions(on: next, calendar: hijri),
                                   weekdayTomorrow: cal.component(.weekday, from: nextNoon),
                                   hijriTomorrow: hijri.hijriDate(for: next)))
        }

        // A prayer whose alarm rings at its time gets no adhan notification as well.
        var preferences = settings.reminders
        let replaced = await MainActor.run { Prayer.allCases.filter { PrayerAlarmCenter.shared.replacesNotification(for: $0) } }
        for prayer in replaced { preferences[prayer].enabled = false }
        if await MainActor.run(body: { PrayerAlarmCenter.shared.replacesSuhoorNotification }) { preferences.suhoorMinutesBeforeFajr = nil }
        let plan = NotificationPlanner.build(days: days, preferences: preferences, now: now)
        center.removeAllPendingNotificationRequests()
        for item in plan {
            let content = makeContent(item, settings: settings, zone: zone)
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            do { try await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)) }
            catch { log.error("add failed \(item.id): \(error.localizedDescription)") }
        }
        log.info("scheduled \(plan.count) notifications")
        DiagnosticLog.shared.record("notifications", "scheduled \(plan.count)")
    }

    private func makeContent(_ item: PlannedNotification, settings: SharedSettings, zone: TimeZone) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        let place = settings.location?.name ?? ""
        switch item.kind {
        case .adhan:
            let name = item.prayer?.localizedName ?? ""
            c.title = item.prayer == .sunrise ? L10n.t("notif.sunrise.title") : L10n.t("notif.adhan.title", name)
            c.body = item.prayer == .sunrise ? L10n.t("notif.sunrise.body") : L10n.t("notif.adhan.body", name, place)
            c.categoryIdentifier = item.prayer?.isObligatory == true ? Self.categoryPrayer : ""
            c.userInfo = ["prayer": item.prayer?.rawValue ?? "", "date": item.fireDate.timeIntervalSince1970,
                          "sound": item.soundID ?? "default", "kind": "adhan"]
        case .preReminder:
            c.title = L10n.t("notif.pre.title", item.prayer?.localizedName ?? "")
            c.body = L10n.t("notif.pre.body", item.minutes ?? 0)
        case .jumuah:
            c.title = L10n.t("notif.jumuah.title"); c.body = L10n.t("notif.jumuah.body")
        case .kahf:
            c.title = L10n.t("notif.kahf.title"); c.body = L10n.t("notif.kahf.body")
            c.userInfo = ["open": "quran:18"]
        case .morningAdhkar:
            c.title = L10n.t("notif.morning.title"); c.body = L10n.t("notif.morning.body")
            c.userInfo = ["open": "adhkar:morning"]
        case .eveningAdhkar:
            c.title = L10n.t("notif.evening.title"); c.body = L10n.t("notif.evening.body")
            c.userInfo = ["open": "adhkar:evening"]
        case .suhoor:
            c.title = L10n.t("notif.suhoor.title"); c.body = L10n.t("notif.suhoor.body", item.minutes ?? 0)
        case .taraweeh:
            c.title = L10n.t("notif.taraweeh.title"); c.body = L10n.t("notif.taraweeh.body")
        case .lastThird:
            c.title = L10n.t("notif.lastThird.title"); c.body = L10n.t("notif.lastThird.body")
        case .fastTomorrow:
            c.title = L10n.t("notif.fast.title")
            c.body = item.occasion.map { L10n.t("notif.fast.body", L10n.t("occasion.\($0.rawValue)")) } ?? L10n.t("notif.fast.mondayThursday")
        case .laylatAlQadr:
            c.title = L10n.t("notif.qadr.title"); c.body = L10n.t("notif.qadr.body")
            c.userInfo = ["open": "dua:fasting"]
        case .refreshNeeded:
            c.title = L10n.t("notif.refresh.title"); c.body = L10n.t("notif.refresh.body")
        }
        c.sound = item.kind == .adhan ? AdhanLibrary.shared.notificationSound(for: item.soundID, timeSensitive: item.timeSensitive) : .default
        c.interruptionLevel = item.timeSensitive ? .timeSensitive : .active
        c.threadIdentifier = item.kind.rawValue
        c.relevanceScore = item.kind == .adhan ? 1 : 0.5
        return c
    }

    // MARK: Delegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        // With the app open, the whole adhan plays in the app instead of the 29-second clip.
        let info = notification.request.content.userInfo
        let fullInApp = UserDefaults.standard.object(forKey: "adhan.fullInApp") as? Bool ?? true
        if fullInApp, info["kind"] as? String == "adhan", let sound = info["sound"] as? String, sound.hasPrefix("adhan_") {
            let name = (info["prayer"] as? String).flatMap(Prayer.init(rawValue:))?.localizedName
            await MainActor.run { FullAdhanPlayer.shared.play(soundID: sound, prayerName: name) }
            return [.banner, .list]
        }
        return [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        await MainActor.run {
            if action == Self.actionPrayed, let raw = info["prayer"] as? String, let prayer = Prayer(rawValue: raw),
               let ts = info["date"] as? TimeInterval {
                AppRouter.shared.pendingPrayerLog = (prayer, Date(timeIntervalSince1970: ts))
            } else if let open = info["open"] as? String {
                AppRouter.shared.open(deepLink: open)
            } else if action == UNNotificationDefaultActionIdentifier, info["kind"] as? String == "adhan",
                      let sound = info["sound"] as? String {
                // Opening an adhan notification continues with the whole adhan.
                let name = (info["prayer"] as? String).flatMap(Prayer.init(rawValue:))?.localizedName
                FullAdhanPlayer.shared.play(soundID: sound, prayerName: name)
            }
        }
    }
}
