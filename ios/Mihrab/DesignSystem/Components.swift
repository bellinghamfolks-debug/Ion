import SwiftUI
import PrayerKit

// Mihrab's components. Each one is drawn by the app (ornaments, hairlines, glyphs) rather
// than taken from system defaults, and each one respects Dynamic Type, Increase Contrast,
// Reduce Transparency and Reduce Motion.

// MARK: - Icons

/// An icon by its system name: Mihrab's own glyph when the set has one, the system symbol otherwise.
struct IconImage: View {
    let systemName: String
    var size: CGFloat = 20

    @ScaledMetric private var scale: CGFloat = 1

    var body: some View {
        if let glyph = MihrabGlyph.forSymbol(systemName) {
            GlyphView(glyph, size: size * scale)
        } else {
            Image(systemName: systemName).font(.system(size: size * 0.85 * scale, weight: .regular)).accessibilityHidden(true)
        }
    }
}

extension MihrabGlyph {
    /// Mihrab's glyph standing in for a system symbol name used in content and screens.
    static func forSymbol(_ name: String) -> MihrabGlyph? {
        switch name {
        case "sun.haze": return .fajr // l10n-ignore
        case "sunrise": return .sunrise // l10n-ignore
        case "sun.max": return .dhuhr // l10n-ignore
        case "sun.min": return .asr // l10n-ignore
        case "sunset": return .maghrib // l10n-ignore
        case "moon.stars", "moon.stars.fill": return .isha // l10n-ignore
        case "moon.haze": return .imsak // l10n-ignore
        case "moon", "moon.fill": return .midnight // l10n-ignore
        case "hands.sparkles", "hand.raised": return .duas // l10n-ignore
        case "location.slash", "mappin.and.ellipse", "location.fill", "location.circle.fill": return .location // l10n-ignore
        case "location.north.line", "location.north.line.fill", "location.north.fill": return .qibla // l10n-ignore
        case "megaphone": return .announcement // l10n-ignore
        case "flag.checkered": return .khatma // l10n-ignore
        case "calendar", "calendar.badge.clock": return .calendar // l10n-ignore
        case "book", "book.closed": return .quran // l10n-ignore
        case "books.vertical", "text.quote", "checkmark.seal": return .sources // l10n-ignore
        case "banknote", "percent": return .zakat // l10n-ignore
        case "arrow.down.circle", "arrow.down.to.line", "arrow.down.app": return .download // l10n-ignore
        case "gearshape", "slider.horizontal.3": return .settings // l10n-ignore
        case "clock": return .prayer // l10n-ignore
        case "chart.bar": return .stats // l10n-ignore
        case "bell", "bell.badge.fill": return .adhan // l10n-ignore
        case "circle.grid.cross", "circle.dotted": return .tasbeeh // l10n-ignore
        case "checklist": return .trackers // l10n-ignore
        case "building.columns.fill": return .kaaba // l10n-ignore
        case "house": return .home // l10n-ignore
        case "bookmark.fill": return .bookmark // l10n-ignore
        case "bubble.left.and.exclamationmark.bubble.right", "sparkle.magnifyingglass": return .assistant // l10n-ignore
        case "ellipsis.circle": return .more // l10n-ignore
        case "basket": return .ramadan // l10n-ignore
        case "sparkles": return .lastThird // l10n-ignore
        default: return nil
        }
    }
}

// MARK: - Surfaces

/// The app background: warm ivory by day, ink-blue by night, with a faint girih in the section's colour.
struct OrnateBackground: View {
    var section: MihrabPalette.Section = .home
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            MihrabPalette.canvas
            if !reduceTransparency {
                LinearGradient(colors: [section.tint.opacity(scheme == .dark ? 0.16 : 0.08), .clear],
                               startPoint: .top, endPoint: .center)
                GeometricPattern(cell: 56, lineWidth: 0.6, color: section.tint, opacity: scheme == .dark ? 0.07 : 0.06)
                    .mask(LinearGradient(colors: [.black, .black.opacity(0.2), .clear], startPoint: .top, endPoint: .bottom))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    /// A screen in a tab: Mihrab's background behind lists and scroll views, and the tab's tint.
    func mihrabScreen(_ section: MihrabPalette.Section) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(OrnateBackground(section: section))
            .tint(section == .home ? Theme.accent : section.tint)
            .toolbarBackground(MihrabPalette.canvas.opacity(0.92), for: .navigationBar)
    }

