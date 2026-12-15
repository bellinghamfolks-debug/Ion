import Foundation
import UIKit
import UserNotifications
import CoreLocation
import OSLog
import MetricKit
import SwiftData
import PrayerKit

/// A small log that survives relaunches (the system log only covers the current run):
/// the last 400 notable events — content checks, scheduling, audio and network failures.
/// Where diagnostic records live: Application Support (kept by iOS, unlike Caches), moved
/// once from the old Caches location.
enum DiagnosticsStorage {
    static let root: URL = {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Diagnostics", isDirectory: true)
        let old = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Diagnostics", isDirectory: true)
        if !fm.fileExists(atPath: dir.path), fm.fileExists(atPath: old.path) {
            try? fm.createDirectory(at: dir.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.moveItem(at: old, to: dir)
        }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = dir
        try? mutable.setResourceValues(values)
        return dir
    }()
}

final class DiagnosticLog: @unchecked Sendable {
    static let shared = DiagnosticLog()
    private let lock = NSLock()
    private let limit = 1000

    private var url: URL { DiagnosticsStorage.root.appendingPathComponent("events.jsonl") }

    /// Writes happen on this queue so that logging never does file work on the main thread.
    private let queue = DispatchQueue(label: "mihrab.diagnostics.log", qos: .utility) // l10n-ignore (queue label)

    func record(_ category: String, _ message: String) {
        let line: [String: String] = ["t": ISO8601DateFormatter().string(from: Date()), "c": category,
                                      "m": String(message.prefix(500)), "b": AppConfig.buildID]
        queue.async { [self] in append(line) }
    }

    /// Waits for pending writes (for the report and tests).
    func flush() { queue.sync {} }

    private func append(_ line: [String: String]) {
        guard let data = try? JSONSerialization.data(withJSONObject: line) else { return }
        lock.lock(); defer { lock.unlock() }
        var lines = (try? String(contentsOf: url, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        // The same event again (e.g. "scheduled 60" on every opening) updates the last line with
        // a count and the first time instead of adding a line.
        if let last = lines.last, var previous = try? JSONSerialization.jsonObject(with: Data(last.utf8)) as? [String: String],
           previous["c"] == line["c"], previous["m"] == line["m"], previous["b"] == line["b"] {
            previous["t0"] = previous["t0"] ?? previous["t"]
            previous["t"] = line["t"]
            previous["n"] = String((Int(previous["n"] ?? "1") ?? 1) + 1)
            if let repeated = try? JSONSerialization.data(withJSONObject: previous) {
                lines[lines.count - 1] = String(decoding: repeated, as: UTF8.self)
                try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
                return
            }
        }
        lines.append(String(decoding: data, as: UTF8.self))
        // Nothing is deleted: when the current file is full, its older half moves to a monthly
        // archive next to it, which stays on the device.
        if lines.count > limit {
            let moved = lines.prefix(lines.count - limit / 2)
            let archive = url.deletingLastPathComponent().appendingPathComponent("events-\(Self.month()).jsonl")
            if let handle = try? FileHandle(forWritingTo: archive) {
                handle.seekToEndOfFile()
                handle.write(Data((moved.joined(separator: "\n") + "\n").utf8))
                try? handle.close()
            } else {
                try? (moved.joined(separator: "\n") + "\n").write(to: archive, atomically: true, encoding: .utf8)
            }
            lines.removeFirst(moved.count)
        }
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private static func month() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM"
        return f.string(from: Date())
    }

    /// Every archived entry (oldest first), for the report.
    func archivedEntries(limit: Int = 2000) -> [[String: String]] {
        flush()
        lock.lock(); defer { lock.unlock() }
        let dir = url.deletingLastPathComponent()
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            .filter { $0.hasPrefix("events-") && $0.hasSuffix(".jsonl") }.sorted()
        var out: [[String: String]] = []
        for name in files {
            let text = (try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)) ?? ""
            out += text.split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: String] }
        }
        return Array(out.suffix(limit))
    }

