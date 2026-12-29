import WidgetKit
import SwiftUI
import CoreText
import AppIntents
import PrayerKit

@main
struct MihrabWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextPrayerWidget()
        TodayScheduleWidget()
        PrayerProgressWidget()
        DailyAyahWidget()
        TasbeehWidget()
        PrayerLiveActivity()
        if #available(iOS 18.0, *) { QiblaControlWidget() }
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) { PrayerAlarmActivity() }
        #endif
    }
}

// MARK: - Shared look

/// The Quran font ships in the app bundle; the extension registers it from there.
enum WidgetFonts {
    static let registered: Bool = {
        let appBundle = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        let urls = (Bundle(url: appBundle)?.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        return UIFont(name: "Amiri Quran", size: 12) != nil
    }()

    /// The app's Kufi display face (Bengali has none and stays in the system face).
    static func kufi(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        registered && L10n.languageCode != "bn" && !UIFont.fontNames(forFamilyName: "Reem Kufi").isEmpty
            ? .custom("Reem Kufi", size: size).weight(weight) : .system(size: size, weight: weight, design: .serif)
    }

    static func quran(_ size: CGFloat) -> Font {
        registered ? .custom("Amiri Quran", size: size) : .system(size: size, weight: .regular, design: .serif)
    }
}

/// The sky for the entry's moment; clear in tinted and vibrant modes (Lock Screen, StandBy at night).
struct WidgetSky: View {
    let entry: PrayerEntry
    var skyline = true
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if mode == .fullColor {
            // Ink words by day would be lost on the dark skyline, so it stands only under white ones.
            SkyCanvas(sky: entry.sky, showsSkyline: skyline && entry.sky.prefersLightContent).overlay(entry.sky.veil)
        } else {
            Color.clear
        }
    }
}

// MARK: - Timeline

struct PrayerEntry: TimelineEntry {
    let date: Date
    let moment: PrayerMoment?
    let settings: SharedSettings

    var sky: SkyState {
        guard let m = moment else { return SkyModel.representative(nil) }
        return SkyModel.state(at: date, times: m.today, hijriDay: m.hijri.day, period: m.current)
    }
}

/// An entry at every prayer boundary and every 30 minutes, so the sky moves through the day
/// and the times are always right without waking the app. Countdowns update on their own.
struct PrayerTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry {
        PrayerEntry(date: Date(), moment: nil, settings: SharedSettings())
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        let settings = SharedStore.shared.settings
        completion(PrayerEntry(date: Date(), moment: ScheduleEngine.moment(at: Date(), settings: settings), settings: settings))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let settings = SharedStore.shared.settings
        let now = Date()
        var dates = Set([now])
        dates.formUnion(ScheduleEngine.upcomingInstants(from: now, days: 1, settings: settings).map { $0.1 })
        for k in 1...48 { dates.insert(now.addingTimeInterval(Double(k) * 1800)) }
        let sorted = dates.sorted().filter { $0 <= now.addingTimeInterval(24 * 3600) }
        let entries = sorted.map { d in
            PrayerEntry(date: d, moment: ScheduleEngine.moment(at: d.addingTimeInterval(1), settings: settings), settings: settings)
        }
        completion(Timeline(entries: entries, policy: .after(sorted.last ?? now.addingTimeInterval(6 * 3600))))
    }
}

// MARK: - Next prayer (Home Screen, Lock Screen, StandBy)

