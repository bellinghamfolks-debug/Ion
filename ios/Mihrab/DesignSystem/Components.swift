import SwiftUI
import PrayerKit

/// A rounded card used across the app.
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.spacing
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(.separator.opacity(0.4)))
    }
}

struct SectionTitle: View {
    let key: LocalizedStringKey
    var systemImage: String?
    var body: some View {
        Label {
            Text(key).font(.headline)
        } icon: {
            if let systemImage { Image(systemName: systemImage).foregroundStyle(Theme.accent) }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// Shown while content is loading.
struct LoadingStateView: View {
    var messageKey: LocalizedStringKey = "state.loading"
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(messageKey).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .accessibilityElement(children: .combine)
    }
}

/// Empty, error and offline states with a clear next step.
struct MessageStateView: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            if let actionTitle, let action { Button(actionTitle, action: action).buttonStyle(.borderedProminent) }
        }
    }
}

/// Circular progress used by trackers and goals; VoiceOver reads the value as a percentage.
struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 8
    var tint: Color = Theme.accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: progress)
        }
        .accessibilityElement()
        .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }
}

/// The sun's path across the day, with markers for sunrise, Dhuhr, Asr and Maghrib.
struct SunArcView: View {
    let times: PrayerTimes
    let now: Date
    var foreground: Color = .white
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fraction: Double {
        let total = times.maghrib.timeIntervalSince(times.sunrise)
        guard total > 0 else { return 0 }
        return now.timeIntervalSince(times.sunrise) / total
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let point: (Double) -> CGPoint = { t in
                let x = w * t
                let y = h - sin(.pi * t) * (h - 8)
                return CGPoint(x: x, y: y)
            }
            ZStack {
                Path { p in
                    p.move(to: point(0))
                    for i in 1...60 { p.addLine(to: point(Double(i) / 60)) }
                }
                .stroke(foreground.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [4, 5]))
                Rectangle().fill(foreground.opacity(0.25)).frame(height: 1).position(x: w / 2, y: h)
                if fraction >= 0 && fraction <= 1 {
                    Circle()
                        .fill(Theme.gold)
                        .frame(width: 18, height: 18)
                        .shadow(color: Theme.gold.opacity(0.7), radius: reduceMotion ? 0 : 8)
                        .position(point(fraction))
                } else {
                    Image(systemName: "moon.fill").foregroundStyle(foreground.opacity(0.8)).position(x: w / 2, y: h * 0.35)
                }
            }
        }
        .frame(height: 70)
        .flipsForRightToLeftLayoutDirection(true)
        .accessibilityElement()
        .accessibilityLabel(Text("home.sunPosition"))
        .accessibilityValue(Text(fraction >= 0 && fraction <= 1 ? "home.sunPosition.day" : "home.sunPosition.night"))
    }
}

/// Live countdown that updates every second without re-rendering the whole screen.
struct CountdownText: View {
    let target: Date
    var font: Font = .system(.largeTitle, design: .rounded).monospacedDigit().weight(.semibold)

    var body: some View {
        Text(timerInterval: Date()...max(Date(), target), countsDown: true)
            .font(font)
            .accessibilityLabel(Text(TimeText.spokenDuration(target.timeIntervalSinceNow)))
    }
}

struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.25 : 0.15), in: Capsule())
            .foregroundStyle(Theme.accent)
    }
}

/// Attribution line shown under religious content.
struct SourceLine: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "checkmark.seal")
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text(L10n.t("source.prefix") + " " + text))
    }
}
