import WidgetKit
import SwiftUI
import PrayerKit

@main
struct MihrabWatchWidgetBundle: WidgetBundle {
    var body: some Widget { WatchNextPrayerComplication() }
}

struct WatchPrayerEntry: TimelineEntry {
    let date: Date
    let moment: PrayerMoment?
    let settings: SharedSettings
}

struct WatchPrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchPrayerEntry { WatchPrayerEntry(date: Date(), moment: nil, settings: SharedSettings()) }
    func getSnapshot(in context: Context, completion: @escaping (WatchPrayerEntry) -> Void) {
        let s = SharedStore.shared.settings
        completion(WatchPrayerEntry(date: Date(), moment: ScheduleEngine.moment(at: Date(), settings: s), settings: s))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchPrayerEntry>) -> Void) {
        let s = SharedStore.shared.settings
        let now = Date()
        let dates = [now] + ScheduleEngine.upcomingInstants(from: now, days: 2, settings: s).map { $0.1 }
        let entries = dates.map { WatchPrayerEntry(date: $0, moment: ScheduleEngine.moment(at: $0.addingTimeInterval(1), settings: s), settings: s) }
        completion(Timeline(entries: entries, policy: .after(dates.last ?? now.addingTimeInterval(6 * 3600))))
    }
}

struct WatchNextPrayerComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WatchNextPrayer", provider: WatchPrayerProvider()) { entry in
            WatchComplicationView(entry: entry).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("widget.next.name")
        .description("widget.next.description")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct WatchComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchPrayerEntry

    var body: some View {
        if let m = entry.moment, let zone = entry.settings.location?.timeZone {
            let time = TimeText.time(m.nextTime, zone: zone, settings: entry.settings)
            switch family {
            case .accessoryInline:
                Text(verbatim: "\(m.next.localizedName) \(time)")
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    HStack(spacing: 4) {
                        GlyphView(m.next.glyph, size: 15)
                        Text(m.next.localizedName).font(.system(.headline, design: .serif))
                    }
                    .widgetAccentable()
                    Text(time)
                    Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true).monospacedDigit()
                }
            case .accessoryCorner:
                GlyphView(m.next.glyph, size: 20)
                    .widgetAccentable()
                    .widgetLabel { Text(verbatim: "\(m.next.localizedName) \(time)") }
            default:
                Gauge(value: m.progress(at: entry.date)) { GlyphView(m.next.glyph, size: 10) } currentValueLabel: {
                    VStack(spacing: 0) {
                        GlyphView(m.next.glyph, size: 11)
                        Text(m.nextTime, style: .timer).font(.system(size: 9)).monospacedDigit()
                    }
                }
                .gaugeStyle(.accessoryCircularCapacity)
            }
        } else {
            GlyphView(.location, size: 18)
        }
    }
}
