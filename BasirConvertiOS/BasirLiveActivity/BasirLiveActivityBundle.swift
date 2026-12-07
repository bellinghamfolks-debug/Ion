import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BasirLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        BasirJobLiveActivity()
        BasirLatestResultWidget()
        if #available(iOS 18.0, *) {
            BasirScanControl()
            BasirReadLatestControl()
        }
    }
}

struct BasirJobLiveActivity: Widget {
    private let accent = Color(red: 0.36, green: 0.86, blue: 1.00)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BasirJobActivityAttributes.self) { context in
            LockScreenJobView(attributes: context.attributes, state: context.state, accent: accent,
                              isStale: context.isStale)
                .environment(\.layoutDirection, context.attributes.isArabic ? .rightToLeft : .leftToRight)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(accent)
        } dynamicIsland: { context in
            let state = context.state
            let attributes = context.attributes
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: icon(for: state))
                        .font(.title2)
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(state.percent)%")
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(attributes.fileName)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(state.percent), total: 100).tint(accent)
                        Text(state.statusText)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(2)
                    }
                    .environment(\.layoutDirection, attributes.isArabic ? .rightToLeft : .leftToRight)
                }
            } compactLeading: {
                Image(systemName: icon(for: state))
                    .foregroundStyle(accent)
                    .accessibilityLabel(state.stepTitle)
            } compactTrailing: {
                Text("\(state.percent)%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(accent)
            } minimal: {
                ProgressView(value: Double(state.percent), total: 100)
                    .progressViewStyle(.circular)
                    .tint(accent)
                    .accessibilityLabel(state.statusText)
            }
        }
    }

    private func icon(for state: BasirJobActivityAttributes.ContentState) -> String {
        if state.isFinished { return state.succeeded ? "checkmark.circle.fill" : "xmark.octagon.fill" }
        if state.isPaused { return "pause.circle.fill" }
        switch state.stepIndex {
        case 0: return "arrow.up.doc"
        case 1: return "text.viewfinder"
        case 2: return "checkmark.shield"
        case 3: return "doc.richtext"
        default: return "arrow.down.doc"
        }
    }
}

private struct LockScreenJobView: View {
    let attributes: BasirJobActivityAttributes
    let state: BasirJobActivityAttributes.ContentState
    let accent: Color
    var isStale: Bool = false

    private var arabic: Bool { attributes.isArabic }

    /// The bar moves on its own toward the server's expected finish.
    private var estimatedRange: ClosedRange<Date>? {
        guard !state.isFinished, !state.isPaused, let start = state.startedAt, let end = state.estimatedEnd,
              end > start else { return nil }
        return start...end
    }

    private func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: arabic ? "ar" : "en")
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "eye.circle.fill")
                    .font(.title3)
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)
                Text(attributes.fileName)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(state.percent)%")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white)
            }
            if let range = estimatedRange, !isStale {
                ProgressView(timerInterval: range, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(accent)
                .accessibilityHidden(true)
                Text(arabic ? "تقدير: يُتوقع الانتهاء نحو الساعة \(clock(range.upperBound))"
                            : "Estimate: expected to finish around \(clock(range.upperBound))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                ProgressView(value: Double(state.percent), total: 100).tint(accent)
                    .accessibilityHidden(true)
            }
            if isStale && !state.isFinished {
                Text(arabic ? "قد تكون هذه المعلومات قديمة. افتح بصير لمعرفة الحالة الآن."
                            : "This may be out of date. Open Basir to see the current status.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent)
            }
            HStack(spacing: 6) {
                ForEach(Array(attributes.stepNames.enumerated()), id: \.offset) { index, name in
                    Text(name)
                        .font(.caption2.weight(index == state.stepIndex ? .bold : .regular))
                        .foregroundStyle(index < state.stepIndex || state.isFinished && state.succeeded
                                         ? accent
                                         : (index == state.stepIndex ? .white : .white.opacity(0.55)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            Text(state.statusText)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(2)
            if !state.isFinished, !state.isPaused, let started = state.startedAt {
                // Ticks by itself: proof the task is alive between updates.
                HStack(spacing: 4) {
                    Text(attributes.isArabic ? "مضى" : "Elapsed")
                    Text(timerInterval: started...Date.distantFuture, countsDown: false)
                        .monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}
