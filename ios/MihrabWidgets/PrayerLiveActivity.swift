import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents
import PrayerKit

/// Lock Screen and Dynamic Island countdown to the next prayer, in Mihrab's colours: the sky of
/// the coming prayer, its glyph, the countdown in serif numerals and a gold progress thread.
struct PrayerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerActivityAttributes.self) { context in
            let s = context.state
            let prayer = Prayer(rawValue: s.prayerKey)
            let sky = SkyModel.representative(prayer)
            ZStack {
                SkyCanvas(sky: sky, showsSkyline: true)
                LinearGradient(colors: [.black.opacity(0.35), .black.opacity(0.1)], startPoint: .leading, endPoint: .trailing)
                HStack(spacing: 14) {
                    ZStack {
                        StarPolygon(points: 8, innerRatio: 0.84).fill(MihrabPalette.goldLeaf)
                        GlyphView(prayer?.glyph ?? .prayer, size: 24, weight: 1.2).foregroundStyle(MihrabPalette.ink)
                    }
                    .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.prayerName).font(.system(.title3, design: .serif).weight(.semibold))
                        Text(s.placeName).font(.caption).opacity(0.85)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(timerInterval: Date()...max(Date(), s.targetDate), countsDown: true)
                            .font(.system(.title2, design: .serif).weight(.semibold).monospacedDigit())
                            .multilineTextAlignment(.trailing)
                        ProgressView(timerInterval: s.periodStart...max(s.periodStart.addingTimeInterval(1), s.targetDate), countsDown: false)
                            .labelsHidden()
                            .tint(MihrabPalette.goldLight)
                            .frame(width: 100)
                    }
                }
                .padding()
                .foregroundStyle(.white)
            }
            .activityBackgroundTint(MihrabPalette.night)
            .activitySystemActionForegroundColor(MihrabPalette.goldLight)
            .accessibilityElement(children: .combine)
        } dynamicIsland: { context in
            let s = context.state
            let glyph = Prayer(rawValue: s.prayerKey)?.glyph ?? .prayer
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        GlyphView(glyph, size: 22, weight: 1.2).foregroundStyle(MihrabPalette.goldLight)
                        Text(s.prayerName).font(.system(.headline, design: .serif))
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(Date(), s.targetDate), countsDown: true)
                        .font(.system(.title3, design: .serif).weight(.semibold).monospacedDigit())
                        .foregroundStyle(MihrabPalette.goldLight)
                        .frame(maxWidth: 96)
                        .multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        ProgressView(timerInterval: s.periodStart...max(s.periodStart.addingTimeInterval(1), s.targetDate), countsDown: false)
                            .labelsHidden()
                            .tint(MihrabPalette.goldLight)
                        HStack(spacing: 6) {
                            GlyphView(.location, size: 11)
                            Text(s.placeName).font(.caption)
                        }
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                GlyphView(glyph, size: 16, weight: 1.2).foregroundStyle(MihrabPalette.goldLight)
            } compactTrailing: {
                Text(timerInterval: Date()...max(Date(), s.targetDate), countsDown: true)
                    .font(.system(.footnote, design: .serif).weight(.semibold).monospacedDigit())
                    .foregroundStyle(MihrabPalette.goldLight)
                    .frame(maxWidth: 54)
            } minimal: {
                GlyphView(glyph, size: 15, weight: 1.2).foregroundStyle(MihrabPalette.goldLight)
            }
            .keylineTint(MihrabPalette.gold)
            .widgetURL(URL(string: "mihrab://prayer"))
        }
    }
}

/// iOS 18 Control Center / Lock Screen control that opens the Qibla compass.
@available(iOS 18.0, *)
struct QiblaControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "QiblaControl") {
            ControlWidgetButton(action: OpenQiblaControlIntent()) {
                Label("intent.qibla.short", systemImage: "location.north.line")
            }
        }
        .displayName("intent.qibla.title")
    }
}

@available(iOS 18.0, *)
struct OpenQiblaControlIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.qibla.title"
    static let openAppWhenRun = true
    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(URL(string: "mihrab://qibla")!))
    }
}