struct NextPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextPrayerWidget", provider: PrayerTimelineProvider()) { entry in
            NextPrayerWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetSky(entry: entry) }
                .widgetURL(URL(string: "mihrab://prayer"))
        }
        .configurationDisplayName("widget.next.name")
        .description("widget.next.description")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct NextPrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: PrayerEntry

    var body: some View {
        if let m = entry.moment, let zone = entry.settings.location?.timeZone {
            let time = TimeText.time(m.nextTime, zone: zone, settings: entry.settings)
            let fg = mode == .fullColor ? entry.sky.foreground : Color.primary
            switch family {
            case .accessoryInline:
                Text(verbatim: "\(m.next.localizedName) \(time)")
            case .accessoryCircular:
                Gauge(value: m.progress(at: entry.date)) {
                    GlyphView(m.next.glyph, size: 14)
                } currentValueLabel: {
                    VStack(spacing: 0) {
                        GlyphView(m.next.glyph, size: 13)
                        Text(m.nextTime, style: .timer).font(.system(size: 10, weight: .semibold)).monospacedDigit()
                            .multilineTextAlignment(.center)
                    }
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    GlyphView(m.next.glyph, size: 24).widgetAccentable()
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.next.localizedName).font(.system(.headline, design: .serif)).widgetAccentable()
                        Text(time).font(.caption)
                        Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true).font(.caption).monospacedDigit()
                    }
                }
            case .systemMedium:
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(m.next.localizedName).font(WidgetFonts.kufi(34)).lineLimit(1).minimumScaleFactor(0.6)
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(time).font(.headline.monospacedDigit())
                            Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true).font(.caption.monospacedDigit()).multilineTextAlignment(.trailing)
                        }
                    }
                    .foregroundStyle(fg)
                    .accessibilityElement(children: .combine)
                    WidgetArcade(moment: m, zone: zone, settings: entry.settings, height: 48)
                }
            default:
                hero(m, time: time).foregroundStyle(fg)
            }
        } else {
            VStack(spacing: 6) {
                GlyphView(.location, size: 26)
                Text("widget.noLocation").font(.caption).multilineTextAlignment(.center)
            }
            .foregroundStyle(.white)
        }
    }

    private func hero(_ m: PrayerMoment, time: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                GlyphView(m.next.glyph, size: 14)
                Text("widget.next").font(.caption2.weight(.semibold)).textCase(.uppercase)
            }
            .opacity(0.85)
            Text(m.next.localizedName).font(WidgetFonts.kufi(38)).lineLimit(1).minimumScaleFactor(0.6)
            Text(time).font(.system(.headline, design: .serif).monospacedDigit())
            Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true)
                .font(.caption.monospacedDigit().weight(.medium))
            Spacer(minLength: 0)
            Text(TimeText.hijri(m.hijri, settings: entry.settings)).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The day's six prayers as an arcade, each arch open on the sky of its hour.
struct WidgetArcade: View {
    let moment: PrayerMoment
    let zone: TimeZone
    let settings: SharedSettings
    var height: CGFloat = 48
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(Prayer.allCases) { p in
                let next = p == moment.next, sky = SkyModel.representative(p)
                VStack(spacing: 2) {
                    ZStack(alignment: .bottom) {
                        if mode == .fullColor {
                            MihrabArch(crown: 0.8).fill(LinearGradient(colors: [sky.zenith.color, sky.horizon.color], startPoint: .top, endPoint: .bottom))
                        }
                        MihrabArch(crown: 0.8).stroke(next ? MihrabPalette.goldLight : .white.opacity(0.45), lineWidth: next ? 2.2 : 0.8)
                        GlyphView(p.glyph, size: height * 0.36, weight: next ? 1.3 : 1).padding(.bottom, height * 0.12)
                    }
                    .frame(height: height)
                    .widgetAccentable(next)
                    Text(p.localizedName).font(.system(size: 11, weight: next ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(TimeText.time(moment.today.time(for: p), zone: zone, settings: settings)).font(.system(size: 10, weight: next ? .bold : .regular).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.55)
                }
                .foregroundStyle(next ? MihrabPalette.goldLight : .white)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 5)
        .background { if mode == .fullColor { Color(rgb: 0x16223F).opacity(0.88) } }
    }
}

// MARK: - Today's schedule (large, StandBy)

struct TodayScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayScheduleWidget", provider: PrayerTimelineProvider()) { entry in
            TodayScheduleView(entry: entry)
                .containerBackground(for: .widget) { WidgetSky(entry: entry) }
                .widgetURL(URL(string: "mihrab://prayer"))
        }
        .configurationDisplayName("widget.today.name")
        .description("widget.today.description")
        .supportedFamilies([.systemLarge])
    }
}

struct TodayScheduleView: View {
    let entry: PrayerEntry
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if let m = entry.moment, let loc = entry.settings.location {
            let fg = mode == .fullColor ? entry.sky.foreground : Color.primary
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(loc.name).font(WidgetFonts.kufi(20))
                        Text(TimeText.hijri(m.hijri, settings: entry.settings)).font(.caption).opacity(0.85)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(m.next.localizedName).font(WidgetFonts.kufi(24))
                        Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true)
                            .font(.system(.title3, design: .serif).bold().monospacedDigit()).multilineTextAlignment(.trailing)
                    }
                }
                .foregroundStyle(fg)
                Spacer(minLength: 0)
                VStack(spacing: 2) {
                    ForEach(Prayer.allCases) { p in
                        let next = p == m.next
                        HStack(spacing: 10) {
                            GlyphView(p.glyph, size: 18)
                            Text(p.localizedName).font(.system(.body, design: .serif))
                            Spacer()
                            Text(TimeText.time(m.today.time(for: p), zone: loc.timeZone, settings: entry.settings)).monospacedDigit()
                        }
                        .font(next ? .headline : .body)
                        .foregroundStyle(next ? MihrabPalette.ink : .white)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 10)
                        .background { if next { Rectangle().fill(Pigment.saffron.fill) } }
                        .opacity(m.today.time(for: p) < entry.date && !next ? 0.6 : 1)
                    }
                }
                .padding(6)
                .background(Color(rgb: 0x16223F).opacity(mode == .fullColor ? 0.82 : 0))
            }
        } else {
            Text("widget.noLocation")
        }
    }
}

