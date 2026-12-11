import Foundation
import UIKit
import AVFoundation
import PrayerKit
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif
#if canImport(MetricKit)
import MetricKit
#endif

/// Haptic feedback that respects the user's setting.
@MainActor
enum Haptics {
    static var enabled = true
    static func tap() { guard enabled else { return }; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { guard enabled else { return }; UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func aligned() { guard enabled else { return }; UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
    static func warning() { guard enabled else { return }; UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

/// Spoken feedback for accessibility features (spoken countdown, audio Qibla guidance).
/// Uses VoiceOver announcements when VoiceOver is running, and speech otherwise.
@MainActor
final class SpeechService {
    static let shared = SpeechService()
    private let synth = AVSpeechSynthesizer()

    func say(_ text: String) {
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: text)
            return
        }
        synth.stopSpeaking(at: .word)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: L10n.isArabic ? "ar-SA" : "en-US")
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}

/// Keeps widgets and the Live Activity in step with the app.
@MainActor
enum WidgetBridge {
    static func reload() { WidgetCenter.shared.reloadAllTimelines() }

    static func updateTodayProgress(prayedCount: Int, day: String) {
        SharedStore.shared.set(prayedCount, for: SharedKeys.prayersLoggedToday)
        SharedStore.shared.set(day, for: SharedKeys.prayersLoggedDay)
        WidgetCenter.shared.reloadTimelines(ofKind: "PrayerProgressWidget")
    }
}

@MainActor
final class LiveActivityService {
    static let shared = LiveActivityService()

    var isSupported: Bool {
        #if canImport(ActivityKit)
        return ActivityAuthorizationInfo().areActivitiesEnabled
        #else
        return false
        #endif
    }

    /// Starts or updates the countdown to the next prayer. Live Activities last up to
    /// about 8 hours, so the app refreshes it each time it becomes active.
    func update(moment: PrayerMoment, placeName: String) {
        #if canImport(ActivityKit)
        let state = PrayerActivityAttributes.ContentState(prayerKey: moment.next.rawValue, prayerName: moment.next.localizedName,
                                                          targetDate: moment.nextTime, periodStart: moment.periodStart,
                                                          placeName: placeName)
        let content = ActivityContent(state: state, staleDate: moment.nextTime.addingTimeInterval(15 * 60))
        if let activity = Activity<PrayerActivityAttributes>.activities.first {
            Task { await activity.update(content) }
        } else if isSupported {
            _ = try? Activity.request(attributes: PrayerActivityAttributes(), content: content, pushType: nil)
        }
        #endif
    }

    func endAll() {
        #if canImport(ActivityKit)
        for activity in Activity<PrayerActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        #endif
    }
}

/// Opt-in diagnostics: MetricKit crash and hang reports, sent without any personal data.
final class DiagnosticsService: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = DiagnosticsService()
    static let optInKey = "diagnostics.optIn"

    var isOptedIn: Bool {
        get { UserDefaults.standard.bool(forKey: Self.optInKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.optInKey) }
    }

    func start() { MXMetricManager.shared.add(self) }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard isOptedIn, let api = APIClient() else { return }
        for payload in payloads {
            struct Body: Encodable { let appVersion: String; let os: String; let kind: String; let report: String }
            struct OK: Decodable { let ok: Bool }
            let json = String(data: payload.jsonRepresentation(), encoding: .utf8) ?? ""
            let body = Body(appVersion: AppConfig.appVersion, os: ProcessInfo.processInfo.operatingSystemVersionString,
                            kind: "metrickit-diagnostic", report: String(json.prefix(200_000)))
            Task { _ = try? await api.post("v1/diagnostics", body: body, as: OK.self) }
        }
    }
}
