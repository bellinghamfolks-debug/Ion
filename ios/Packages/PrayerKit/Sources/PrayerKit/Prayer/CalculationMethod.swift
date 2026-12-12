import Foundation

/// The five daily prayers plus sunrise, in chronological order.
public enum Prayer: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha

    public var id: String { rawValue }

    /// Sunrise is not a prayer; it marks the end of the Fajr window.
    public var isObligatory: Bool { self != .sunrise }

    public static var obligatory: [Prayer] { [.fajr, .dhuhr, .asr, .maghrib, .isha] }
}

/// How the Isha time is determined by a method.
public enum IshaRule: Codable, Sendable, Equatable {
    /// Sun depression angle below the horizon, in degrees.
    case angle(Double)
    /// Fixed minutes after Maghrib, with an optional different value during Ramadan.
    case minutesAfterMaghrib(Int, ramadan: Int?)
}

/// How the Maghrib time is determined by a method.
public enum MaghribRule: Codable, Sendable, Equatable {
    case sunset
    case angle(Double)
}

/// Raw astronomical parameters of a calculation method.
public struct MethodParameters: Codable, Sendable, Equatable {
    public var fajrAngle: Double
    public var isha: IshaRule
    public var maghrib: MaghribRule
    /// Minutes added to the astronomical midday by the method itself (0 for most methods).
    public var dhuhrMinutes: Int
    /// Minutes the authority itself adds to the astronomical times (precaution, "ihtiyat"),
    /// e.g. Diyanet: sunrise −7, Dhuhr +5, Asr +4, Maghrib +7. Applied before Isha is counted
    /// from Maghrib. Separate from the user's own adjustments. Optional so saved settings decode.
    public var offsets: PrayerAdjustments?

    public init(fajrAngle: Double, isha: IshaRule, maghrib: MaghribRule = .sunset, dhuhrMinutes: Int = 0,
                offsets: PrayerAdjustments? = nil) {
        self.fajrAngle = fajrAngle
        self.isha = isha
        self.maghrib = maghrib
        self.dhuhrMinutes = dhuhrMinutes
        self.offsets = offsets
    }
}

/// Internationally used prayer-time calculation methods.
///
/// Angles follow the parameters published by each authority. Umm Al-Qura uses
/// 18.5 degrees for Fajr and 90 minutes after Maghrib for Isha (120 minutes in Ramadan).
public enum CalculationMethod: String, CaseIterable, Codable, Sendable, Identifiable {
    case ummAlQura
    case muslimWorldLeague
    case isna
    case egyptian
    case karachi
    case dubai
    case kuwait
    case qatar
    case singapore
    case turkey
    case tehran
    case france
    case morocco
    case algeria
    case tunisia
    case jordan
    case gulf
    case malaysia
    case indonesia
    case russia
    case portugal
    case jafari
    case custom

    public var id: String { rawValue }

    public var parameters: MethodParameters {
        switch self {
        case .ummAlQura:         return MethodParameters(fajrAngle: 18.5, isha: .minutesAfterMaghrib(90, ramadan: 120))
        case .muslimWorldLeague: return MethodParameters(fajrAngle: 18, isha: .angle(17))
        case .isna:              return MethodParameters(fajrAngle: 15, isha: .angle(15))
        case .egyptian:          return MethodParameters(fajrAngle: 19.5, isha: .angle(17.5))
        case .karachi:           return MethodParameters(fajrAngle: 18, isha: .angle(18))
        case .dubai:             return MethodParameters(fajrAngle: 18.2, isha: .angle(18.2),
                                                         offsets: PrayerAdjustments(dhuhr: 3, maghrib: 3))
        case .kuwait:            return MethodParameters(fajrAngle: 18, isha: .angle(17.5))
        case .qatar:             return MethodParameters(fajrAngle: 18, isha: .minutesAfterMaghrib(90, ramadan: nil))
        case .singapore:         return MethodParameters(fajrAngle: 20, isha: .angle(18))
        case .turkey:            return MethodParameters(fajrAngle: 18, isha: .angle(17),
                                                         offsets: PrayerAdjustments(sunrise: -7, dhuhr: 5, asr: 4, maghrib: 7))
        case .tehran:            return MethodParameters(fajrAngle: 17.7, isha: .angle(14), maghrib: .angle(4.5))
        case .france:            return MethodParameters(fajrAngle: 12, isha: .angle(12))
        case .morocco:           return MethodParameters(fajrAngle: 19, isha: .angle(17),
                                                         offsets: PrayerAdjustments(dhuhr: 5, maghrib: 5))
        case .algeria:           return MethodParameters(fajrAngle: 18, isha: .angle(17))
        case .tunisia:           return MethodParameters(fajrAngle: 18, isha: .angle(18))
        case .jordan:            return MethodParameters(fajrAngle: 18, isha: .angle(18), offsets: PrayerAdjustments(maghrib: 5))
        case .gulf:              return MethodParameters(fajrAngle: 19.5, isha: .minutesAfterMaghrib(90, ramadan: nil))
        case .malaysia:          return MethodParameters(fajrAngle: 20, isha: .angle(18))
        case .indonesia:         return MethodParameters(fajrAngle: 20, isha: .angle(18))
        case .russia:            return MethodParameters(fajrAngle: 16, isha: .angle(15))
        case .portugal:          return MethodParameters(fajrAngle: 18, isha: .minutesAfterMaghrib(77, ramadan: nil),
                                                         offsets: PrayerAdjustments(dhuhr: 5, maghrib: 3))
        case .jafari:            return MethodParameters(fajrAngle: 16, isha: .angle(14), maghrib: .angle(4))
        case .custom:            return MethodParameters(fajrAngle: 18, isha: .angle(17))
        }
    }