    func entries() -> [[String: String]] {
        flush()
        lock.lock(); defer { lock.unlock() }
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: String] }
    }

    /// Only for "Erase all my data", which the user asks for explicitly.
    func clear() {
        flush()
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    /// Marks where a new build begins. Nothing is ever removed from the log; every entry also
    /// carries the build it was recorded in, so older problems are told apart from new ones.
    func startSession() {
        let key = "diagnostics.logBuild" // l10n-ignore (UserDefaults key)
        let build = AppConfig.buildID
        if UserDefaults.standard.string(forKey: key) != build {
            UserDefaults.standard.set(build, forKey: key)
            record("app", "———— new build \(AppConfig.appVersion) (\(build)) ————")
        }
    }
}

/// Crash, hang and resource reports from the system (MetricKit). They are kept on the device for
/// the diagnostic report and, when anonymous statistics are on, also sent to the developer.
final class DiagnosticsService: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = DiagnosticsService()

    private var dir: URL {
        let d = DiagnosticsStorage.root.appendingPathComponent("MetricKit", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func start() { MXMetricManager.shared.add(self) }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let data = payload.jsonRepresentation()
            let name = "diag-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(6)).json"
            try? data.write(to: dir.appendingPathComponent(name))
            DiagnosticLog.shared.record("metrickit", "received a system diagnostic (\(data.count) bytes)")
            Task { @MainActor in
                guard AnalyticsService.shared.isEnabled, !AnalyticsService.isTestRun, let api = APIClient() else { return }
                var request = URLRequest(url: api.base.appendingPathComponent("v1/diagnostics"))
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                let body: [String: Any] = ["kind": "metrickit", "appVersion": AppConfig.appVersion,
                                           "install": AnalyticsService.shared.installID, "build": AppConfig.buildID,
                                           "os": "iOS \(UIDevice.current.systemVersion)", "device": AnalyticsService.deviceModel,
                                           "payload": (try? JSONSerialization.jsonObject(with: data)) ?? [:]]
                request.httpBody = try? JSONSerialization.data(withJSONObject: body)
                _ = try? await api.session.data(for: request)
            }
        }
    }

    /// The last ten system reports, newest first (all of them stay on the device).
    func storedReports() -> [Any] {
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        return files.prefix(10).compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONSerialization.jsonObject(with: $0) } }
    }

    var storedCount: Int { ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).count }

}

/// One check shown on the diagnostics screen.
struct HealthCheck: Identifiable, Sendable {
    enum Level: Sendable { case ok, warning, problem }
    let id: String
    let level: Level
    let titleKey: String
    let detail: String
}

/// Builds the diagnostic report: everything a developer needs to understand a problem, and
/// nothing that identifies the person (the location is the city and coordinates rounded to
/// about a kilometre; no Quran reading, dhikr or assistant text).
@MainActor
@Observable
final class DiagnosticsCenter {
    private(set) var checks: [HealthCheck] = []
    private(set) var report: [String: Any] = [:]
    private(set) var isRunning = false
    private(set) var lastSentID: String?
    private(set) var sendError: String?