    /// A list row drawn as a raised parchment tile.
    func mihrabRow() -> some View {
        listRowBackground(
            RoundedRectangle(cornerRadius: 0)
                .fill(MihrabPalette.surface)
                .overlay(alignment: .bottom) { Rectangle().fill(MihrabPalette.hairline.opacity(0.5)).frame(height: 0.5) }
        )
    }
}

/// A raised card with a gold hairline and a small corner ornament.
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.spacing
    var ornament = true
    @ViewBuilder var content: Content

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(MihrabPalette.surface)
                    .shadow(color: .black.opacity(0.06), radius: 14, y: 6)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .strokeBorder(contrast == .increased ? MihrabPalette.goldAdaptive : MihrabPalette.hairline,
                                  lineWidth: contrast == .increased ? 1.2 : 0.75)
            }
            .overlay(alignment: .topTrailing) {
                if ornament {
                    RubElHizb()
                        .stroke(MihrabPalette.gold.opacity(0.35), lineWidth: 0.8)
                        .frame(width: 18, height: 18)
                        .padding(10)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// Section heading: a glyph in a small gold medallion, serif title and a fading gold rule.
struct SectionTitle: View {
    let key: LocalizedStringKey
    var systemImage: String?

    var body: some View {
        HStack(spacing: 10) {
            if let systemImage {
                ZStack {
                    StarPolygon(points: 8, innerRatio: 0.8).fill(Theme.accent.opacity(0.12))
                    IconImage(systemName: systemImage, size: 16).foregroundStyle(Theme.accent)
                }
                .frame(width: 30, height: 30)
            }
            Text(key).font(Theme.headline).foregroundStyle(MihrabPalette.textPrimary)
            LinearGradient(colors: [MihrabPalette.gold.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 0.75)
                .flipsForRightToLeftLayoutDirection(true)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A gold rule with a small khatam at its centre, between sections of a page.
struct OrnamentDivider: View {
    var body: some View {
        HStack(spacing: 8) {
            LinearGradient(colors: [.clear, MihrabPalette.gold.opacity(0.6)], startPoint: .leading, endPoint: .trailing).frame(height: 0.75)
            StarPolygon(points: 8, innerRatio: 0.76).fill(MihrabPalette.goldLeaf).frame(width: 10, height: 10)
            LinearGradient(colors: [MihrabPalette.gold.opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing).frame(height: 0.75)
        }
        .padding(.vertical, 4)
        .accessibilityHidden(true)
    }
}

// MARK: - States

/// Shown while content is loading: a slowly turning khatam instead of a spinner.
struct LoadingStateView: View {
    var messageKey: LocalizedStringKey = "state.loading"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turning = false

    var body: some View {
        VStack(spacing: 14) {
            RubElHizb()
                .stroke(MihrabPalette.goldLeaf, lineWidth: 2)
                .frame(width: 40, height: 40)
                .rotationEffect(.degrees(turning ? 90 : 0))
                .animation(reduceMotion ? nil : .linear(duration: 2.4).repeatForever(autoreverses: false), value: turning)
                .onAppear { turning = true }
                .accessibilityHidden(true)
            Text(messageKey).font(.callout).foregroundStyle(MihrabPalette.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .accessibilityElement(children: .combine)
    }
}

/// Empty, error and offline states: an illustrated medallion, a clear message and the next step.
struct MessageStateView: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                StarPolygon(points: 8, innerRatio: 0.82).fill(MihrabPalette.gold.opacity(0.10))
                StarPolygon(points: 8, innerRatio: 0.82).stroke(MihrabPalette.goldLeaf, lineWidth: 1.2)
                Circle().stroke(MihrabPalette.gold.opacity(0.45), lineWidth: 0.8).padding(16)
                IconImage(systemName: systemImage, size: 34).foregroundStyle(Theme.accent)
            }
            .frame(width: 112, height: 112)
            .accessibilityHidden(true)
            Text(title).font(Theme.title).multilineTextAlignment(.center).foregroundStyle(MihrabPalette.textPrimary)
            Text(message).font(.callout).multilineTextAlignment(.center).foregroundStyle(MihrabPalette.textSecondary)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(GoldButtonStyle())
            }
        }
        .padding(.vertical, 28).padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Layout

/// A row that becomes a column at the accessibility text sizes, so nothing is squeezed or cut.
struct AdaptiveStack<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat?
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: spacing ?? 8) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment, spacing: spacing) { content }
        }
    }
}

// MARK: - Progress and time

/// Circular progress in gold leaf with a khatam riding the leading edge.
struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 8
    var tint: Color = Theme.accent
    var showsHead = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let p = max(0.001, min(1, progress))
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2 - lineWidth / 2
            ZStack {
                Circle().stroke(tint.opacity(0.14), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: p)
                    .stroke(AngularGradient(colors: [tint.opacity(0.55), tint, MihrabPalette.goldLight, tint], center: .center),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if showsHead && progress > 0.01 {
                    StarPolygon(points: 8, innerRatio: 0.6)
                        .fill(MihrabPalette.goldLight)
                        .shadow(color: MihrabPalette.gold.opacity(0.8), radius: 4)
                        .frame(width: lineWidth * 1.9, height: lineWidth * 1.9)
                        .offset(y: -r)
                        .rotationEffect(.degrees(360 * p))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85), value: progress)
        .accessibilityElement()
        .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }
}

