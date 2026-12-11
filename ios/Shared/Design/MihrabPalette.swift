import SwiftUI

/// Mihrab's colour system, drawn from Islamic art and from the sky over the day:
/// lapis and Iznik turquoise from tilework, gold leaf from illumination, parchment and
/// ink from manuscripts, emerald and terracotta from architecture.
///
/// Every colour is defined once here and shared by the app, the widgets and the watch.
public enum MihrabPalette {
    // Manuscript and architecture
    public static let ink = Color(rgb: 0x10151F)
    public static let night = Color(rgb: 0x070B1A)
    public static let lapis = Color(rgb: 0x1C3478)
    public static let lapisDeep = Color(rgb: 0x111F4D)
    public static let turquoise = Color(rgb: 0x1E8C8A)
    public static let turquoiseLight = Color(rgb: 0x5CC4B8)
    public static let emerald = Color(rgb: 0x0E5A47)
    public static let emeraldLight = Color(rgb: 0x2E8B6E)
    public static let terracotta = Color(rgb: 0xB5573B)
    public static let iznikRed = Color(rgb: 0xB23A2E)
    public static let sand = Color(rgb: 0xE9DCC3)
    public static let parchment = Color(rgb: 0xF3E8D2)
    public static let parchmentDeep = Color(rgb: 0xE4D3B0)
    public static let ivory = Color(rgb: 0xFBF7EE)

    // Gold leaf: three tones so ornaments read as metal rather than flat yellow.
    public static let goldLight = Color(rgb: 0xF1DCA6)
    public static let gold = Color(rgb: 0xC9A45C)
    public static let goldDeep = Color(rgb: 0x8E6B2E)

    /// Gold leaf as a gradient, used for hairlines, ornaments and the compass.
    public static var goldLeaf: LinearGradient {
        LinearGradient(colors: [goldLight, gold, goldDeep, gold, goldLight],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    public static var goldLeafAngular: AngularGradient {
        AngularGradient(colors: [goldLight, gold, goldDeep, gold, goldLight, gold, goldDeep, goldLight],
                        center: .center)
    }

    /// Each tab keeps its own colour while sharing the same ornaments and type.
    public enum Section {
        case home, prayer, quran, worship, more

        public var tint: Color {
            switch self {
            case .home: return MihrabPalette.gold
            case .prayer: return MihrabPalette.lapisAdaptive
            case .quran: return MihrabPalette.emeraldAdaptive
            case .worship: return MihrabPalette.turquoise
            case .more: return MihrabPalette.terracotta
            }
        }
    }

    /// Lapis is too dark on a dark background; these lighten in dark mode.
    public static let lapisAdaptive = Color(light: 0x1C3478, dark: 0x8FA6E8)
    public static let emeraldAdaptive = Color(light: 0x0E5A47, dark: 0x5FC5A2)
    public static let goldAdaptive = Color(light: 0x8E6B2E, dark: 0xE2C27F)

    /// App surfaces: warm ivory by day, deep ink-blue by night (never pure white or black).
    public static let canvas = Color(light: 0xF7F2E7, dark: 0x0A0E1A)
    public static let surface = Color(light: 0xFFFDF8, dark: 0x141A2B)
    public static let surfaceRaised = Color(light: 0xFFFFFF, dark: 0x1B2236)
    public static let hairline = Color(light: 0xD9C9A4, dark: 0x3A3220)
    public static let textPrimary = Color(light: 0x1A1A22, dark: 0xF3EEE2)
    public static let textSecondary = Color(light: 0x5F5A4E, dark: 0xB4AC98)
}

public extension Color {
    /// 0xRRGGBB in sRGB.
    init(rgb: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255,
                  opacity: opacity)
    }

    /// A colour that follows light and dark appearance.
    init(light: UInt32, dark: UInt32) {
        #if os(watchOS)
        self.init(rgb: dark)
        #else
        self.init(uiColor: UIColor { traits in
            let v = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                           blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
        #endif
    }
}

/// A colour as three numbers, so sky colours can be blended smoothly between prayer times.
public struct RGB: Equatable, Sendable {
    public var r: Double, g: Double, b: Double
    public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    public func mix(_ other: RGB, _ t: Double) -> RGB {
        RGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }

    public func scaled(_ k: Double) -> RGB { RGB(r * k, g * k, b * k) }

    public var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }

    /// Relative luminance (WCAG), used to pick legible text over the sky.
    public var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
}
