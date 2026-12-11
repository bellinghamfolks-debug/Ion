import Foundation
import PrayerKit

public enum L10n {
    /// Localized string from the bundle's Localizable.strings.
    public static func t(_ key: String) -> String {
        NSLocalizedString(key, bundle: .main, comment: "")
    }

    public static func t(_ key: String, _ args: CVarArg...) -> String {
        String(format: NSLocalizedString(key, bundle: .main, comment: ""), locale: Locale.current, arguments: args)
    }

    public static var isArabic: Bool {
        (Locale.preferredLanguages.first ?? "ar").hasPrefix("ar") ||
        Bundle.main.preferredLocalizations.first == "ar"
    }
}

public extension Prayer {
    var localizedName: String { L10n.t("prayer.\(rawValue)") }
    var symbolName: String {
        switch self {
        case .fajr: return "sun.haze"
        case .sunrise: return "sunrise"
        case .dhuhr: return "sun.max"
        case .asr: return "sun.min"
        case .maghrib: return "sunset"
        case .isha: return "moon.stars"
        }
    }
}

public enum TimeText {
    /// Formats a time in the place's time zone, honouring the user's 12/24-hour and numeral choices.
    public static func time(_ date: Date, zone: TimeZone, settings: SharedSettings) -> String {
        let f = DateFormatter()
        f.timeZone = zone
        f.locale = locale(for: settings)
        if let use24 = settings.use24HourClock {
            f.dateFormat = use24 ? "HH:mm" : "h:mm a"
        } else {
            f.timeStyle = .short
            f.dateStyle = .none
        }
        return f.string(from: date)
    }

    public static func gregorianDate(_ date: Date, zone: TimeZone, settings: SharedSettings, style: DateFormatter.Style = .long) -> String {
        let f = DateFormatter()
        // The Saudi Arabic locale defaults to the Hijri calendar; this line is the Gregorian date.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        f.calendar = calendar
        f.timeZone = zone
        f.locale = locale(for: settings)
        f.dateStyle = style
        f.timeStyle = .none
        return f.string(from: date)
    }

    public static func hijri(_ h: HijriDate, settings: SharedSettings) -> String {
        let arabic = L10n.isArabic
        let day = number(h.day, settings: settings)
        let year = number(h.year, settings: settings)
        let month = HijriCalendar.monthName(h.month, arabic: arabic)
        return arabic ? "\(day) \(month) \(year) هـ" : "\(day) \(month) \(year) AH"
    }

    public static func number(_ n: Int, settings: SharedSettings) -> String {
        let f = NumberFormatter()
        f.locale = locale(for: settings)
        f.usesGroupingSeparator = false
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    /// "2 h 15 min" style text for VoiceOver and spoken countdowns.
    public static func spokenDuration(_ interval: TimeInterval) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = interval >= 3600 ? [.hour, .minute] : [.minute]
        f.unitsStyle = .full
        f.calendar?.locale = Locale.current
        return f.string(from: max(60, interval)) ?? ""
    }

    public static func locale(for settings: SharedSettings) -> Locale {
        let base = L10n.isArabic ? "ar" : "en"
        switch settings.numerals {
        case .automatic: return Locale(identifier: base == "ar" ? "ar_SA" : "en_US_POSIX")
        case .western: return Locale(identifier: base == "ar" ? "ar_SA@numbers=latn" : "en_US_POSIX")
        case .arabicIndic: return Locale(identifier: base == "ar" ? "ar_SA@numbers=arab" : "en_US@numbers=arab")
        }
    }
}
