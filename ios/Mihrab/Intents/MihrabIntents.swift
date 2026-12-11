import AppIntents
import Foundation
import PrayerKit

/// Siri, Shortcuts and Spotlight actions. They read the same shared settings as the app and
/// widgets, so answers match what the user sees on screen.

struct NextPrayerIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.nextPrayer.title"
    static let description = IntentDescription("intent.nextPrayer.description")

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let settings = SharedStore.shared.settings
        guard let moment = ScheduleEngine.moment(at: Date(), settings: settings), let loc = settings.location else {
            return .result(value: "", dialog: IntentDialog(stringLiteral: L10n.t("intent.noLocation")))
        }
        let time = TimeText.time(moment.nextTime, zone: loc.timeZone, settings: settings)
        let remaining = TimeText.spokenDuration(moment.nextTime.timeIntervalSinceNow)
        let text = L10n.t("intent.nextPrayer.answer", moment.next.localizedName, time, remaining)
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

struct TodayPrayerTimesIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.todayTimes.title"
    static let description = IntentDescription("intent.todayTimes.description")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = SharedStore.shared.settings
        guard let loc = settings.location,
              let times = ScheduleEngine.times(for: CivilDate(Date(), in: loc.timeZone), settings: settings) else {
            return .result(dialog: IntentDialog(stringLiteral: L10n.t("intent.noLocation")))
        }
        let lines = Prayer.allCases.map { p in
            "\(p.localizedName) \(TimeText.time(times.time(for: p), zone: loc.timeZone, settings: settings))"
        }
        return .result(dialog: IntentDialog(stringLiteral: lines.joined(separator: "، ")))
    }
}

struct OpenQiblaIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.qibla.title"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.go(.qibla)
        return .result()
    }
}

struct OpenTasbeehIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.tasbeeh.title"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.go(.tasbeeh)
        return .result()
    }
}

enum AdhkarTime: String, AppEnum {
    case morning, evening, sleep, afterPrayer
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "intent.adhkarTime"
    static let caseDisplayRepresentations: [AdhkarTime: DisplayRepresentation] = [
        .morning: "adhkar.morning", .evening: "adhkar.evening", .sleep: "adhkar.sleep", .afterPrayer: "adhkar.afterPrayer"
    ]
}

struct OpenAdhkarIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.adhkar.title"
    static let openAppWhenRun = true
    @Parameter(title: "intent.adhkarTime") var time: AdhkarTime

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.go(.adhkar(time.rawValue))
        return .result()
    }
}

struct OpenSurahIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.surah.title"
    static let openAppWhenRun = true
    @Parameter(title: "intent.surahNumber", inclusiveRange: (1, 114)) var surah: Int

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.go(.surah(surah, ayah: nil))
        return .result()
    }
}

struct ContinueReadingIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.continueReading.title"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let s = UserDefaults.standard.integer(forKey: "quran.lastSurah")
        let a = UserDefaults.standard.integer(forKey: "quran.lastAyah")
        AppRouter.shared.go(.surah(max(1, s), ayah: a > 0 ? a : nil))
        return .result()
    }
}

struct MihrabShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextPrayerIntent(),
                    phrases: ["متى الصلاة القادمة في \(.applicationName)", "What's the next prayer in \(.applicationName)",
                              "Next prayer \(.applicationName)"],
                    shortTitle: "intent.nextPrayer.short", systemImageName: "clock")
        AppShortcut(intent: TodayPrayerTimesIntent(),
                    phrases: ["مواقيت الصلاة اليوم في \(.applicationName)", "Today's prayer times in \(.applicationName)"],
                    shortTitle: "intent.todayTimes.short", systemImageName: "list.bullet")
        AppShortcut(intent: OpenQiblaIntent(),
                    phrases: ["افتح القبلة في \(.applicationName)", "Find the qibla with \(.applicationName)"],
                    shortTitle: "intent.qibla.short", systemImageName: "location.north.line")
        AppShortcut(intent: OpenAdhkarIntent(),
                    phrases: ["افتح الأذكار في \(.applicationName)", "Open adhkar in \(.applicationName)"],
                    shortTitle: "intent.adhkar.short", systemImageName: "sun.and.horizon")
        AppShortcut(intent: OpenTasbeehIntent(),
                    phrases: ["افتح المسبحة في \(.applicationName)", "Open tasbeeh in \(.applicationName)"],
                    shortTitle: "intent.tasbeeh.short", systemImageName: "circle.grid.cross")
        AppShortcut(intent: ContinueReadingIntent(),
                    phrases: ["أكمل القراءة في \(.applicationName)", "Continue reading Quran in \(.applicationName)"],
                    shortTitle: "intent.continueReading.short", systemImageName: "book")
    }
}