// MARK: - Prayer progress

struct ProgressEntry: TimelineEntry { let date: Date; let done: Int }

struct ProgressProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProgressEntry { ProgressEntry(date: Date(), done: 3) }
    func getSnapshot(in context: Context, completion: @escaping (ProgressEntry) -> Void) { completion(current()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ProgressEntry>) -> Void) {
        let settings = SharedStore.shared.settings
        let zone = settings.location?.timeZone ?? .current
        let tomorrow = CivilDate(Date(), in: zone).adding(days: 1).startDate(in: zone)
        completion(Timeline(entries: [current(), ProgressEntry(date: tomorrow, done: 0)], policy: .after(tomorrow)))
    }
    private func current() -> ProgressEntry {
        let settings = SharedStore.shared.settings
        let zone = settings.location?.timeZone ?? .current
        let c = CivilDate(Date(), in: zone)
        let today = String(format: "%04d-%02d-%02d", c.year, c.month, c.day)
        let day = SharedStore.shared.string(for: SharedKeys.prayersLoggedDay)
        return ProgressEntry(date: Date(), done: day == today ? SharedStore.shared.int(for: SharedKeys.prayersLoggedToday) : 0)
    }
}

struct PrayerProgressWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerProgressWidget", provider: ProgressProvider()) { entry in
            PrayerProgressView(entry: entry)
                .containerBackground(for: .widget) { ProgressBackground() }
        }
        .configurationDisplayName("widget.progress.name")
        .description("widget.progress.description")
        .supportedFamilies([.accessoryCircular, .systemSmall])
    }
}

struct ProgressBackground: View {
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        if mode == .fullColor {
            ZStack {
                Pigment.green.fill
                GeometricPattern(cell: 30, lineWidth: 0.5, color: MihrabPalette.goldLight, opacity: 0.14)
            }
        } else { Color.clear }
    }
}

struct PrayerProgressView: View {
    let entry: ProgressEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCircular {
                Gauge(value: Double(entry.done), in: 0...5) {
                    GlyphView(.prayer, size: 12)
                } currentValueLabel: {
                    Text(verbatim: "\(entry.done)/5").font(.system(size: 12, weight: .semibold, design: .serif))
                }
                .gaugeStyle(.accessoryCircular)
                .widgetAccentable()
            } else {
                VStack(spacing: 10) {
                    // Five medallions, lit in gold for each prayer prayed today.
                    ZStack {
                        ForEach(0..<5, id: \.self) { i in
                            let lit = i < entry.done
                            StarPolygon(points: 8, innerRatio: 0.78)
                                .fill(lit ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(Color.white.opacity(0.14)))
                                .overlay(StarPolygon(points: 8, innerRatio: 0.78).stroke(MihrabPalette.goldLight.opacity(0.7), lineWidth: 0.6))
                                .frame(width: 24, height: 24)
                                .offset(y: -40)
                                .rotationEffect(.degrees(Double(i) * 72))
                        }
                        Text(verbatim: "\(entry.done)/5").font(.system(size: 24, weight: .semibold, design: .serif)).foregroundStyle(.white)
                    }
                    .frame(width: 110, height: 110)
                    Text("widget.progress.label").font(.caption2.weight(.semibold)).foregroundStyle(MihrabPalette.goldLight)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(String(format: NSLocalizedString("widget.progress.a11y", comment: ""), entry.done)))
    }
}

// MARK: - Daily ayah: a manuscript page

struct AyahEntry: TimelineEntry { let date: Date; let text: String?; let reference: String? }

struct AyahProvider: TimelineProvider {
    func placeholder(in context: Context) -> AyahEntry { AyahEntry(date: Date(), text: nil, reference: nil) }
    func getSnapshot(in context: Context, completion: @escaping (AyahEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AyahEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .after(Date().addingTimeInterval(6 * 3600))))
    }
    private func entry() -> AyahEntry {
        AyahEntry(date: Date(), text: SharedStore.shared.string(for: SharedKeys.dailyAyahText),
                  reference: SharedStore.shared.string(for: SharedKeys.dailyAyahRef))
    }
}

struct DailyAyahWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyAyahWidget", provider: AyahProvider()) { entry in
            DailyAyahView(entry: entry)
                .widgetURL(entry.reference.flatMap { URL(string: "mihrab://quran/\($0.replacingOccurrences(of: ":", with: "/"))") })
                .containerBackground(for: .widget) { ManuscriptBackground() }
        }
        .configurationDisplayName("widget.ayah.name")
        .description("widget.ayah.description")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct ManuscriptBackground: View {
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        if mode == .fullColor {
            ZStack {
                LinearGradient(colors: [Color(rgb: 0xF5EAD0), Color(rgb: 0xE9D9B4)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [.clear, Color(rgb: 0x8E6B2E).opacity(0.18)], center: .center, startRadius: 80, endRadius: 260)
                RoundedRectangle(cornerRadius: 12).strokeBorder(MihrabPalette.goldDeep.opacity(0.7), lineWidth: 1.4).padding(7)
                RoundedRectangle(cornerRadius: 10).strokeBorder(MihrabPalette.goldDeep.opacity(0.4), lineWidth: 0.6).padding(11)
            }
        } else { Color.clear }
    }
}