    func run(model: AppModel, context: ModelContext?) async {
        isRunning = true
        defer { isRunning = false }
        var r: [String: Any] = [:]
        var checks: [HealthCheck] = []
        let now = Date()

        // App and device
        r["meta"] = [
            "created": ISO8601DateFormatter().string(from: now),
            "appVersion": AppConfig.appVersion,
            "build": AppConfig.buildID,
            "deviceRef": String(AnalyticsService.shared.installID.prefix(8)),
            "bundle": Bundle.main.bundleIdentifier ?? "-",
            "os": "iOS \(UIDevice.current.systemVersion)",
            "device": AnalyticsService.deviceModel,
            "appLanguage": Bundle.main.preferredLocalizations.first ?? "-",
            "preferredLanguages": Locale.preferredLanguages.prefix(4).map { $0 },
            "locale": Locale.current.identifier,
            "timeZone": TimeZone.current.identifier,
            "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "thermal": ProcessInfo.processInfo.thermalState.rawValue,
        ]

        // Settings (coordinates rounded)
        let s = model.settings
        var settings: [String: Any] = [
            "method": s.calculation.method.rawValue, "asr": s.calculation.asr.rawValue,
            "highLatitude": s.calculation.highLatitudeRule.rawValue, "numerals": s.numerals.rawValue,
            "travelMode": s.travelMode, "hijriAdjustment": s.hijriCalendar.adjustmentDays,
            "theme": model.theme.rawValue, "language": model.language.rawValue,
            "quranTextStyle": model.quranTextStyle.rawValue, "reciter": model.reciterID,
            "worshipTracking": model.worshipTrackingEnabled, "liveActivity": model.liveActivityEnabled,
            "analytics": AnalyticsService.shared.isEnabled,
            "adjustments": Dictionary(uniqueKeysWithValues: Prayer.allCases.map { ($0.rawValue, s.calculation.adjustments[$0]) }),
            "imsakMinutes": s.calculation.imsakMinutesBeforeFajr,
        ]
        if let loc = s.location {
            settings["location"] = ["name": loc.name, "country": loc.countryCode ?? "-", "timeZone": loc.timeZoneID,
                                    "lat": (loc.coordinates.latitude * 100).rounded() / 100,
                                    "lon": (loc.coordinates.longitude * 100).rounded() / 100,
                                    "elevationM": Int(loc.coordinates.elevation.rounded()), "automatic": loc.isAutomatic]
        }
        r["settings"] = settings

        // Prayer times today
        if let m = model.moment {
            let f = ISO8601DateFormatter()
            f.timeZone = m.timeZone
            r["prayerTimes"] = Dictionary(uniqueKeysWithValues: Prayer.allCases.map { ($0.rawValue, f.string(from: m.today.time(for: $0))) })
                .merging(["next": m.next.rawValue, "highLatitudeEstimate": m.today.usedHighLatitudeEstimate ? "yes" : "no"]) { a, _ in a }
            checks.append(HealthCheck(id: "times", level: .ok, titleKey: "diag.check.times", detail: m.next.localizedName))
        } else {
            checks.append(HealthCheck(id: "times", level: .problem, titleKey: "diag.check.times",
                                      detail: L10n.t(s.location == nil ? "diag.detail.noLocation" : "diag.detail.polar")))
        }

        // Permissions and notifications
        let center = UNUserNotificationCenter.current()
        let ns = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        let delivered = await center.deliveredNotifications()
        let upcoming = pending.compactMap { req -> (Date, String)? in
            guard let t = req.trigger as? UNCalendarNotificationTrigger, let d = t.nextTriggerDate() else { return nil }
            return (d, req.identifier)
        }.sorted { $0.0 < $1.0 }
        r["notifications"] = [
            "authorization": ns.authorizationStatus.rawValue, "alert": ns.alertSetting.rawValue, "sound": ns.soundSetting.rawValue,
            "timeSensitive": ns.timeSensitiveSetting.rawValue, "lockScreen": ns.lockScreenSetting.rawValue,
            "pending": pending.count, "delivered": delivered.count,
            "next": upcoming.prefix(15).map { ["at": ISO8601DateFormatter().string(from: $0.0), "id": $0.1] },
        ]
        let notifOK = ns.authorizationStatus == .authorized || ns.authorizationStatus == .provisional
        checks.append(HealthCheck(id: "notif", level: notifOK ? (pending.isEmpty ? .warning : .ok) : .problem,
                                  titleKey: "diag.check.notifications",
                                  detail: notifOK ? L10n.t("diag.detail.pending", pending.count) : L10n.t("diag.detail.notifOff")))

        let locStatus = CLLocationManager().authorizationStatus
        r["location"] = ["authorization": locStatus.rawValue, "servicesEnabled": CLLocationManager.locationServicesEnabled()]
        let locOK = locStatus == .authorizedWhenInUse || locStatus == .authorizedAlways || s.location?.isAutomatic == false
        checks.append(HealthCheck(id: "loc", level: locOK ? .ok : .warning, titleKey: "diag.check.location",
                                  detail: s.location?.name ?? L10n.t("common.notSet")))

        // Content
        var content: [String: Any] = ["state": String(describing: model.content.state)]
        if let q = model.content.quran {
            let verified = (try? q.verify()) == true
            content["quranVersion"] = q.metadata("content_version") ?? "-"
            content["verified"] = verified
            content["surahs"] = q.surahs.count
            content["hadith"] = q.hadithIDs(language: "ar").count
            checks.append(HealthCheck(id: "content", level: verified ? .ok : .problem, titleKey: "diag.check.content",
                                      detail: verified ? L10n.t("diag.detail.verified") : L10n.t("diag.detail.unverified")))
        } else {
            checks.append(HealthCheck(id: "content", level: .problem, titleKey: "diag.check.content", detail: L10n.t("content.missing")))
        }
        content["translations"] = model.translations?.installed().map(\.key) ?? []
        content["reciters"] = model.repository.reciters.count
        content["recitersVersion"] = ContentRepository.installedRecitersVersion()
        content["recitationStorageMB"] = Int(model.downloads.usedBytes() / 1_000_000)
        content["audioError"] = model.audio.errorMessage ?? ""
        r["content"] = content

        // Server
        var server: [String: Any] = ["base": AppConfig.apiBaseURL?.absoluteString ?? "none"]
        if let api = APIClient() {
            let start = Date()
            do {
                let config = try await api.get("v1/config", as: RemoteConfig.self)
                server["reachable"] = true
                server["latencyMs"] = Int(Date().timeIntervalSince(start) * 1000)
                server["configVersion"] = config.configVersion
                checks.append(HealthCheck(id: "server", level: .ok, titleKey: "diag.check.server",
                                          detail: L10n.t("diag.detail.latency", Int(Date().timeIntervalSince(start) * 1000))))
            } catch {
                server["reachable"] = false
                server["error"] = String(describing: error)
                checks.append(HealthCheck(id: "server", level: .warning, titleKey: "diag.check.server", detail: L10n.t("diag.detail.offline")))
            }
        }
        server["announcements"] = model.remote.announcements.count
        r["server"] = server

        // Storage and widgets
        let fm = FileManager.default
        let free = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        r["storage"] = ["freeMB": Int(free / 1_000_000),
                        "appGroup": SharedStore.containerURL != nil,
                        "widgetDailyAyah": SharedStore.shared.string(for: SharedKeys.dailyAyahText) != nil]
        if free > 0 && free < 300_000_000 {
            checks.append(HealthCheck(id: "disk", level: .warning, titleKey: "diag.check.storage", detail: L10n.t("diag.detail.lowDisk")))
        }
        _ = fm

        // Accessibility
        r["accessibility"] = ["voiceOver": UIAccessibility.isVoiceOverRunning, "reduceMotion": UIAccessibility.isReduceMotionEnabled,
                              "reduceTransparency": UIAccessibility.isReduceTransparencyEnabled, "boldText": UIAccessibility.isBoldTextEnabled,
                              "contentSize": UIApplication.shared.preferredContentSizeCategory.rawValue]

        // Crashes and logs
        let crashes = DiagnosticsService.shared.storedReports()
        r["systemReports"] = crashes
        let own = CrashCapture.storedCrashes()
        r["crashes"] = own
        // Crashes of this build count; earlier builds' crashes stay in the report but are not a warning.
        let thisBuild = own.filter { ($0["build"] as? String) == AppConfig.buildID }
        if let last = thisBuild.first {
            let what = (last["reason"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (last["name"] as? String ?? "")
            checks.append(HealthCheck(id: "crash", level: .warning, titleKey: "diag.check.crashes",
                                      detail: L10n.t("diag.detail.lastCrash", thisBuild.count, String(what.prefix(160)))))
        } else {
            checks.append(HealthCheck(id: "crash", level: crashes.isEmpty ? .ok : .warning, titleKey: "diag.check.crashes",
                                      detail: crashes.isEmpty ? L10n.t("diag.detail.noCrashes") : L10n.t("diag.detail.crashes", crashes.count)))
        }
        let hangs = DiagnosticLog.shared.entries().filter { $0["c"] == "hang" && $0["b"] == AppConfig.buildID }
        if !hangs.isEmpty {
            checks.append(HealthCheck(id: "hang", level: .warning, titleKey: "diag.check.hangs",
                                      detail: L10n.t("diag.detail.hangs", hangs.reduce(0) { $0 + (Int($1["n"] ?? "1") ?? 1) })))
        }
        r["events"] = DiagnosticLog.shared.entries()
        r["archivedEvents"] = DiagnosticLog.shared.archivedEntries()
        // Reading the system log can take seconds; doing it on the main thread froze the screen
        // and VoiceOver. It runs in the background now.
        r["log"] = await Task.detached(priority: .utility) { Self.systemLog() }.value

        self.report = r
        self.checks = checks
        let issues = checks.filter { $0.level != .ok }.count
        UIAccessibility.post(notification: .announcement,
                             argument: issues == 0 ? L10n.t("diag.announce.ok") : L10n.t("diag.announce.issues", issues))
        DiagnosticLog.shared.record("diagnostics", "report built: \(checks.filter { $0.level != .ok }.count) items to look at")
    }

    /// This run's entries from the system log for the app's own subsystem.
    nonisolated static func systemLog() -> [String] {
        guard let store = try? OSLogStore(scope: .currentProcessIdentifier) else { return [] }
        let since = store.position(date: Date().addingTimeInterval(-2 * 3600))
        let entries = (try? store.getEntries(at: since, matching: NSPredicate(format: "subsystem == %@", "Mihrab"))) ?? AnySequence([])
        let f = ISO8601DateFormatter()
        return entries.compactMap { $0 as? OSLogEntryLog }.suffix(300).map { "\(f.string(from: $0.date)) [\($0.category)] \($0.composedMessage)" }
    }

    /// The report as a JSON file to share.
    func exportFile(note: String) -> URL? {
        var r = report
        r["note"] = note
        guard let data = try? JSONSerialization.data(withJSONObject: r, options: [.prettyPrinted, .sortedKeys]) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Mihrab-diagnostics-\(Int(Date().timeIntervalSince1970)).json")
        try? data.write(to: url)
        return url
    }

    /// Sends the report to the developer; returns the reference to quote.
    func send(note: String) async {
        sendError = nil
        guard !AnalyticsService.isTestRun, let api = APIClient() else { sendError = L10n.t("diag.sendUnavailable"); return }
        var body = report
        body["kind"] = "user-report"
        body["install"] = AnalyticsService.shared.installID
        body["build"] = AppConfig.buildID
        body["note"] = note
        body["summary"] = String(note.prefix(280))
        body["appVersion"] = AppConfig.appVersion
        body["os"] = "iOS \(UIDevice.current.systemVersion)"
        body["device"] = AnalyticsService.deviceModel
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { sendError = L10n.t("diag.sendFailed"); return }
        var request = URLRequest(url: api.base.appendingPathComponent("v1/diagnostics"))
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AppConfig.appVersion, forHTTPHeaderField: "X-App-Version")
        struct Reply: Decodable { let reportId: String? }
        do {
            let (resp, response) = try await api.session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let id = try? JSONDecoder().decode(Reply.self, from: resp).reportId else {
                sendError = L10n.t("diag.sendFailed"); return
            }
            lastSentID = id
            DiagnosticLog.shared.record("diagnostics", "report sent as \(id)")
        } catch {
            sendError = Connectivity.message(for: error, otherwise: "diag.sendFailed")
        }
    }
}
