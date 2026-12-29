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

/// The ground of every screen: plain plaster, so the tiles and the words stand out.
struct OrnateBackground: View {
    var section: MihrabPalette.Section = .home
    var body: some View { MihrabPalette.canvas.ignoresSafeArea().accessibilityHidden(true) }
}

/// Everything a screen in the app shares: the tiled frieze in the section's glaze behind its title,
/// paper rows that run across the page, and room at the sides on a wide screen.
private struct MihrabScreen: ViewModifier {
    let section: MihrabPalette.Section
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .listStyle(.grouped)
            .contentMargins(.horizontal, sizeClass == .regular ? 72 : 0, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(OrnateBackground(section: section))
            .environment(\.screenPigment, section.pigment)
            .tint(section.tint)
            .toggleStyle(SwitchToggleStyle(tint: section.pigment.fill)) // the white knob stays clear of it at night
            .screenFrieze(section.pigment)
    }
}

extension View {
    func mihrabScreen(_ section: MihrabPalette.Section) -> some View { modifier(MihrabScreen(section: section)) }

    /// Without the system's dimming under the bar, where the sky itself is the background.
    @ViewBuilder
    func clearTopEdge() -> some View {
        if #available(iOS 26.0, *) { scrollEdgeEffectHidden(true, for: .top) } else { self }
    }

    /// Arabic words set from the right edge, whatever language the interface is in.
    func arabicBlock() -> some View {
        multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .rightToLeft)
    }

    /// A list row on paper.
    func mihrabRow() -> some View {
        listRowBackground(MihrabPalette.surface).listRowSeparatorTint(MihrabPalette.hairline)
    }
}

/// A leaf of paper with star-cut corners and a ruled border inside its edge, as pages are ruled.
struct Card<Content: View>: View {
    var padding: CGFloat = 20
    var ornament = true
    @ViewBuilder var content: Content

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.screenPigment) private var pigment

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { TileShape(notch: 14).fill(MihrabPalette.surface) }
            .overlay {
                if ornament || contrast == .increased {
                    TileShape(notch: 14).inset(by: 5)
                        .stroke(pigment.text.opacity(contrast == .increased ? 1 : 0.35), lineWidth: contrast == .increased ? 1.6 : 1)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
}

/// A heading in Kufi over a double rule.
struct SectionTitle: View {
    let key: LocalizedStringKey
    var systemImage: String?
    @Environment(\.screenPigment) private var pigment

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(key).font(Theme.title).foregroundStyle(MihrabPalette.textPrimary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 2.5) {
                Rectangle().frame(height: 2)
                Rectangle().frame(height: 0.8)
            }
            .foregroundStyle(pigment.text)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
    @ReduceMotion() private var reduceMotion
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
    @ReduceMotion() private var reduceMotion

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
    var tint: Color = Pigment.saffron.fill

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(MihrabPalette.textPrimary.opacity(0.13))
                Rectangle().fill(tint).frame(width: value <= 0 ? 0 : max(height, geo.size.width * min(1, max(0, value))))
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

/// The primary action: a saffron lintel with ink lettering.
struct GoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(Theme.headline)
            .foregroundStyle(MihrabPalette.ink)
            .padding(.horizontal, 24).padding(.vertical, 12)
            .frame(minHeight: 48)
            .background { LintelShape().fill(Pigment.saffron.fill) }
            .overlay { LintelShape().inset(by: 3.5).stroke(MihrabPalette.ink.opacity(0.35), lineWidth: 0.9) }
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(LintelShape())
    }
}

/// The secondary action: the same lintel, drawn in outline.
struct PillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16).padding(.vertical, 9)
            .frame(minHeight: 44)
            .foregroundStyle(.tint)
            .background { LintelShape().fill(.tint.opacity(configuration.isPressed ? 0.22 : 0.08)) }
            .overlay { LintelShape().strokeBorder(.tint, lineWidth: 1.3) }
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(LintelShape())
    }
}

/// A paper tile that is itself a button.
struct TileButtonStyle: ButtonStyle {
    @Environment(\.screenPigment) private var pigment
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 86)
            .background { TileShape(notch: 13).fill(configuration.isPressed ? pigment.text.opacity(0.14) : MihrabPalette.surface) }
            .overlay { TileShape(notch: 13).inset(by: 4).stroke(pigment.text.opacity(0.4), lineWidth: 1) }
            .contentShape(Rectangle())
    }
}

/// A glazed tile with a glyph (kept under its old name where a screen sets its own size).
struct Medallion: View {
    let systemName: String
    var tint: Color?
    var size: CGFloat = 40
    var body: some View { TileIcon(systemName: systemName, size: size) }
}

/// A navigation row: medallion, title, optional subtitle.
struct MihrabRowLabel: View {
    let title: String
    var subtitle: String?
    let systemImage: String
    var tint: Color?

    var body: some View {
        HStack(spacing: 14) {
            TileIcon(systemName: systemImage, size: 38)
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
            TileIcon(systemName: systemImage, size: 36)
            Text(key).font(.body.weight(.medium)).foregroundStyle(MihrabPalette.textPrimary)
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

// MARK: - Accessible text

extension TextField where Label == Text {
    /// A field whose hint is as readable as other text (the system's grey is about 2:1) and whose
    /// name stays with it after typing.
    init(name key: LocalizedStringKey, text: Binding<String>, axis: Axis = .horizontal) {
        self.init(text: text, prompt: Text(key).foregroundStyle(MihrabPalette.textSecondary), axis: axis) { Text(key) }
    }
}

/// True when things should stand still: "Reduce Motion" in the system, or the app's own switch
/// (moving pictures that start by themselves need a way to stop them inside the app).
@propertyWrapper
struct ReduceMotion: DynamicProperty {
    static let key = "ui.stopMotion" // l10n-ignore (UserDefaults key)
    @Environment(\.accessibilityReduceMotion) private var system
    @AppStorage(ReduceMotion.key) private var stopped = false
    init() {}
    var wrappedValue: Bool { system || stopped }
}

/// The search field at the head of a list. The system's own stands in the navigation bar, where its
/// dark ink is lost on the tiles.
struct SearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").foregroundStyle(MihrabPalette.textSecondary).accessibilityHidden(true)
            TextField(name: prompt, text: $text)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit(onSubmit)
                .accessibilityAddTraits(.isSearchField)
                .frame(minHeight: 44)
            if !text.isEmpty {
                Button { text = ""; focused = true } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .foregroundStyle(MihrabPalette.textSecondary)
                    .accessibilityLabel(Text("common.clear"))
            }
        }
    }
}

extension Text {
    /// Arabic words for VoiceOver. In another interface language they are marked as Arabic, so an
    /// Arabic voice reads them.
    init(arabicSpoken words: String) {
        var marked = AttributedString(words)
        if !L10n.isArabic { marked.languageIdentifier = "ar" } // l10n-ignore (language code)
        self.init(marked)
    }
}
