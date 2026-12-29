import Foundation
import PrayerKit

public enum L10n {
    /// Localized string from the bundle's Localizable.strings.
    public static func t(_ key: String) -> String {
        NSLocalizedString(key, bundle: .main, comment: "")
    }

    public static func t(_ key: String, _ args: CVarArg...) -> String {
        let text = String(format: NSLocalizedString(key, bundle: .main, comment: ""), locale: Locale.current, arguments: args)
        return isArabic ? CountedNoun.arabic(text) : text
    }

    public static var isArabic: Bool { languageCode == "ar" }

    /// The language the interface is shown in (one of the app's localizations).
    public static var languageCode: String { Bundle.main.preferredLocalizations.first ?? "ar" }

    /// Arabic, Urdu and Persian read right to left.
    public static var isRightToLeft: Bool { ["ar", "ur", "fa"].contains(languageCode) }
    /// A speech voice for the interface language.
    public static var speechLanguage: String {
        ["ar": "ar-SA", "ur": "ur-PK", "fa": "fa-IR", "id": "id-ID", "tr": "tr-TR", "bn": "bn-IN"][languageCode] ?? "en-US"
    }
}

public extension PrayerAdjustments {
    var isZero: Bool { Prayer.allCases.allSatisfy { self[$0] == 0 } }

    /// "Maghrib +5 min, Fajr +3 min" in the interface language; empty when nothing is adjusted.
    var summary: String {
        let parts = Prayer.allCases.filter { self[$0] != 0 }
            .map { "\($0.localizedName) \(L10n.t("settings.minutesSigned", self[$0]))" }
        return parts.joined(separator: L10n.isRightToLeft ? "، " : ", ")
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
        let day = number(h.day, settings: settings)
        let year = number(h.year, settings: settings)
        return L10n.t("hijri.format", day, hijriMonth(h.month), year)
    }

    /// The Hijri month's name in the interface language.
    public static func hijriMonth(_ month: Int) -> String {
        let key = "hijri.month.\(month)"
        let name = L10n.t(key)
        return name == key ? HijriCalendar.monthName(month, arabic: L10n.isArabic) : name
    }

    public static func number(_ n: Int, settings: SharedSettings) -> String {
        let f = NumberFormatter()
        f.locale = locale(for: settings)
        f.usesGroupingSeparator = false
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    /// "2 h 15 min" style text for VoiceOver and spoken countdowns.
    public static func spokenDuration(_ interval: TimeInterval, settings: SharedSettings? = nil) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = interval >= 3600 ? [.hour, .minute] : [.minute]
        f.unitsStyle = .full
        // The formatter has no calendar of its own; give it one in the app's language so the
        // spoken words match the interface (and VoiceOver's voice) rather than the system's.
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = settings.map(locale(for:)) ?? Locale(identifier: L10n.languageCode) // on screen, in the chosen digits
        f.calendar = calendar
        return f.string(from: max(60, interval)) ?? ""
    }

    public static func locale(for settings: SharedSettings) -> Locale {
        let code = L10n.languageCode
        // Each interface language formats dates and numbers its own way (Urdu and Persian
        // digits, Bengali digits); "western" and "Arabic-Indic" override the digits only.
        let base: String
        switch code {
        case "ar": base = "ar_SA"
        case "ur": base = "ur_PK"
        case "fa": base = "fa_IR"
        case "id": base = "id_ID"
        case "tr": base = "tr_TR"
        case "bn": base = "bn_BD"
        default: base = "en_US_POSIX"
        }
        switch settings.numerals {
        case .automatic: return Locale(identifier: base)
        case .western: return Locale(identifier: base + "@numbers=latn")
        case .arabicIndic: return Locale(identifier: (base == "en_US_POSIX" ? "en_US" : base) + "@numbers=arab")
        }
    }
}