/// A linear progress bar in gold with a moving glint.
struct GoldProgressBar: View {
    let value: Double
    var height: CGFloat = 6
    var tint: Color = Theme.accent

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.15))
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.8), MihrabPalette.goldLight], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: height)
        .flipsForRightToLeftLayoutDirection(true)
        // VoiceOver's focus area stays at least 44 points tall even though the bar is thin.
        .padding(.vertical, max(0, (44 - height) / 2))
        .contentShape(Rectangle())
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

/// The sun's path across the day, with markers for each prayer and the sun or moon on it.
struct SunArcView: View {
    let times: PrayerTimes
    let now: Date
    var foreground: Color = .white

    private var fraction: Double {
        let total = times.maghrib.timeIntervalSince(times.sunrise)
        guard total > 0 else { return 0 }
        return now.timeIntervalSince(times.sunrise) / total
    }

    private func at(_ date: Date) -> Double {
        let total = times.maghrib.timeIntervalSince(times.sunrise)
        return total > 0 ? date.timeIntervalSince(times.sunrise) / total : 0
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let point: (Double) -> CGPoint = { t in CGPoint(x: w * t, y: h - sin(.pi * t) * (h - 10)) }
            ZStack {
                Path { p in
                    p.move(to: point(0))
                    for i in 1...80 { p.addLine(to: point(Double(i) / 80)) }
                }
                .stroke(foreground.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [2, 5]))
                Rectangle().fill(foreground.opacity(0.3)).frame(height: 0.75).position(x: w / 2, y: h)
                ForEach([times.dhuhr, times.asr], id: \.self) { d in
                    StarPolygon(points: 4, innerRatio: 0.4).fill(foreground.opacity(0.6)).frame(width: 7, height: 7)
                        .position(point(at(d)))
                }
                if fraction >= 0 && fraction <= 1 {
                    Circle()
                        .fill(RadialGradient(colors: [.white, MihrabPalette.goldLight, MihrabPalette.gold], center: .center, startRadius: 0, endRadius: 9))
                        .frame(width: 18, height: 18)
                        .shadow(color: MihrabPalette.goldLight.opacity(0.9), radius: 8)
                        .position(point(fraction))
                } else {
                    Crescent().fill(foreground.opacity(0.85)).frame(width: 18, height: 18).position(x: w / 2, y: h * 0.35)
                }
            }
        }
        .frame(height: 64)
        .flipsForRightToLeftLayoutDirection(true)
        .accessibilityElement()
        .accessibilityLabel(Text("home.sunPosition"))
        .accessibilityValue(Text(fraction >= 0 && fraction <= 1 ? "home.sunPosition.day" : "home.sunPosition.night"))
    }
}

