import Foundation
import Observation
import SwiftUI
import PrayerKit
import BackgroundTasks
import OSLog
import CoreLocation

/// App-wide state: settings, the current prayer moment and the shared services.
@MainActor
@Observable
final class AppModel {
    var settings: SharedSettings {
        didSet {
            guard settings != oldValue else { return }
            SharedStore.shared.settings = settings
            settingsChanged(old: oldValue)
        }
    }
    private(set) var moment: PrayerMoment?
    private(set) var now = Date()
    private(set) var polarNotice = false

    // Preferences that only the phone app uses.
    var hasCompletedOnboarding: Bool { didSet { defaults.set(hasCompletedOnboarding, forKey: "onboarding.done") } }
    var language: AppLanguage { didSet { applyLanguage() } }
    var theme: ThemePreference { didSet { defaults.set(theme.rawValue, forKey: "ui.theme") } }
    var quranFontScale: Double { didSet { defaults.set(quranFontScale, forKey: "quran.fontScale") } }
    var quranTextStyle: QuranTextStyle { didSet { defaults.set(quranTextStyle.rawValue, forKey: "quran.textStyle") } }
    var quranNightMode: Bool { didSet { defaults.set(quranNightMode, forKey: "quran.night") } }
    var translationKey: String? { didSet { defaults.set(translationKey, forKey: "quran.translation") } }
    var tafsirKey: String? { didSet { defaults.set(tafsirKey, forKey: "quran.tafsir") } }
    var reciterID: String { didSet { defaults.set(reciterID, forKey: "quran.reciter") } }
    var dailyQuranGoalPages: Int { didSet { defaults.set(dailyQuranGoalPages, forKey: "quran.dailyGoal") } }
    var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: "ui.haptics"); Haptics.enabled = hapticsEnabled } }
    var liveActivityEnabled: Bool { didSet { defaults.set(liveActivityEnabled, forKey: "ui.liveActivity"); refreshLiveActivity() } }
    var spokenCountdown: Bool { didSet { defaults.set(spokenCountdown, forKey: "a11y.spokenCountdown") } }
    var worshipTrackingEnabled: Bool { didSet { defaults.set(worshipTrackingEnabled, forKey: "worship.enabled") } }

    let content = ContentUpdater()
    let remote = RemoteConfigService()
    let location = LocationService()
    let audio = AudioPlayerService()
    let downloads = DownloadService()
    let assistant = AssistantService()
    let repository = ContentRepository.shared
    let translations = try? TranslationStore()

    private let defaults = UserDefaults.standard
    private let log = Logger(subsystem: "Mihrab", category: "app")
    private var tickTask: Task<Void, Never>?

    static let refreshTaskID: String = (Bundle.main.bundleIdentifier ?? "mihrab") + ".refresh"

    init() {
        settings = SharedStore.shared.settings
        hasCompletedOnboarding = defaults.bool(forKey: "onboarding.done")
        language = AppLanguage(rawValue: defaults.string(forKey: "ui.language") ?? "") ?? .system
        theme = ThemePreference(rawValue: defaults.string(forKey: "ui.theme") ?? "") ?? .system
        quranFontScale = defaults.object(forKey: "quran.fontScale") as? Double ?? 1.0
        quranTextStyle = QuranTextStyle(rawValue: defaults.string(forKey: "quran.textStyle") ?? "") ?? .simple
        quranNightMode = defaults.bool(forKey: "quran.night")
        translationKey = defaults.string(forKey: "quran.translation")
        tafsirKey = defaults.string(forKey: "quran.tafsir")
        reciterID = defaults.string(forKey: "quran.reciter") ?? "alafasy"
        dailyQuranGoalPages = defaults.object(forKey: "quran.dailyGoal") as? Int ?? 4
        hapticsEnabled = defaults.object(forKey: "ui.haptics") as? Bool ?? true
        liveActivityEnabled = defaults.object(forKey: "ui.liveActivity") as? Bool ?? false
        spokenCountdown = defaults.bool(forKey: "a11y.spokenCountdown")
        worshipTrackingEnabled = defaults.object(forKey: "worship.enabled") as? Bool ?? true
        Haptics.enabled = hapticsEnabled
        #if DEBUG
        // UI tests start from a known place without the welcome flow.
        if ProcessInfo.processInfo.arguments.contains("-uitest.skipOnboarding") {
            settings.location = SavedLocation(name: "Riyadh", coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753),
                                              timeZoneID: "Asia/Riyadh", countryCode: "SA", isAutomatic: false)
            hasCompletedOnboarding = true
        }
        #endif
        audio.surahNameProvider = { [weak self] id in
            self?.content.quran?.surahs.first { $0.id == id }?.localizedName ?? "\(id)"
        }
        recompute()
    }

    var reciter: Reciter? { repository.reciters.first { $0.id == reciterID } ?? repository.reciters.first }

    var colorScheme: ColorScheme? {
        switch theme { case .system: return nil; case .light: return .light; case .dark: return .dark }
    }

    var layoutDirection: LayoutDirection {
        if language == .system { return L10n.isRightToLeft ? .rightToLeft : .leftToRight }
        return language.isRightToLeft ? .rightToLeft : .leftToRight
    }

    var hijriToday: HijriDate { settings.hijriCalendar.hijriDate(for: today) }
    var timeZone: TimeZone { settings.location?.timeZone ?? .current }
    var today: CivilDate { CivilDate(now, in: timeZone) }

    // MARK: Lifecycle

    /// Countries whose suggested method was corrected (December 2026): when the saved method is
    /// still the old suggestion, it moves to the country's own authority once. A method the user
    /// picked themselves is left alone.
    private func moveToCorrectedNationalMethod() {
        let key = "methods.national.v2" // l10n-ignore (UserDefaults key)
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        guard let country = settings.location?.countryCode?.uppercased() else { return }
        let old: [String: CalculationMethod] = [
            "DZ": .egyptian, "TN": .egyptian, "MA": .egyptian, "JO": .egyptian, "MY": .egyptian,
            "ID": .singapore, "RU": .muslimWorldLeague, "PT": .muslimWorldLeague,
        ]
        guard let previous = old[country], settings.calculation.method == previous else { return }
        let corrected = CalculationMethod.suggested(forCountryCode: country)
        settings.calculation.method = corrected
        DiagnosticLog.shared.record("settings", "method for \(country) corrected to \(corrected.rawValue)")
    }

    func start() async {
        DiagnosticLog.shared.startSession()
        _ = Connectivity.shared
        moveToCorrectedNationalMethod()
        NotificationService.shared.configure()
        Task { await PrayerAlarmCenter.shared.sync(settings: settings) }
        DiagnosticsService.shared.start()
        startTicking()
        await content.prepare()
        await updateLocationIfTraveling()
        await NotificationService.shared.reschedule(settings: settings)
        refreshLiveActivity()
        WidgetBridge.reload()
        scheduleBackgroundRefresh()
        Task { await refreshFromServer(); await content.checkForUpdates() }
        PushRegistration.requestIfAllowed()
        AnalyticsService.shared.count("app_open")
        DiagnosticLog.shared.record("app", "launch \(AppConfig.appVersion); content \(String(describing: content.state))")
        Task { await AnalyticsService.shared.sendIfDue(settings: settings) }
    }

    func becameActive() async {
        AnalyticsService.shared.count("app_active")
        Task { await AnalyticsService.shared.sendIfDue(settings: settings) }
        now = Date()
        recompute()
        await updateLocationIfTraveling()
        await NotificationService.shared.reschedule(settings: settings)
        await PrayerAlarmCenter.shared.sync(settings: settings)
        refreshLiveActivity()
        await nameOfflinePlace()
        if Date().timeIntervalSince(remote.lastRefresh ?? .distantPast) > 30 * 60 {
            Task { await refreshFromServer(); await content.checkForUpdates() }
        }
    }

    /// An automatic place found without a connection has a provisional name and country; once
    /// online they are looked up. When the method was only the suggestion for the provisional
    /// country, it follows the real one.
    func nameOfflinePlace() async {
        guard defaults.bool(forKey: LocationService.offlineNameKey), Connectivity.shared.isOnline,
              let current = settings.location, current.isAutomatic else { return }
        let c = current.coordinates
        let named = await location.place(for: CLLocation(latitude: c.latitude, longitude: c.longitude), automatic: true)
        guard !defaults.bool(forKey: LocationService.offlineNameKey), settings.location == current else { return }
        var s = settings
        s.location = SavedLocation(name: named.name, coordinates: current.coordinates, timeZoneID: named.timeZoneID,
                                   countryCode: named.countryCode, isAutomatic: true)
        if s.calculation.method == CalculationMethod.suggested(forCountryCode: current.countryCode) {
            s.calculation.method = CalculationMethod.suggested(forCountryCode: named.countryCode)
        }
        settings = s
    }

    /// Settings, announcements, reciters, the official Hijri date and the hadith of the day.
    func refreshFromServer() async {
        await remote.refresh()
        if remote.hijriChanged {
            recompute()
            WidgetBridge.reload()
            await NotificationService.shared.reschedule(settings: settings)
        }
        await DailyHadithService.shared.load()
    }

    private func startTicking() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uitest.tour") { return } // the audits wait for a still screen
        #endif
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                let previousNext = self.moment?.nextTime
                self.now = Date()
                if let previousNext, self.now >= previousNext {
                    self.recompute()
                    self.refreshLiveActivity()
                    WidgetBridge.reload()
                }
            }
        }
    }

    func recompute() {
        moment = ScheduleEngine.moment(at: now, settings: settings)
        polarNotice = settings.location != nil && moment == nil
    }

    private func settingsChanged(old: SharedSettings) {
        // What changes the times is kept in the diagnostics log, so a "wrong time" report shows why.
        let c = settings.calculation, o = old.calculation
        if c.adjustments != o.adjustments {
            DiagnosticLog.shared.record("settings", "adjustments: " + Prayer.allCases.map { "\($0.rawValue) \(c.adjustments[$0])" }.joined(separator: ", "))
        }
        if c.method != o.method { DiagnosticLog.shared.record("settings", "method \(o.method.rawValue) → \(c.method.rawValue)") }
        if c.asr != o.asr { DiagnosticLog.shared.record("settings", "asr \(c.asr.rawValue)") }
        if settings.location != old.location, let loc = settings.location {
            DiagnosticLog.shared.record("settings", String(format: "location %.2f, %.2f %@ (%@)", loc.coordinates.latitude,
                                                            loc.coordinates.longitude, loc.timeZoneID, loc.isAutomatic ? "automatic" : "chosen"))
        }
        recompute()
        WidgetBridge.reload()
        WatchSync.shared.send(settings)
        Task {
            await NotificationService.shared.reschedule(settings: settings)
            await PrayerAlarmCenter.shared.sync(settings: settings)
        }
        refreshLiveActivity()
    }

    /// After a change to the prayer alarm choices: alarms, and the adhan notifications they replace.
    func prayerAlarmsChanged() {
        Task {
            await PrayerAlarmCenter.shared.sync(settings: settings)
            await NotificationService.shared.reschedule(settings: settings)
        }
    }

    private func applyLanguage() {
        defaults.set(language.rawValue, forKey: "ui.language")
        // iOS applies an app's language at launch; this sets the per-app preference.
        if language == .system { defaults.removeObject(forKey: "AppleLanguages") }
        else { defaults.set([language.rawValue], forKey: "AppleLanguages") }
    }

    func updateLocationIfTraveling() async {
        guard settings.travelMode, location.isAuthorized,
              settings.location?.isAutomatic ?? true,
              let place = await location.currentPlace() else { return }
        if LocationService.hasMovedSignificantly(from: settings.location, to: place) {
            var s = settings
            if settings.location == nil {
                s.calculation.method = CalculationMethod.suggested(forCountryCode: place.countryCode)
            }
            s.location = place
            settings = s
        }
    }

    func refreshLiveActivity() {
        guard liveActivityEnabled, let moment else { LiveActivityService.shared.endAll(); return }
        LiveActivityService.shared.update(moment: moment, placeName: settings.location?.name ?? "")
    }

    // MARK: Background refresh

    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        // Shortly after the next local midnight so the 64-notification window rolls forward.
        let next = today.adding(days: 1).startDate(in: timeZone).addingTimeInterval(30 * 60)
        request.earliestBeginDate = next
        do { try BGTaskScheduler.shared.submit(request) } catch { log.info("BG submit: \(error.localizedDescription)") }
    }

    func handleBackgroundRefresh() async {
        scheduleBackgroundRefresh()
        settings = SharedStore.shared.settings
        now = Date()
        await refreshFromServer()
        recompute()
        await NotificationService.shared.reschedule(settings: settings)
        await PrayerAlarmCenter.shared.sync(settings: settings)
        WidgetBridge.reload()
        await content.checkForUpdates()
    }

    // MARK: Data management

    /// Preferences kept outside `SharedSettings` and the properties above (screens store them).
    /// Progress (misbaha sequences, the last ayah read) and privacy choices are not preferences.
    private static let screenPreferenceKeys = [
        "misbaha.sound", "misbaha.haptics", "misbaha.keepAwake", "misbaha.showMeaning", "misbaha.material", // l10n-ignore (UserDefaults keys)
        "misbaha.mode", "misbaha.target", "sounds.enabled", "adhan.lastVoice", "adhan.fullInApp", // l10n-ignore (UserDefaults keys)
        "quran.theme", "qibla.show3D", "qibla.tone", "ui.simpleMode", "ui.stopMotion", "zakat.goldKarat", "zakat.currency", // l10n-ignore (UserDefaults keys)
    ]

    /// Every setting back to how the app first came, keeping the location, the user's records
    /// (prayers, Quran, dhikr, bookmarks), downloads and privacy choices.
    func restoreDefaultSettings() {
        var fresh = SharedSettings()
        if let place = settings.location {
            fresh.location = place
            fresh.calculation.method = CalculationMethod.suggested(forCountryCode: place.countryCode)
        }
        settings = fresh
        language = .system
        theme = .system
        quranFontScale = 1.0
        quranTextStyle = .simple
        quranNightMode = false
        translationKey = nil
        tafsirKey = nil
        reciterID = "alafasy"
        dailyQuranGoalPages = 4
        hapticsEnabled = true
        liveActivityEnabled = false
        spokenCountdown = false
        worshipTrackingEnabled = true
        for key in Self.screenPreferenceKeys { defaults.removeObject(forKey: key) }
        PrayerAlarmCenter.shared.preferences = PrayerAlarmPreferences()
        PrayerAlarmCenter.shared.ramadan = RamadanAlarmPreferences()
        prayerAlarmsChanged()
        DiagnosticLog.shared.record("settings", "restored default settings")
    }

    /// Deletes everything this app stored on the device (and, when sync is on, the synced copies).
    func eraseAllData(modelContext: ModelContextProvider) {
        modelContext.deleteAll()
        for key in defaults.dictionaryRepresentation().keys { defaults.removeObject(forKey: key) }
        SharedStore.shared.settings = SharedSettings()
        try? FileManager.default.removeItem(at: DownloadService.root)
        try? FileManager.default.removeItem(at: TranslationStore.url)
        try? FileManager.default.removeItem(at: ContentRepository.overridesDirectory)
        KeychainStore.remove("assistant.token")
        assistant.clear()
        GroupStore.shared.eraseAll()
        TravelStore.shared.home = nil
        TravelStore.shared.isTravelling = false
        for kind in RitualCounter.Kind.allCases { RitualCounterStore.shared.reset(kind) }
        PrayerAlarmCenter.shared.cancelAll()
        PrayerAlarmCenter.shared.preferences = PrayerAlarmPreferences()
        PrayerAlarmCenter.shared.ramadan = RamadanAlarmPreferences()
        AnalyticsService.shared.resetIdentity()
        DiagnosticLog.shared.clear()
        LiveActivityService.shared.endAll()
        UNUserNotificationCenterBridge.removeAll()
        settings = SharedSettings()
        hasCompletedOnboarding = false
    }
}

import SwiftData
import UserNotifications

/// Wraps model deletion so `AppModel` doesn't hold a ModelContext.
struct ModelContextProvider {
    let context: ModelContext
    func deleteAll() {
        try? context.delete(model: PrayerLog.self)
        try? context.delete(model: VoluntaryLog.self)
        try? context.delete(model: FastLog.self)
        try? context.delete(model: QuranSession.self)
        try? context.delete(model: QuranBookmark.self)
        try? context.delete(model: ReadingHistory.self)
        try? context.delete(model: KhatmaPlan.self)
        try? context.delete(model: DhikrLog.self)
        try? context.delete(model: DhikrGoal.self)
        try? context.delete(model: RoutineLog.self)
        try? context.delete(model: HifzItem.self)
        try? context.save()
    }
}

enum UNUserNotificationCenterBridge {
    static func removeAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}
