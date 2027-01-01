import Foundation
import MetricKit
import SwiftUI
import UIKit

/// The app's black box: what happened, where and how long it took.
///
/// Records screens, server requests and their timings, natural-voice loading,
/// audio events, errors, interface hangs (a watchdog on the main thread) and the
/// system's own crash and hang reports (MetricKit). It never records lesson
/// answers, typed text or conversation content; emails and keys are removed.
/// The last 2,000 events stay on the device; nothing is sent without the learner.
final class DiagnosticsCenter: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = DiagnosticsCenter()

    struct Event: Codable, Identifiable, Hashable {
        var id = UUID()
        let time: Date
        let category: String
        let message: String
        let info: [String: String]
    }

    static let enabledKey = "diagnostics.enabled"
    /// Mirrors the learner's privacy choice "send diagnostics automatically".
    static let autoSendKey = "diagnostics.autoSend"
    private var lastAutoSend = Date.distantPast
    private let queue = DispatchQueue(label: "englishnova.diagnostics")
    private var events: [Event] = []
    private let capacity = 2_000
    private var currentScreen = "—"
    private var watchdog: Thread?
    private var started = false
    private let fileURL: URL = {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("diagnostics-log.json")
    }()

    var isEnabled: Bool { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }

    // MARK: Start

    func start() {
        guard !started else { return }
        started = true
        queue.sync {
            if let data = try? Data(contentsOf: fileURL),
               let saved = try? JSONDecoder().decode([Event].self, from: data) {
                events = Array(saved.suffix(capacity))
            }
        }
        MXMetricManager.shared.add(self)
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            self?.log("lifecycle", "التطبيق في الواجهة")
        }
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.log("lifecycle", "التطبيق في الخلفية")
            self?.persist()
        }
        center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { [weak self] _ in
            self?.log("memory", "تحذير ذاكرة من النظام")
        }
        startHangWatchdog()
        log("lifecycle", "بدء التطبيق", deviceInfo())
    }

    // MARK: Recording

    func log(_ category: String, _ message: String, _ info: [String: String] = [:]) {
        guard isEnabled else { return }
        let event = Event(time: Date(), category: category, message: Self.scrub(message),
                          info: info.mapValues(Self.scrub))
        if category == "crash" || (category == "hang" && (Int(info["ms"] ?? "") ?? 0) >= 2_000) {
            autoSendIfAllowed(reason: category)
        }
        queue.async {
            self.events.append(event)
            if self.events.count > self.capacity { self.events.removeFirst(self.events.count - self.capacity) }
            if self.events.count % 50 == 0 { self.persistLocked() }
        }
    }

    func screen(_ name: String) {
        queue.async { self.currentScreen = name }
        log("nav", "فتح شاشة", ["screen": name])
    }

    /// Times a piece of work and records it.
    func measure(_ category: String, _ message: String, started: Date, _ info: [String: String] = [:]) {
        var details = info
        details["ms"] = String(Int(Date().timeIntervalSince(started) * 1000))
        log(category, message, details)
    }

    func snapshot() -> [Event] { queue.sync { events } }

    func clear() {
        queue.sync {
            events.removeAll()
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    func persist() { queue.async { self.persistLocked() } }

    private func persistLocked() {
        if let data = try? JSONEncoder().encode(events) { try? data.write(to: fileURL, options: .atomic) }
    }

    // MARK: Report

    func deviceInfo() -> [String: String] {
        let info = Bundle.main.infoDictionary ?? [:]
        let process = ProcessInfo.processInfo
        var system = utsname()
        uname(&system)
        let model = withUnsafePointer(to: &system.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return [
            "model": model,
            "system": "iOS \(process.operatingSystemVersionString)",
            "app": "\(info["CFBundleShortVersionString"] as? String ?? "?") (\(info["CFBundleVersion"] as? String ?? "?"))",
            "language": Locale.preferredLanguages.first ?? "?",
            "voiceOver": UIAccessibility.isVoiceOverRunning ? "on" : "off",
            "reduceMotion": UIAccessibility.isReduceMotionEnabled ? "on" : "off",
            "lowPower": process.isLowPowerModeEnabled ? "on" : "off",
            "memoryMB": String(process.physicalMemory / 1_048_576),
            "thermal": String(describing: process.thermalState.rawValue),
        ]
    }

    func reportJSON(note: String = "") -> Data {
        let formatter = ISO8601DateFormatter()
        let report: [String: Any] = [
            "device": deviceInfo(),
            "events": snapshot().map { ["time": formatter.string(from: $0.time), "category": $0.category,
                                        "message": $0.message, "info": $0.info] },
        ]
        return (try? JSONSerialization.data(withJSONObject: ["report": report, "note": Self.scrub(note)],
                                            options: [.prettyPrinted])) ?? Data()
    }

    /// A shareable file with the report.
    func reportFile() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("EnglishNova-diagnostics.json")
        try? reportJSON().write(to: url, options: .atomic)
        return url
    }

    /// Sends the report to the developer; returns the report code.
    func send(note: String, reason: String = "manual") async -> String? {
        guard let base = ServerEndpoint.currentURL else { return nil }
        var request = URLRequest(url: base.appendingPathComponent("diagnostics"), timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = KeychainStore().string(for: "server.authToken") {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        var body = (try? JSONSerialization.jsonObject(with: reportJSON(note: note))) as? [String: Any] ?? [:]
        body["reason"] = reason
        // Keep the newest events within the server's size limit.
        if var report = body["report"] as? [String: Any], let list = report["events"] as? [[String: Any]], list.count > 1_500 {
            report["events"] = Array(list.suffix(1_500))
            body["report"] = report
        }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 201,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let code = json["reportId"] as? String
        log("other", "أُرسل تقرير التشخيص", ["report": code ?? "?"])
        return code
    }

    private func autoSendIfAllowed(reason: String) {
        guard UserDefaults.standard.bool(forKey: Self.autoSendKey) else { return }
        let now = Date()
        let allowed: Bool = queue.sync {
            guard now.timeIntervalSince(lastAutoSend) > 3_600 else { return false }
            lastAutoSend = now
            return true
        }
        guard allowed else { return }
        Task.detached(priority: .background) {
            try? await Task.sleep(nanoseconds: 3_000_000_000)  // include what happened right after
            _ = await DiagnosticsCenter.shared.send(note: "", reason: "auto-\(reason)")
        }
    }

    // MARK: Hangs

    /// A background thread pings the main thread; a reply later than 350 ms is a hang.
    private func startHangWatchdog() {
        let thread = Thread { [weak self] in
            while true {
                guard let self else { return }
                let pinged = Date()
                let semaphore = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { semaphore.signal() }
                if semaphore.wait(timeout: .now() + 0.35) == .timedOut {
                    semaphore.wait()
                    let seconds = Date().timeIntervalSince(pinged)
                    let screen = self.queue.sync { self.currentScreen }
                    self.log("hang", String(format: "تعليق في الواجهة %.1f ث", seconds),
                             ["screen": screen, "ms": String(Int(seconds * 1000))])
                }
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        thread.name = "englishnova.hang-watchdog"
        thread.qualityOfService = .utility
        watchdog = thread
        thread.start()
    }

    // MARK: MetricKit (system crash and hang reports, delivered by iOS)

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            for crash in payload.crashDiagnostics ?? [] {
                log("crash", "انهيار سابق للتطبيق", ["signal": String(describing: crash.signal),
                                                       "reason": crash.terminationReason ?? "",
                                                       "app": crash.metaData.applicationBuildVersion])
            }
            for hang in payload.hangDiagnostics ?? [] {
                log("hang", "تعليق طويل سجّله النظام", ["duration": "\(hang.hangDuration)"])
            }
            for cpu in payload.cpuExceptionDiagnostics ?? [] {
                log("metric", "استهلاك معالج مرتفع", ["cpu": "\(cpu.totalCPUTime)"])
            }
        }
    }

    // MARK: Privacy

    static func scrub(_ text: String) -> String {
        var value = text
        let patterns = [#"[\w.+-]+@[\w-]+\.[\w.-]+"#, #"(?i)bearer\s+[\w.-]{16,}"#, #"[A-Za-z0-9_-]{40,}"#]
        for pattern in patterns {
            value = value.replacingOccurrences(of: pattern, with: "•••", options: .regularExpression)
        }
        return String(value.prefix(500))
    }
}

extension View {
    /// Records that this screen was opened (for diagnostics).
    func diagnosticsScreen(_ name: String) -> some View {
        onAppear {
            DiagnosticsCenter.shared.screen(name)
            if StudyClock.menus.contains(name) { StudyClock.begin() }
        }
    }
}
