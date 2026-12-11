import WidgetKit
import SwiftUI
import PrayerKit

@main
struct MihrabWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextPrayerWidget()
        TodayScheduleWidget()
        PrayerProgressWidget()
        DailyAyahWidget()
        PrayerLiveActivity()
        if #available(iOS 18.0, *) { QiblaControlWidget() }
    }
}

// MARK: - Timeline

struct PrayerEntry: TimelineEntry {
    let date: Date
    let moment: PrayerMoment?
    let settings: SharedSettings
}

/// One entry at each prayer boundary for the next day, so the widget is always correct
/// without waking the app. Countdowns use Text(timerInterval:) which updates on its own.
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
        var dates = [now]
        dates += ScheduleEngine.upcomingInstants(from: now, days: 2, settings: settings).map { $0.1 }
        let entries = dates.map { d in
            PrayerEntry(date: d, moment: ScheduleEngine.moment(at: d.addingTimeInterval(1), settings: settings), settings: settings)
        }
        let refresh = dates.last ?? now.addingTimeInterval(6 * 3600)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }
}

// MARK: - Next prayer (home, lock screen, StandBy)

struct NextPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextPrayerWidget", provider: PrayerTimelineProvider()) { entry in
            NextPrayerWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground(prayer: entry.moment?.current) }
        }
        .configurationDisplayName("widget.next.name")
        .description("widget.next.description")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WidgetBackground: View {
    let prayer: Prayer?
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        if mode == .fullColor {
            LinearGradient(colors: WidgetTheme.colors(for: prayer), startPoint: .top, endPoint: .bottom)
        } else {
            Color.clear
        }
    }
}

enum WidgetTheme {
    static func colors(for prayer: Prayer?) -> [Color] {
        switch prayer {
        case .fajr: return [Color(red: 0.16, green: 0.22, blue: 0.42), Color(red: 0.45, green: 0.36, blue: 0.55)]
        case .sunrise, .dhuhr: return [Color(red: 0.10, green: 0.45, blue: 0.55), Color(red: 0.22, green: 0.60, blue: 0.62)]
        case .asr: return [Color(red: 0.62, green: 0.45, blue: 0.20), Color(red: 0.78, green: 0.58, blue: 0.30)]
        case .maghrib: return [Color(red: 0.55, green: 0.25, blue: 0.30), Color(red: 0.80, green: 0.45, blue: 0.32)]
        default: return [Color(red: 0.05, green: 0.10, blue: 0.22), Color(red: 0.10, green: 0.18, blue: 0.34)]
        }
    }
}

struct NextPrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    var body: some View {
        if let m = entry.moment, let zone = entry.settings.location?.timeZone {
            let time = TimeText.time(m.nextTime, zone: zone, settings: entry.settings)
            switch family {
            case .accessoryInline:
                Text(verbatim: "\(m.next.localizedName) \(time)")
            case .accessoryCircular:
                Gauge(value: m.progress(at: entry.date)) {
                    Image(systemName: m.next.symbolName)
                } currentValueLabel: {
                    Text(m.nextTime, style: .timer).font(.system(size: 10)).monospacedDigit()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    Label(m.next.localizedName, systemImage: m.next.symbolName).font(.headline).widgetAccentable()
                    Text(time)
                    Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true).monospacedDigit()
                }
            case .systemMedium:
                HStack {
                    hero(m, time: time)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        ForEach(Prayer.allCases) { p in
                            HStack {
                                Text(p.localizedName)
                                Text(TimeText.time(m.today.time(for: p), zone: zone, settings: entry.settings)).monospacedDigit()
                            }
                            .font(.caption)
                            .fontWeight(p == m.next ? .bold : .regular)
                            .opacity(m.today.time(for: p) < entry.date && p != m.next ? 0.6 : 1)
                        }
                    }
                }
                .foregroundStyle(.white)
            default:
                hero(m, time: time).foregroundStyle(.white)
            }
        } else {
            VStack {
                Image(systemName: "location.slash")
                Text("widget.noLocation").font(.caption).multilineTextAlignment(.center)
            }
        }
    }

    private func hero(_ m: PrayerMoment, time: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("widget.next", systemImage: m.next.symbolName).font(.caption).opacity(0.85)
            Text(m.next.localizedName).font(.title2.bold())
            Text(time).font(.headline)
            Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true)
                .font(.caption.monospacedDigit()).opacity(0.85)
            Text(TimeText.hijri(m.hijri, settings: entry.settings)).font(.caption2).opacity(0.75)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Today's schedule (large)

struct TodayScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayScheduleWidget", provider: PrayerTimelineProvider()) { entry in
            TodayScheduleView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground(prayer: entry.moment?.current) }
        }
        .configurationDisplayName("widget.today.name")
        .description("widget.today.description")
        .supportedFamilies([.systemLarge])
    }
}

struct TodayScheduleView: View {
    let entry: PrayerEntry
    var body: some View {
        if let m = entry.moment, let loc = entry.settings.location {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(loc.name).font(.headline)
                        Text(TimeText.hijri(m.hijri, settings: entry.settings)).font(.caption)
                    }
                    Spacer()
                    Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true)
                        .font(.title3.bold().monospacedDigit()).multilineTextAlignment(.trailing)
                }
                Divider().overlay(.white.opacity(0.4))
                ForEach(Prayer.allCases) { p in
                    HStack {
                        Image(systemName: p.symbolName).frame(width: 24)
                        Text(p.localizedName)
                        Spacer()
                        Text(TimeText.time(m.today.time(for: p), zone: loc.timeZone, settings: entry.settings)).monospacedDigit()
                    }
                    .font(p == m.next ? .headline : .body)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background(p == m.next ? Color.white.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .foregroundStyle(.white)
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
            Gauge(value: Double(entry.done), in: 0...5) {
                Text("widget.progress.label")
            } currentValueLabel: {
                Text(verbatim: "\(entry.done)/5")
            }
            .gaugeStyle(.accessoryCircular)
            .widgetAccentable()
            .accessibilityLabel(Text(String(format: NSLocalizedString("widget.progress.a11y", comment: ""), entry.done)))
            .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("widget.progress.name")
        .description("widget.progress.description")
        .supportedFamilies([.accessoryCircular, .systemSmall])
    }
}

// MARK: - Daily ayah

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
            VStack(alignment: .trailing, spacing: 8) {
                if let text = entry.text {
                    Text(text).font(.system(.body, design: .serif)).multilineTextAlignment(.trailing).minimumScaleFactor(0.6)
                    if let ref = entry.reference { Text(ref).font(.caption).foregroundStyle(.secondary) }
                } else {
                    Text("widget.ayah.openApp").font(.caption)
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .widgetURL(entry.reference.flatMap { URL(string: "mihrab://quran/\($0.replacingOccurrences(of: ":", with: "/"))") })
            .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("widget.ayah.name")
        .description("widget.ayah.description")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
