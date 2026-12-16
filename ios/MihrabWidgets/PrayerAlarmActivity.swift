#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

/// A snoozed prayer alarm on the Lock Screen and in the Dynamic Island: which prayer and the
/// time left until it rings again. The ringing alarm itself is drawn by the system.
@available(iOS 26.1, *)
struct PrayerAlarmActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<PrayerAlarmMetadata>.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "alarm.fill")
                    .font(.title2)
                    .foregroundStyle(context.attributes.tintColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: context.attributes.metadata?.title ?? "")
                        .font(.headline)
                    Text(context.attributes.metadata?.prayerTime ?? Date(), style: .time)
                        .font(.caption)
                        .opacity(0.8)
                }
                Spacer()
                Self.remaining(context.state)
                    .font(.system(.title2, design: .serif).weight(.semibold).monospacedDigit())
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.55))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "alarm.fill").font(.title2).foregroundStyle(context.attributes.tintColor)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(verbatim: context.attributes.metadata?.title ?? "").font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Self.remaining(context.state).font(.title3.monospacedDigit())
                }
            } compactLeading: {
                Image(systemName: "alarm.fill").foregroundStyle(context.attributes.tintColor)
            } compactTrailing: {
                Self.remaining(context.state).monospacedDigit().frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "alarm.fill").foregroundStyle(context.attributes.tintColor)
            }
            .keylineTint(context.attributes.tintColor)
        }
    }

    @ViewBuilder
    static func remaining(_ state: AlarmPresentationState) -> some View {
        switch state.mode {
        case .countdown(let countdown):
            Text(timerInterval: Date()...max(Date(), countdown.fireDate), countsDown: true)
                .multilineTextAlignment(.trailing)
        default:
            Image(systemName: "bell.fill")
        }
    }
}
#endif
