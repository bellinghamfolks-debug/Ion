import SwiftUI
import CoreText
import PrayerKit

/// Colours, type and spacing. Colours adapt to light/dark mode and to "Increase Contrast".
enum Theme {
    static let accent = Color("AccentColor")
    static let gold = Color("Gold")

    static let spacing: CGFloat = 16
    static let corner: CGFloat = 20

    /// Background gradient that follows the time of day (dawn, day, sunset, night).
    static func periodGradient(for prayer: Prayer?, scheme: ColorScheme) -> LinearGradient {
        let colors: [Color]
        switch prayer {
        case .fajr?:
            colors = scheme == .dark ? [Color(hex: 0x1B2340), Color(hex: 0x3B3F6B)] : [Color(hex: 0x6D7FB8), Color(hex: 0xF3C9A6)]
        case .sunrise?, .dhuhr?:
            colors = scheme == .dark ? [Color(hex: 0x0E3B4A), Color(hex: 0x16606F)] : [Color(hex: 0x4FA3C7), Color(hex: 0xBFE6F2)]
        case .asr?:
            colors = scheme == .dark ? [Color(hex: 0x3A2A12), Color(hex: 0x6B4A1E)] : [Color(hex: 0xE2A75C), Color(hex: 0xF7DDB0)]
        case .maghrib?:
            colors = scheme == .dark ? [Color(hex: 0x3B1C32), Color(hex: 0x6A2C3E)] : [Color(hex: 0xD9725B), Color(hex: 0x7A4E8C)]
        case .isha?, nil:
            colors = [Color(hex: 0x0B1026), Color(hex: 0x1D2552)]
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    /// Text on top of a period gradient is always light, with enough contrast on every gradient.
    static func onGradient(_ prayer: Prayer?, scheme: ColorScheme) -> Color {
        switch prayer {
        case .sunrise?, .dhuhr?, .asr?: return scheme == .dark ? .white : Color(hex: 0x10202A)
        default: return .white
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Registers fonts shipped in Resources/Fonts (for example Amiri Quran, SIL Open Font License).
enum FontRegistry {
    static let quranFontName = "Amiri Quran"
    static private(set) var hasQuranFont = false

    static func registerBundledFonts() {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? [])
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        hasQuranFont = UIFont(name: quranFontName, size: 12) != nil
    }

    /// Quran font scaled with Dynamic Type, multiplied by the reader's own size setting.
    static func quran(scale: Double, relativeTo style: Font.TextStyle = .title2) -> Font {
        let base = UIFont.preferredFont(forTextStyle: style == .title2 ? .title2 : .body).pointSize * scale * 1.25
        if hasQuranFont { return .custom(quranFontName, size: base, relativeTo: style) }
        return .system(size: base, weight: .regular, design: .serif)
    }
}
