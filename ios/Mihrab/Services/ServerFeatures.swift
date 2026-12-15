import Foundation
import Observation
import UIKit
import UserNotifications

/// Server features that keep the app current without an update: the official Hijri date per
/// country, the hadith of the day, urgent announcements shown as an alert, and remote
/// notifications (once the app is signed with push enabled).
@MainActor
enum ServerSync {
    /// Official Hijri offsets (moon-sighting announcements). Returns true when they changed.
    @discardableResult
    static func refreshHijri(api: APIClient) async -> Bool {
        struct Offsets: Decodable { let `default`: Int; let countries: [String: Int] }
        guard let offsets = try? await api.get("v1/hijri", as: Offsets.self) else { return false }
        let changed = SharedStore.shared.setOfficialHijri(default: offsets.default, countries: offsets.countries)
        if changed { DiagnosticLog.shared.record("hijri", "official offsets updated") }
        return changed
    }

    /// Announcements marked urgent appear once as an alert on the device.
    static func notifyUrgent(_ announcements: [Announcement]) async {
        let key = "announcements.alerted" // l10n-ignore (UserDefaults key)
        var seen = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        let fresh = announcements.filter { $0.urgent == true && !seen.contains($0.id) }
        guard !fresh.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        for a in fresh {
            seen.insert(a.id)
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { continue }
            let content = UNMutableNotificationContent()
            content.title = a.title
            content.body = a.body
            content.sound = .default
            content.threadIdentifier = "announcement"
            try? await center.add(UNNotificationRequest(identifier: "announcement-\(a.id)", content: content, trigger: nil))
        }
        UserDefaults.standard.set(Array(Array(seen).suffix(200)), forKey: key)
    }
}

/// The hadith of the day from the server (HadeethEnc, in the app's language), cached per day.
/// Falls back to the hadiths bundled in the app.
@MainActor
@Observable
final class DailyHadithService {
    static let shared = DailyHadithService()

    struct Hadith: Codable, Equatable {
        let id: String
        let title: String
        let text: String
        let attribution: String
        let grade: String
        let explanation: String
        let hints: [String]?
        let day: String?
    }

    private(set) var today: Hadith?
    private let cacheKey = "hadith.daily.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode(Hadith.self, from: data), cached.day == Self.dayKey() {
            today = cached
        }
    }

    private static func dayKey() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    func load() async {
        if let today, today.day == Self.dayKey() { return }
        guard let api = APIClient(),
              let h = try? await api.get("v1/hadith/daily?lang=\(L10n.languageCode)", as: Hadith.self),
              !h.text.isEmpty else { return }
        today = h
        if let data = try? JSONEncoder().encode(h) { UserDefaults.standard.set(data, forKey: cacheKey) }
    }
}

/// Registers the device for remote notifications with the server (when push is enabled in the
/// app's signing; otherwise iOS declines and nothing is sent).
@MainActor
enum PushRegistration {
    static func requestIfAllowed() {
        Task {
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            guard status == .authorized || status == .provisional else { return }
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    static func didRegister(token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        guard !AnalyticsService.isTestRun, let api = APIClient() else { return }
        let body: [String: Any] = [
            "install": AnalyticsService.shared.installID,
            "token": hex,
            "language": L10n.languageCode,
            "country": SharedStore.shared.settings.location?.countryCode ?? "",
            "sandbox": isSandbox,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: api.base.appendingPathComponent("v1/push/register"))
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        Task {
            let ok = ((try? await api.session.data(for: request))?.1 as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false
            DiagnosticLog.shared.record("push", ok ? "registered" : "registration failed")
        }
    }

    static func didFail(_ error: Error) {
        DiagnosticLog.shared.record("push", "not available: \((error as NSError).code)")
    }

    /// Development-signed builds get sandbox tokens.
    private static var isSandbox: Bool {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1) else { return false }
        return text.contains("<key>aps-environment</key>") && text.contains("<string>development</string>")
    }
}

final class MihrabAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Unit tests run inside the app; their own crash handling stays in charge there.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil { // l10n-ignore (environment key)
            CrashCapture.install()
            HangWatchdog.shared.start()
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushRegistration.didRegister(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in PushRegistration.didFail(error) }
    }
}