    /// A sensible default for a country (ISO 3166-1 alpha-2), used during onboarding.
    /// The user can always change it.
    public static func suggested(forCountryCode code: String?) -> CalculationMethod {
        switch code?.uppercased() {
        case "SA", "YE", "BH", "OM": return .ummAlQura
        case "AE": return .dubai
        case "KW": return .kuwait
        case "QA": return .qatar
        case "EG", "SD", "LY", "SY", "LB", "IQ", "PS": return .egyptian
        case "JO": return .jordan
        case "DZ": return .algeria
        case "TN": return .tunisia
        case "MA": return .morocco
        case "PK", "IN", "BD", "AF": return .karachi
        case "US", "CA": return .isna
        case "SG", "BN": return .singapore
        case "MY": return .malaysia
        case "ID": return .indonesia
        case "TR": return .turkey
        case "IR": return .tehran
        case "FR": return .france
        case "RU": return .russia
        case "PT": return .portugal
        default: return .muslimWorldLeague
        }
    }
}

/// The juristic rule for the start of Asr.
public enum AsrJuristic: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Shafi'i, Maliki, Hanbali: shadow equals object length (plus noon shadow).
    case standard
    /// Hanafi: shadow equals twice the object length (plus noon shadow).
    case hanafi

    public var id: String { rawValue }
    public var shadowFactor: Double { self == .standard ? 1 : 2 }
}

/// How Fajr and Isha are estimated where twilight never fully ends (high latitudes).
public enum HighLatitudeRule: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Use the plain astronomical result; may be undefined in summer at high latitudes.
    case none
    /// Fajr no earlier than half the night before sunrise, Isha no later than half after sunset.
    case middleOfNight
    /// One seventh of the night.
    case seventhOfNight
    /// Portion of the night equal to angle / 60.
    case twilightAngle

    public var id: String { rawValue }
}

/// Per-time manual adjustments in minutes (positive is later).
public struct PrayerAdjustments: Codable, Sendable, Equatable {
    public var fajr: Int
    public var sunrise: Int
    public var dhuhr: Int
    public var asr: Int
    public var maghrib: Int
    public var isha: Int

    public init(fajr: Int = 0, sunrise: Int = 0, dhuhr: Int = 0, asr: Int = 0, maghrib: Int = 0, isha: Int = 0) {
        self.fajr = fajr; self.sunrise = sunrise; self.dhuhr = dhuhr
        self.asr = asr; self.maghrib = maghrib; self.isha = isha
    }

    public subscript(prayer: Prayer) -> Int {
        get {
            switch prayer {
            case .fajr: return fajr
            case .sunrise: return sunrise
            case .dhuhr: return dhuhr
            case .asr: return asr
            case .maghrib: return maghrib
            case .isha: return isha
            }
        }
        set {
            switch prayer {
            case .fajr: fajr = newValue
            case .sunrise: sunrise = newValue
            case .dhuhr: dhuhr = newValue
            case .asr: asr = newValue
            case .maghrib: maghrib = newValue
            case .isha: isha = newValue
            }
        }
    }
}

/// Everything the calculator needs besides the place and the date.
public struct CalculationSettings: Codable, Sendable, Equatable {
    public var method: CalculationMethod
    /// Used only when `method == .custom`.
    public var customParameters: MethodParameters
    public var asr: AsrJuristic
    public var highLatitudeRule: HighLatitudeRule
    public var adjustments: PrayerAdjustments
    /// Imsak, shown before Fajr (commonly 10 minutes).
    public var imsakMinutesBeforeFajr: Int

    public init(method: CalculationMethod = .ummAlQura,
                customParameters: MethodParameters = CalculationMethod.custom.parameters,
                asr: AsrJuristic = .standard,
                highLatitudeRule: HighLatitudeRule = .middleOfNight,
                adjustments: PrayerAdjustments = PrayerAdjustments(),
                imsakMinutesBeforeFajr: Int = 10) {
        self.method = method
        self.customParameters = customParameters
        self.asr = asr
        self.highLatitudeRule = highLatitudeRule
        self.adjustments = adjustments
        self.imsakMinutesBeforeFajr = imsakMinutesBeforeFajr
    }

    public var effectiveParameters: MethodParameters {
        method == .custom ? customParameters : method.parameters
    }
}
