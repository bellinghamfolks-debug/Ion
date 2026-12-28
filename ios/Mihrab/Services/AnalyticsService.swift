import Foundation
import SwiftUI
import UIKit
import UserNotifications
import CoreLocation
import PrayerKit

/// Anonymous usage statistics for the developer, sent at most once a day.
///
/// What is sent: a random install ID made on this device (not linked to the person or the
/// Apple account), how many times each feature was used that day, the app and iOS versions,
/// the device model, the app language, the country code of the chosen city, a few settings
/// (calculation method, Asr school, theme, reciter, adhan sound) and accessibility switches.
/// Never sent: location coordinates, city name, Quran reading, dhikr text, assistant questions,
/// anything typed. The switch in Settings › Privacy turns it off; nothing is collected while off.
@MainActor
final class AnalyticsService {
    static let shared = AnalyticsService()

    private let defaults = UserDefaults.standard
    private enum K {
        static let enabled = "analytics.enabled"
        static let install = "analytics.install"
        static let counts = "analytics.counts"
        static let lastSent = "analytics.lastSentDay"
        static let pendingErase = "analytics.pendingErase"
    }

    var isEnabled: Bool {
        get { defaults.object(forKey: K.enabled) as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: K.enabled)
            if !newValue { defaults.removeObject(forKey: K.counts) }
        }
    }

    /// One random ID per device, made on the device. It lives in the Keychain, so it stays the
    /// same when the app is deleted and installed again or a new build replaces it; statistics
    /// and diagnostic reports from this device carry the same ID. Reset with "Erase all data".
    var installID: String {
        if let id = KeychainStore.get(K.install), !id.isEmpty {
            if defaults.string(forKey: K.install) != id { defaults.set(id, forKey: K.install) }
            return id
        }
        let id = defaults.string(forKey: K.install) ?? UUID().uuidString.lowercased()
        KeychainStore.set(id, for: K.install)
        defaults.set(id, forKey: K.install)
        return id
    }

    /// Simulators and automated test runs never send anything, so they are not counted as devices.
    nonisolated static var isTestRun: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        let info = ProcessInfo.processInfo
        return info.environment["XCTestConfigurationFilePath"] != nil
            || info.arguments.contains { $0.hasPrefix("-uitest") }
        #endif
    }

    /// Counts one use of a feature (names are fixed identifiers, never user text).
    func count(_ event: String, by n: Int = 1) {
        guard isEnabled, n > 0 else { return }
        var counts = (defaults.dictionary(forKey: K.counts) as? [String: Int]) ?? [:]
        counts[event, default: 0] += n
        defaults.set(counts, forKey: K.counts)
    }

    func resetIdentity() {
        // What the server keeps under the old ID goes too; asked again later if there is no connection.
        if let old = KeychainStore.get(K.install), !old.isEmpty { defaults.set(old, forKey: K.pendingErase) }
        Task { await sendPendingErase() }
        KeychainStore.remove(K.install)
        defaults.removeObject(forKey: K.install)
        defaults.removeObject(forKey: K.counts)
        defaults.removeObject(forKey: K.lastSent)
    }

    /// Asks the server to delete the device's record, notification token and reports.
    func sendPendingErase() async {
        struct Body: Encodable, Sendable { let install: String }
        struct Reply: Decodable, Sendable { let ok: Bool }
        guard let old = defaults.string(forKey: K.pendingErase), !Self.isTestRun, let api = APIClient() else { return }
        guard (try? await api.post("v1/privacy/erase", body: Body(install: old), token: nil, as: Reply.self))?.ok == true else { return }
        if defaults.string(forKey: K.pendingErase) == old { defaults.removeObject(forKey: K.pendingErase) }
    }

    /// Sends the counts gathered since the last report, once per day.
    func sendIfDue(settings: SharedSettings, extra: [String: Any] = [:]) async {
        await sendPendingErase()
        guard isEnabled, !Self.isTestRun, let api = APIClient() else { return }
        let today = TasbeehStore.dayKey()
        guard defaults.string(forKey: K.lastSent) != today else { return }
        let counts = (defaults.dictionary(forKey: K.counts) as? [String: Int]) ?? [:]
        let notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let locationStatus = CLLocationManager().authorizationStatus
        let locationAuthorized = locationStatus == .authorizedWhenInUse || locationStatus == .authorizedAlways
        var body: [String: Any] = [
            "install": installID,
            "appVersion": AppConfig.appVersion,
            "build": AppConfig.buildID,
            "os": "iOS \(UIDevice.current.systemVersion)",
            "device": Self.deviceModel,
            "language": Bundle.main.preferredLocalizations.first ?? "unknown",
            "region": settings.location?.countryCode ?? "none",
            "method": settings.calculation.method.rawValue,
            "asr": settings.calculation.asr.rawValue,
            "numerals": settings.numerals.rawValue,
            "theme": defaults.string(forKey: "ui.theme") ?? "system",
            "quranTheme": defaults.string(forKey: "quran.theme").flatMap { $0.isEmpty ? nil : $0 } ?? "auto",
            "reciter": defaults.string(forKey: "quran.reciter") ?? "alafasy",
            "adhanSound": settings.reminders.fajr.soundID,
            "voiceOver": UIAccessibility.isVoiceOverRunning,
            "boldText": UIAccessibility.isBoldTextEnabled,
            "reduceMotion": UIAccessibility.isReduceMotionEnabled,
            "largeText": UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory,
            "trackingEnabled": defaults.object(forKey: "worship.enabled") as? Bool ?? true,
            "locationAuthorized": locationAuthorized,
            "notificationsAllowed": notificationStatus == .authorized || notificationStatus == .provisional,
            "events": counts,
        ]
        for (k, v) in extra { body[k] = v }
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: api.base.appendingPathComponent("v1/analytics"))
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AppConfig.appVersion, forHTTPHeaderField: "X-App-Version")
        let status: Int
        do {
            let (_, response) = try await api.session.data(for: request)
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            DiagnosticLog.shared.record("analytics", "upload failed (\((error as NSError).domain) \((error as NSError).code)); will retry")
            return
        }
        guard (200..<300).contains(status) else {
            DiagnosticLog.shared.record("analytics", "upload failed (HTTP \(status)); will retry")
            return
        }
        // Counts that arrived while uploading are kept for the next report.
        var now = (defaults.dictionary(forKey: K.counts) as? [String: Int]) ?? [:]
        for (k, v) in counts { now[k] = max(0, (now[k] ?? 0) - v); if now[k] == 0 { now.removeValue(forKey: k) } }
        defaults.set(now, forKey: K.counts)
        defaults.set(today, forKey: K.lastSent)
    }

    /// e.g. "iPhone15,2" (the hardware identifier, not the user-chosen device name).
    nonisolated static var deviceModel: String {
        var info = utsname()
        uname(&info)
        let mirror = Mirror(reflecting: info.machine)
        let id = mirror.children.reduce(into: "") { s, e in
            if let v = e.value as? Int8, v != 0 { s.append(Character(UnicodeScalar(UInt8(v)))) }
        }
        return id.isEmpty ? "unknown" : id
    }
}

extension View {
    /// Counts a visit to a screen in the anonymous statistics.
    func trackScreen(_ name: String) -> some View {
        onAppear {
            AnalyticsService.shared.count("screen_\(name)")
            CrashCapture.noteScreen(name)
        }
    }
}

