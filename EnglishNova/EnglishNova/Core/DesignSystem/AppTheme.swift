import SwiftUI

/// The app's design language: spacing tokens, an adaptive brand palette,
/// gradients, and shadow helpers. Colors are built from dynamic `UIColor`s so
/// they adapt automatically to light and dark mode without an asset catalog.
enum AppTheme {
    // MARK: Metrics
    static let cornerRadius: CGFloat = 22
    static let compactCornerRadius: CGFloat = 14
    static let screenPadding: CGFloat = 20
    static let minimumTapHeight: CGFloat = 52
    static let cardSpacing: CGFloat = 16

    // MARK: Brand palette (adaptive light/dark)
    /// Primary brand indigo/violet — the app's accent.
    static let brand = dynamic(light: rgb(0.36, 0.31, 0.86), dark: rgb(0.53, 0.49, 0.98))
    /// Secondary violet/magenta used in gradients.
    static let brandSecondary = dynamic(light: rgb(0.60, 0.30, 0.90), dark: rgb(0.72, 0.45, 0.99))
    /// A fresh teal used for positive/progress accents.
    static let accentTeal = dynamic(light: rgb(0.11, 0.66, 0.63), dark: rgb(0.26, 0.80, 0.76))
    static let success = dynamic(light: rgb(0.16, 0.66, 0.38), dark: rgb(0.35, 0.82, 0.53))
    static let warning = dynamic(light: rgb(0.92, 0.60, 0.12), dark: rgb(0.99, 0.72, 0.29))
    static let streak  = dynamic(light: rgb(0.95, 0.44, 0.20), dark: rgb(0.99, 0.55, 0.31))
    /// Warm gold for rewards, achievements and the daily challenge.
    static let gold = dynamic(light: rgb(0.80, 0.56, 0.06), dark: rgb(1.00, 0.80, 0.33))
    /// Screen base: warm paper by day, deep midnight by night.
    static let canvas = dynamic(light: rgb(0.975, 0.965, 0.945), dark: rgb(0.045, 0.05, 0.12))

    /// Elevated card surface (slightly raised from the grouped background).
    static let cardSurface = Color(uiColor: .secondarySystemGroupedBackground)

    // MARK: Gradients
    static var brandGradient: LinearGradient {
        LinearGradient(colors: [brand, brandSecondary],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var heroGradient: LinearGradient {
        LinearGradient(colors: [brand, brandSecondary, accentTeal],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Soft border that catches the light on glass cards.
    static var glassBorder: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.55), brand.opacity(0.25), accentTeal.opacity(0.25)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Deep, calm gradient used only for the launch screen. Fixed dark tones
    /// (not theme-adaptive) so it never glares in bright surroundings while the
    /// white logo stays crisp and readable.
    static var splashGradient: LinearGradient {
        LinearGradient(
            colors: [Color(uiColor: rgb(0.11, 0.09, 0.29)),
                     Color(uiColor: rgb(0.22, 0.14, 0.44)),
                     Color(uiColor: rgb(0.14, 0.11, 0.34))],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
    static func gradient(_ colors: [Color]) -> LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: Helpers
    static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
        UIColor(red: r, green: g, blue: b, alpha: 1)
    }
}

/// Soft shadow used by elevated cards.
extension View {
    func cardShadow() -> some View {
        shadow(color: Color.black.opacity(0.08), radius: 12, x: 0, y: 6)
    }
}

/// The app's signature background: a calm "aurora" of soft colour over warm
/// paper (light) or midnight (dark), with a faint starfield at night. Purely
/// decorative: hidden from VoiceOver, still when Reduce Motion is on, and
/// toned down when Increase Contrast is on.
struct ScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content.background(AuroraBackground().ignoresSafeArea())
    }
}

struct AuroraBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var drift = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let strength = contrast == .increased ? 0.45 : 1.0
            ZStack {
                AppTheme.canvas
                Circle()
                    .fill(AppTheme.brand.opacity((scheme == .dark ? 0.34 : 0.20) * strength))
                    .frame(width: size.width * 1.1)
                    .blur(radius: 90)
                    .offset(x: -size.width * (drift ? 0.30 : 0.38), y: -size.height * (drift ? 0.36 : 0.42))
                Circle()
                    .fill(AppTheme.accentTeal.opacity((scheme == .dark ? 0.24 : 0.16) * strength))
                    .frame(width: size.width * 0.9)
                    .blur(radius: 90)
                    .offset(x: size.width * (drift ? 0.42 : 0.34), y: -size.height * 0.05)
                Circle()
                    .fill(AppTheme.brandSecondary.opacity((scheme == .dark ? 0.26 : 0.14) * strength))
                    .frame(width: size.width)
                    .blur(radius: 100)
                    .offset(x: -size.width * 0.1, y: size.height * (drift ? 0.42 : 0.48))
                if scheme == .dark { Starfield().opacity(0.55 * strength) }
            }
            .frame(width: size.width, height: size.height)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

/// A fixed, gentle starfield (same stars every time).
struct Starfield: View {
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x5EED
            func next() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 33) / Double(UInt32.max)
            }
            for _ in 0..<70 {
                let point = CGPoint(x: next() * size.width, y: next() * size.height)
                let radius = 0.6 + next() * 1.3
                context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius, height: radius)),
                             with: .color(.white.opacity(0.35 + next() * 0.5)))
            }
        }
    }
}

/// Glass card surface: frosted material with a light-catching border; solid
/// when Reduce Transparency is on.
struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = AppTheme.cornerRadius
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(AppTheme.cardSurface)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.regularMaterial)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(AppTheme.glassBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.10), radius: 14, x: 0, y: 6)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = AppTheme.cornerRadius) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius))
    }
}

extension View {
    func screenBackground() -> some View { modifier(ScreenBackground()) }
}
