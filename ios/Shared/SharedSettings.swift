import Foundation
import PrayerKit

/// The saved place used for calculations.
public struct SavedLocation: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var coordinates: Coordinates
    public var timeZoneID: String
    public var countryCode: String?
    /// True when the place came from GPS; false when chosen manually.
    public var isAutomatic: Bool

    public init(name: String, coordinates: Coordinates, timeZoneID: String, countryCode: String?, isAutomatic: Bool) {
        self.name = name
        self.coordinates = coordinates
        self.timeZoneID = timeZoneID
        self.countryCode = countryCode
        self.isAutomatic = isAutomatic
    }

    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

public enum AppLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case system, arabic = "ar", english = "en", urdu = "ur", indonesian = "id", turkish = "tr", bengali = "bn", persian = "fa"
    public var id: String { rawValue }

    /// The language's name in that language.
    public var endonym: String {
        switch self {
        case .system: return ""
        case .arabic: return "العربية"
        case .english: return "English"
        case .urdu: return "اردو"
        case .indonesian: return "Bahasa Indonesia"
        case .turkish: return "Türkçe"
        case .bengali: return "বাংলা"
        case .persian: return "فارسی"
        }
    }

    public var isRightToLeft: Bool { [.arabic, .urdu, .persian].contains(self) }
}

public enum ThemePreference: String, Codable, Sendable, CaseIterable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }
}

public enum NumeralStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case automatic, western, arabicIndic
    public var id: String { rawValue }
}

/// Settings shared by the app, widgets and the watch through the App Group.
/// Everything here is non-sensitive and stays on device (plus the user's own iCloud if enabled).
public struct SharedSettings: Codable, Sendable, Equatable {
    public var location: SavedLocation?
    public var calculation = CalculationSettings()
    public var hijriAdjustment = 0
    public var use24HourClock: Bool? = nil
    public var numerals: NumeralStyle = .automatic
    public var reminders = ReminderPreferences()
    /// When true the app follows the device location and switches time zone automatically.
    public var travelMode = true
    public var showImsak = true
    public var showMidnightAndLastThird = true
    public var schemaVersion = 1

    public init() {}

    /// The official date in the user's country (moon-sighting announcement, from the server)
    /// plus the user's own adjustment.
    public var hijriCalendar: HijriCalendar {
        HijriCalendar(adjustmentDays: SharedStore.shared.officialHijriOffset(country: location?.countryCode) + hijriAdjustment)
    }
}

/// Reads and writes `SharedSettings` in the App Group container.
public final class SharedStore: @unchecked Sendable {
    public static let shared = SharedStore()

    public static var appGroupID: String {
        (Bundle.main.object(forInfoDictionaryKey: "MihrabAppGroup") as? String) ?? "group.com.yourcompany.mihrab"
    }

    private let defaults: UserDefaults
    private let settingsKey = "shared.settings.v1"
    private let officialHijriKey = "hijri.official.v1"

    /// Official Hijri offset for a country, as announced (moon sighting) and published by the server.
    public func officialHijriOffset(country: String?) -> Int {
        guard let table = defaults.dictionary(forKey: officialHijriKey) else { return 0 }
        if let country, let value = (table["countries"] as? [String: Int])?[country.uppercased()] { return value }
        return table["default"] as? Int ?? 0
    }

    /// Saves the server's table; returns true when it changed.
    @discardableResult
    public func setOfficialHijri(default value: Int, countries: [String: Int]) -> Bool {
        let table: [String: Any] = ["default": max(-2, min(2, value)), "countries": countries.mapValues { max(-2, min(2, $0)) }]
        let old = defaults.dictionary(forKey: officialHijriKey)
        if let old, (old["default"] as? Int) == (table["default"] as? Int),
           (old["countries"] as? [String: Int]) == (table["countries"] as? [String: Int]) { return false }
        defaults.set(table, forKey: officialHijriKey)
        return true
    }
    private let lock = NSLock()

    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? UserDefaults(suiteName: SharedStore.appGroupID) ?? .standard
    }

    public var settings: SharedSettings {
        get {
            lock.lock(); defer { lock.unlock() }
            guard let data = defaults.data(forKey: settingsKey),
                  let value = try? JSONDecoder().decode(SharedSettings.self, from: data) else { return SharedSettings() }
            return value
        }
        set {
            lock.lock(); defer { lock.unlock() }
            if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: settingsKey) }
        }
    }

    public func update(_ change: (inout SharedSettings) -> Void) {
        var s = settings
        change(&s)
        settings = s
    }

    /// Small values the widgets show (today's progress) without opening SwiftData.
    public func set(_ value: Int, for key: String) { defaults.set(value, forKey: key) }
    public func int(for key: String) -> Int { defaults.integer(forKey: key) }
    public func set(_ value: String?, for key: String) { defaults.set(value, forKey: key) }
    public func string(for key: String) -> String? { defaults.string(forKey: key) }

    /// Container URL shared with extensions (sounds, small caches).
    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }
}

public enum SharedKeys {
    public static let prayersLoggedToday = "widget.prayersLoggedToday"
    public static let prayersLoggedDay = "widget.prayersLoggedDay"
    public static let dailyAyahText = "widget.dailyAyahText"
    public static let dailyAyahRef = "widget.dailyAyahRef"
}