struct DailyAyahView: View {
    let entry: AyahEntry
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                StarPolygon(points: 8, innerRatio: 0.6).fill(MihrabPalette.goldDeep).frame(width: 9, height: 9)
                Text("widget.ayah.name").font(.caption2.weight(.semibold)).foregroundStyle(MihrabPalette.goldDeep)
                StarPolygon(points: 8, innerRatio: 0.6).fill(MihrabPalette.goldDeep).frame(width: 9, height: 9)
            }
            if let text = entry.text {
                Text(text)
                    .font(WidgetFonts.quran(20))
                    .foregroundStyle(mode == .fullColor ? Color(rgb: 0x2B1D0E) : .primary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .minimumScaleFactor(0.45)
                    .environment(\.layoutDirection, .rightToLeft)
                if let ref = entry.reference {
                    Text(verbatim: ref).font(.caption2.weight(.semibold)).foregroundStyle(Color(rgb: 0x9A3B1E))
                }
            } else {
                Text("widget.ayah.openApp").font(.caption)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Misbaha (interactive)

struct TasbeehEntry: TimelineEntry {
    let date: Date
    let preset: DhikrPreset
    let count: Int
    let today: Int
}

struct TasbeehProvider: TimelineProvider {
    func placeholder(in context: Context) -> TasbeehEntry { TasbeehEntry(date: Date(), preset: DhikrPreset.all[0], count: 12, today: 120) }
    func getSnapshot(in context: Context, completion: @escaping (TasbeehEntry) -> Void) { completion(current()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TasbeehEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .never))
    }
    private func current() -> TasbeehEntry {
        let store = TasbeehStore.shared
        let preset = store.preset(store.selectedID) ?? DhikrPreset.all[0]
        return TasbeehEntry(date: Date(), preset: preset, count: store.count(preset.id), today: store.today())
    }
}

struct TasbeehWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MihrabTasbeehWidget", provider: TasbeehProvider()) { entry in
            TasbeehWidgetView(entry: entry)
                .containerBackground(for: .widget) { TasbeehBackground() }
        }
        .configurationDisplayName("widget.tasbeeh.name")
        .description("widget.tasbeeh.description")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct TasbeehBackground: View {
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        if mode == .fullColor {
            ZStack {
                LinearGradient(colors: [Color(rgb: 0x0B1433), MihrabPalette.night], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [MihrabPalette.lapis.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: 120)
                GeometricPattern(cell: 30, lineWidth: 0.5, color: MihrabPalette.gold, opacity: 0.1)
            }
        } else { Color.clear }
    }
}

struct TasbeehWidgetView: View {
    let entry: TasbeehEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let target = max(1, entry.preset.target)
        let inRound = entry.count % target == 0 && entry.count > 0 ? target : entry.count % target
        Button(intent: IncrementTasbeehIntent()) {
            if family == .accessoryCircular {
                Gauge(value: Double(inRound), in: 0...Double(target)) {
                    GlyphView(.tasbeeh, size: 12)
                } currentValueLabel: {
                    Text(verbatim: "\(entry.count)").font(.system(size: 14, weight: .semibold, design: .serif)).monospacedDigit()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            } else {
                VStack(spacing: 6) {
                    Text(entry.preset.arabic)
                        .font(WidgetFonts.quran(15))
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(MihrabPalette.goldLight)
                    ZStack {
                        Circle().stroke(MihrabPalette.gold.opacity(0.2), lineWidth: 6)
                        Circle()
                            .trim(from: 0, to: Double(inRound) / Double(target))
                            .stroke(MihrabPalette.goldLeaf, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text(verbatim: "\(entry.count)").font(.system(size: 30, weight: .medium, design: .serif)).monospacedDigit()
                                .contentTransition(.numericText(value: Double(entry.count)))
                            Text(verbatim: "/ \(target)").font(.caption2).opacity(0.7)
                        }
                        .foregroundStyle(.white)
                    }
                    .frame(width: 92, height: 92)
                    Text("widget.tasbeeh.tap").font(.caption2.weight(.semibold)).foregroundStyle(MihrabPalette.goldLight.opacity(0.85))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(entry.preset.arabic))
        .accessibilityValue(Text(verbatim: "\(entry.count)"))
    }
}