/// Live countdown that updates every second without re-rendering the whole screen.
struct CountdownText: View {
    let target: Date
    var font: Font?
    /// The hero size grows with Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 46

    var body: some View {
        Text(timerInterval: Date()...max(Date(), target), countsDown: true)
            .font(font ?? .system(size: heroSize, weight: .semibold, design: .serif).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(0.4)
            .contentTransition(.numericText(countsDown: true))
            .accessibilityLabel(Text(TimeText.spokenDuration(target.timeIntervalSinceNow)))
    }
}

// MARK: - Buttons

/// The primary action: gold leaf capsule with engraved text and a soft press.
struct GoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(MihrabPalette.ink)
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background {
                Capsule().fill(MihrabPalette.goldLeaf)
                    .overlay(Capsule().strokeBorder(MihrabPalette.goldLight.opacity(0.9), lineWidth: 0.8))
                    .shadow(color: MihrabPalette.goldDeep.opacity(configuration.isPressed ? 0.1 : 0.35), radius: configuration.isPressed ? 2 : 8, y: 3)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Secondary action: a tinted capsule.
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.24 : 0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.3), lineWidth: 0.6))
            .foregroundStyle(Theme.accent)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// A tile for quick actions: medallion glyph above a label, pressing in like a stamp.
struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 86)
            .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// A glyph in a gold-edged medallion, used in tiles and list rows.
struct Medallion: View {
    let systemName: String
    var tint: Color = Theme.accent
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            StarPolygon(points: 8, innerRatio: 0.86).fill(tint.opacity(0.12))
            StarPolygon(points: 8, innerRatio: 0.86).stroke(tint.opacity(0.45), lineWidth: 0.8)
            IconImage(systemName: systemName, size: size * 0.5).foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A navigation row: medallion, title, optional subtitle.
struct MihrabRowLabel: View {
    let title: String
    var subtitle: String?
    let systemImage: String
    var tint: Color = Theme.accent

    var body: some View {
        HStack(spacing: 14) {
            Medallion(systemName: systemImage, tint: tint, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(MihrabPalette.textPrimary)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(MihrabPalette.textSecondary) }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Attribution line shown under religious content.
struct SourceLine: View {
    let text: String
    var body: some View {
        HStack(spacing: 6) {
            GlyphView(.sources, size: 13)
            Text(text)
        }
        .font(.caption)
        .foregroundStyle(MihrabPalette.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.t("source.prefix") + " " + text))
    }
}


/// A list row label with Mihrab's glyph in a small medallion.
struct MihrabListLabel: View {
    let key: LocalizedStringKey
    let systemImage: String
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ key: LocalizedStringKey, systemImage: String) { self.key = key; self.systemImage = systemImage }

    var body: some View {
        HStack(spacing: 12) {
            Medallion(systemName: systemImage, size: 32)
            Text(key).foregroundStyle(MihrabPalette.textPrimary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}


extension View {
    /// Letter spacing for Latin small caps only: spacing Arabic letters breaks their joins.
    func latinTracking(_ value: CGFloat) -> some View {
        tracking(L10n.isArabic ? 0 : value)
    }
}
