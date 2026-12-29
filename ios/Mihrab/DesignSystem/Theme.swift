import SwiftUI
import CoreText
import PrayerKit

/// Colours, type and spacing for the app. The colour values live in `MihrabPalette`
/// (shared with widgets and the watch); this adds the app-only pieces.
enum Theme {
    /// Interactive tint: deep gold leaf by day, bright gold by night (meets 4.5:1 on both canvases).
    static let accent = MihrabPalette.goldAdaptive
    static let gold = MihrabPalette.gold

    static let spacing: CGFloat = 16
    static let corner: CGFloat = 22
    static let cornerSmall: CGFloat = 14

    /// Background for a prayer period, from the same sky model the home screen animates.
    static func periodGradient(for prayer: Prayer?, scheme: ColorScheme) -> LinearGradient {
        let sky = SkyModel.representative(prayer)
        return LinearGradient(colors: [sky.zenith.color, sky.zenith.mix(sky.horizon, 0.5).color, sky.horizon.color],
                              startPoint: .top, endPoint: .bottom)
    }

    /// Text over a period gradient, chosen by the sky's luminance.
    static func onGradient(_ prayer: Prayer?, scheme: ColorScheme) -> Color {
        SkyModel.representative(prayer).foreground
    }

    // MARK: Type
    /// Display type: a square Kufi, the script of carved stone and tile, for names and headings.
    /// Reading text stays in the system face. Sizes follow Dynamic Type.
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold, relativeTo style: Font.TextStyle? = nil) -> Font {
        let textStyle: Font.TextStyle
        switch size {
        case 32...: textStyle = .largeTitle
        case 26..<32: textStyle = .title
        case 21..<26: textStyle = .title2
        case 19..<21: textStyle = .title3
        default: textStyle = .headline
        }
        guard FontRegistry.hasKufi else { return .system(style ?? textStyle, design: .serif).weight(weight).leading(.tight) }
        return .custom(FontRegistry.kufiName, size: size, relativeTo: style ?? textStyle).weight(weight)
    }

    static let title = display(25, weight: .semibold, relativeTo: .title2)
    static let headline = display(18, weight: .semibold, relativeTo: .headline)
    /// The name of a band of rows.
    static let band = display(20, weight: .bold, relativeTo: .title3)
    static let numerals = Font.system(.largeTitle, design: .serif).monospacedDigit().weight(.semibold)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) { self.init(rgb: hex, opacity: opacity) }
}

/// Registers fonts shipped in Resources/Fonts (for example Amiri Quran, SIL Open Font License).
enum FontRegistry {
    static let quranFontName = "Amiri Quran"
    static private(set) var hasQuranFont = false
    static let kufiName = "Reem Kufi"
    /// Reem Kufi (SIL Open Font License) covers every interface language but Bengali.
    static private(set) var hasKufi = false

    static func registerBundledFonts() {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? [])
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        hasQuranFont = UIFont(name: quranFontName, size: 12) != nil
        hasKufi = L10n.languageCode != "bn" && !UIFont.fontNames(forFamilyName: kufiName).isEmpty
    }

    /// The same Kufi for UIKit's navigation bar.
    static func kufi(_ style: UIFont.TextStyle, size: CGFloat, weight: UIFont.Weight) -> UIFont {
        guard hasKufi else {
            let base = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: style).pointSize, weight: weight)
            return UIFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: base.pointSize)
        }
        let descriptor = UIFontDescriptor(fontAttributes: [.family: kufiName, .traits: [UIFontDescriptor.TraitKey.weight: weight]])
        return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: size), maximumPointSize: size * 1.6)
    }

    /// Quran font scaled with Dynamic Type, multiplied by the reader's own size setting.
    static func quran(scale: Double, relativeTo style: Font.TextStyle = .title2) -> Font {
        // The style's size at the usual setting; `relativeTo` alone grows it, once.
        let base = (style == .title2 ? 22 : 17) * scale * 1.25
        if hasQuranFont { return .custom(quranFontName, size: base, relativeTo: style) }
        return .system(size: UIFontMetrics(forTextStyle: style == .title2 ? .title2 : .body).scaledValue(for: base), weight: .regular, design: .serif)
    }

    /// Calligraphic Arabic for titles (surah names, dhikr phrases): the Quran font when present.
    static func calligraphy(size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        if hasQuranFont { return .custom(quranFontName, size: size, relativeTo: style) }
        return .system(style, design: .serif).weight(.medium)
    }
}
