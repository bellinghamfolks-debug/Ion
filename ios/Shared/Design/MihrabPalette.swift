import SwiftUI

/// Mihrab's colour system: the glazes of tilework (cobalt, turquoise, bole red, malachite,
/// aubergine, saffron) set on plaster and paper, with ink for the words. Glazes are used in
/// solid fields; saffron is kept for what is next and what is done.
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
    public static let goldLight = Color(rgb: 0xF6D28B)
    public static let gold = Color(rgb: 0xDA9A33)
    public static let goldDeep = Color(rgb: 0x9A6413)

    /// Gold leaf as a gradient, used for hairlines, ornaments and the compass.
    public static var goldLeaf: LinearGradient {
        LinearGradient(colors: [Color(rgb: 0xEFBC63), Color(rgb: 0xDD9E38)], startPoint: .top, endPoint: .bottom)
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
            case .home: return MihrabPalette.redAdaptive
            case .prayer: return MihrabPalette.lapisAdaptive
            case .quran: return MihrabPalette.emeraldAdaptive
            case .worship: return MihrabPalette.turquoiseAdaptive
            case .more: return MihrabPalette.aubergineAdaptive
            }
        }
    }

    /// Lapis is too dark on a dark background; these lighten in dark mode.
    public static let lapisAdaptive = Color(light: 0x1D4B8F, dark: 0x9DBEF0)
    public static let emeraldAdaptive = Color(light: 0x23694F, dark: 0x84CDAE)
    public static let goldAdaptive = Color(light: 0x85540A, dark: 0xEDBE6B)
    public static let turquoiseAdaptive = Color(light: 0x17747C, dark: 0x7CD0D3)
    public static let redAdaptive = Color(light: 0xB03A2A, dark: 0xF09A84)
    public static let aubergineAdaptive = Color(light: 0x5B2B4C, dark: 0xD9A3CB)

    /// Plaster and paper by day, deep petrol by night (never pure white or black).
    public static let canvas = Color(light: 0xEBEEE9, dark: 0x0D1B22)
    public static let surface = Color(light: 0xF9FAF6, dark: 0x13262E)
    public static let surfaceRaised = Color(light: 0xFFFFFF, dark: 0x1A323C)
    public static let hairline = Color(light: 0xCFD6CF, dark: 0x2B4650)
    public static let textPrimary = Color(light: 0x13222D, dark: 0xEDF2EE)
    public static let textSecondary = Color(light: 0x4A5B65, dark: 0xA9BCC0)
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

/// The glazes. Each fills whole tiles and headers; `text` is the same hue made legible for words
/// on paper (4.5:1 or more on both appearances).
public enum Pigment: Int, CaseIterable, Sendable {
    case cobalt, turquoise, red, green, aubergine, saffron

    public var fill: Color {
        switch self {
        case .cobalt: return Color(light: 0x1D4B8F, dark: 0x2A62B0)
        case .turquoise: return Color(light: 0x17747C, dark: 0x1B7880)
        case .red: return Color(light: 0xB03A2A, dark: 0xB4442E)
        case .green: return Color(light: 0x23694F, dark: 0x2A785C)
        case .aubergine: return Color(light: 0x5B2B4C, dark: 0x75406A)
        case .saffron: return Color(light: 0xDA9A33, dark: 0xDA9A33)
        }
    }

    /// What is drawn or written on the glaze.
    public var onFill: Color { self == .saffron ? MihrabPalette.ink : .white }

    public var text: Color {
        switch self {
        case .cobalt: return MihrabPalette.lapisAdaptive
        case .turquoise: return MihrabPalette.turquoiseAdaptive
        case .red: return MihrabPalette.redAdaptive
        case .green: return MihrabPalette.emeraldAdaptive
        case .aubergine: return MihrabPalette.aubergineAdaptive
        case .saffron: return MihrabPalette.goldAdaptive
        }
    }
}

public extension MihrabPalette.Section {
    var pigment: Pigment {
        switch self {
        case .home: return .red
        case .prayer: return .cobalt
        case .quran: return .green
        case .worship: return .turquoise
        case .more: return .aubergine
        }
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
