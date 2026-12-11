import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents
import PrayerKit

/// Lock Screen and Dynamic Island countdown to the next prayer.
struct PrayerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerActivityAttributes.self) { context in
            let s = context.state
            HStack(spacing: 14) {
                Image(systemName: symbol(s.prayerKey)).font(.title)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.prayerName).font(.headline)
                    Text(s.placeName).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(timerInterval: Date()...max(Date(), s.targetDate), countsDown: true)
                        .font(.title2.bold().monospacedDigit())
                        .multilineTextAlignment(.trailing)
                    ProgressView(timerInterval: s.periodStart...max(s.periodStart.addingTimeInterval(1), s.targetDate), countsDown: false)
                        .labelsHidden()
                        .frame(width: 90)
                }
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.05, green: 0.15, blue: 0.22))
            .activitySystemActionForegroundColor(.white)
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(s.prayerName, systemImage: symbol(s.prayerKey)).font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(Date(), s.targetDate), countsDown: true)
                        .font(.headline.monospacedDigit())
                        .frame(maxWidth: 80)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(s.placeName).font(.caption).foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: symbol(s.prayerKey))
            } compactTrailing: {
                Text(timerInterval: Date()...max(Date(), s.targetDate), countsDown: true)
                    .monospacedDigit()
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: symbol(s.prayerKey))
            }
            .widgetURL(URL(string: "mihrab://prayer"))
        }
    }

    private func symbol(_ key: String) -> String { Prayer(rawValue: key)?.symbolName ?? "clock" }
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
