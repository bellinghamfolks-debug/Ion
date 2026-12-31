import AVFoundation
import CryptoKit
import Foundation

/// A recording to play, and how fast.
struct NaturalClip: Equatable {
    let file: URL
    /// 1, or slower when a normal recording stands in for a slow one.
    var speed: Float = 1
    /// False when it is the same words in another voice or style.
    var isExact = true
}

/// Natural, human-like English voices from the EnglishNova server.
///
/// Clips are generated once on the server and kept there, then cached on the
/// device, so lessons play instantly and work offline after the first play.
/// When a clip is not available quickly, the closest recording already on the
/// server is played; the phone's own voice is the last resort.
actor NaturalVoiceStore {
    static let shared = NaturalVoiceStore()
    /// How slowly a normal recording is played when slow reading is asked for. The pitch stays the same.
    static let slowSpeed: Float = 0.78

    /// While the server can't make new clips, only what is ready is asked for, so nothing waits.
    private var pausedUntil = Date.distantPast
    /// Set when the server says the pause is on its side, not the connection's.
    private(set) var serverPaused = false
    var isPaused: Bool { pausedUntil > .now }

    private let folder: URL
    private var inFlight: [String: Task<URL?, Never>] = [:]

    init() {
        // Not in Caches: iOS may empty that folder, and a level downloaded for offline use must stay.
        let manager = FileManager.default
        let old = manager.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("NaturalVoice", isDirectory: true)
        var target = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("NaturalVoice", isDirectory: true)
        if !manager.fileExists(atPath: target.path), manager.fileExists(atPath: old.path) {
            try? manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? manager.moveItem(at: old, to: target)
        }
        try? manager.createDirectory(at: target, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
        folder = target
    }

    nonisolated static func key(text: String, voice: String, style: String) -> String {
        let normalized = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let digest = SHA256.hash(data: Data("v1|\(voice)|\(style)|\(normalized)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func localFile(text: String, voice: String, style: String) -> URL? {
        let url = folder.appendingPathComponent(Self.key(text: text, voice: voice, style: style) + ".m4a")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func nearFile(text: String, voice: String, style: String) -> URL {
        folder.appendingPathComponent("near-" + Self.key(text: text, voice: voice, style: style) + ".m4a")
    }

    /// Slow reading is the normal recording played slowly: one recording serves both, and it is ready more often.
    nonisolated static func recordedStyle(_ style: String, text: String) -> String {
        guard style == "slow" else { return style }
        return text.split(whereSeparator: \.isWhitespace).count <= 3 ? "word" : "normal"
    }

    /// Returns the clip's local file, downloading (or asking the server to
    /// generate) it when needed. Shares one download per clip.
    func clip(text: String, voice: String, style wanted: String) async -> URL? {
        if let local = localFile(text: text, voice: voice, style: wanted) { return local }
        let style = Self.recordedStyle(wanted, text: text)
        if let local = localFile(text: text, voice: voice, style: style) { return local }
        let key = Self.key(text: text, voice: voice, style: style)
        if let running = inFlight[key] { return await running.value }
        let folder = self.folder
        let task = Task<URL?, Never> {
            guard let data = await self.download(text: text, voice: voice, style: style) else { return nil }
            let target = folder.appendingPathComponent(key + ".m4a")
            do {
                try data.write(to: target, options: .atomic)
                return target
            } catch {
                return nil
            }
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    /// The clip for a line about to be played. A new clip takes the server four to seven seconds, so this
    /// waits up to `NaturalVoicePreferences.maxWait` before the caller uses the phone's voice (only when
    /// the clip really can't be had: offline, signed out or a server error, which return at once).
    func clipForPlayback(text: String, voice: String, style: String) async -> NaturalClip? {
        if let local = localFile(text: text, voice: voice, style: style) { return NaturalClip(file: local) }
        let speed = style == "slow" ? Self.slowSpeed : 1
        if let local = localFile(text: text, voice: voice, style: Self.recordedStyle(style, text: text)) { return NaturalClip(file: local, speed: speed) }
        let started = Date()
        let wait = NaturalVoicePreferences.maxWait
        let download = Task { await self.clip(text: text, voice: voice, style: style) }
        // A real race: whichever finishes first decides. (A task group would still wait for the download
        // after the timer fired, which left silence and then the phone's voice anyway.)
        let file: URL? = await withCheckedContinuation { continuation in
            let once = ResumeOnce(continuation)
            Task.detached { once.resume(await download.value) }
            Task.detached {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                once.resume(nil)
            }
        }
        if let file { return NaturalClip(file: file, speed: speed) }
        if let near = await nearest(text: text, voice: voice, style: Self.recordedStyle(style, text: text)) {
            DiagnosticsCenter.shared.log("voice", "أقرب صوت طبيعي جاهز", ["voice": voice, "style": style, "chars": String(text.count)])
            return NaturalClip(file: near, speed: speed, isExact: false)
        }
        do {
            let seconds = Date().timeIntervalSince(started)
            DiagnosticsCenter.shared.log("voice", "صوت الجوال بدل الصوت الطبيعي",
                                         ["reason": isPaused ? "paused" : (seconds >= wait - 0.1 ? "timeout" : "unavailable"),
                                          "ms": String(Int(seconds * 1000)), "voice": voice, "style": style,
                                          "chars": String(text.count)])
        }
        return nil
    }

    /// The same words in a recording that is ready: another style or voice.
    private func nearest(text: String, voice: String, style: String) async -> URL? {
        let target = nearFile(text: text, voice: voice, style: style)
        if FileManager.default.fileExists(atPath: target.path) { return target }
        guard let data = await Self.stored("near", text: text, voice: voice, style: style, timeout: 5) else { return nil }
        return (try? data.write(to: target, options: .atomic)).map { target }
    }

    /// Downloads ahead of time (e.g. the words and sentences of a lesson).
    func prefetch(_ items: [(text: String, style: String)], voice: String) async {
        for item in items where localFile(text: item.text, voice: voice, style: item.style) == nil && !Task.isCancelled {
            _ = await clip(text: item.text, voice: voice, style: item.style)
        }
    }

    func cacheSize() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    func clearCache() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Levels are no longer complete offline.
        for level in CEFRLevel.allCases { UserDefaults.standard.removeObject(forKey: "offline.level.\(level.rawValue)") }
    }

    private func download(text: String, voice: String, style: String) async -> Data? {
        let started = Date()
        let result = await Self.fetch(text: text, voice: voice, style: style, paused: isPaused)
        note(result.source)
        DiagnosticsCenter.shared.measure("voice", result.data == nil ? "تعذر تحميل الصوت الطبيعي" : "تحميل صوت طبيعي",
                                         started: started, ["source": result.source, "voice": voice, "style": style,
                                                            "chars": String(text.count)])
        return result.data
    }

    /// After a failure new clips are not asked for again at once: every sentence would wait for the same answer.
    private func note(_ source: String) {
        if let pause = Self.pause(after: source) {
            pausedUntil = Date().addingTimeInterval(pause)
            serverPaused = source == "server-paused"
        } else if source == "generated" {
            pausedUntil = .distantPast
            serverPaused = false
        }
    }

    nonisolated static func pause(after source: String) -> TimeInterval? {
        switch source {
        case "server-paused": return 600
        case "network-error": return 30
        case let value where value.hasPrefix("server-5"): return 60
        default: return nil
        }
    }

    /// A recording that is already on the server (no account needed).
    private static func stored(_ path: String, text: String, voice: String, style: String, timeout: TimeInterval) async -> Data? {
        guard let base = ServerEndpoint.currentURL else { return nil }
        var components = URLComponents(url: base.appendingPathComponent("voice/\(path)"), resolvingAgainstBaseURL: false)
        components?.queryItems = [.init(name: "text", value: text), .init(name: "voice", value: voice), .init(name: "style", value: style)]
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        // Kept in our own folder. The system's cache could also keep "not ready yet" after it became ready.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return nil }
        return data
    }

    private static func fetch(text: String, voice: String, style: String, paused: Bool) async -> (data: Data?, source: String) {
        guard let base = ServerEndpoint.currentURL else { return (nil, "no-server") }
        // 1. A clip prepared on the server (no account needed).
        if let data = await stored("clip", text: text, voice: voice, style: style, timeout: 20) { return (data, "prepared") }
        // 2. Ask the server to generate it (signed-in learners).
        if paused { return (nil, "waiting") }
        if PaidRequestGuard.blocks("voice/speak") { return (nil, "free-test") }
        guard let token = KeychainStore().string(for: "server.authToken"), !token.isEmpty else { return (nil, "signed-out") }
        var request = URLRequest(url: base.appendingPathComponent("voice/speak"), timeoutInterval: 40)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["text": text, "voice": voice, "style": style])
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return (nil, "network-error") }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 503, String(decoding: data.prefix(200), as: UTF8.self).contains("voice_paused") { return (nil, "server-paused") }
        guard status == 200, !data.isEmpty else { return (nil, "server-\(status)") }
        return (data, "generated")
    }
}

/// Resumes a continuation exactly once, from whichever side gets there first.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL?, Never>?

    init(_ continuation: CheckedContinuation<URL?, Never>) { self.continuation = continuation }

    func resume(_ value: URL?) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}

/// The learner's natural-voice preferences.
enum NaturalVoicePreferences {
    static let enabledKey = "naturalVoice.enabled"
    static let genderKey = "naturalVoice.gender"   // "female" | "male"
    /// Longest wait for a natural clip that is not on the device yet (a new one takes 4–7 s to make).
    static let maxWait: Double = 9

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    static var gender: String {
        UserDefaults.standard.string(forKey: genderKey) == "male" ? "male" : "female"
    }

    /// Server voice id for an English locale such as en-US or en-GB.
    static func voice(for language: String) -> String {
        let region = language.lowercased().hasSuffix("gb") ? "uk" : "us"
        return "\(region)-\(gender)"
    }

    /// The phone's locale closest to a server voice, for when its clip can't be had.
    static func locale(forVoice voice: String) -> String {
        switch voice.prefix(2) {
        case "uk", "sc": return "en-GB"
        case "au": return "en-AU"
        case "in": return "en-IN"
        case "ar": return "ar-SA"
        default: return "en-US"
        }
    }

    /// Server style for a system speech rate (slower rates ask for a slow, clear reading).
    static func style(for text: String, rate: Float) -> String {
        if rate < 0.4 { return "slow" }
        return text.split(separator: " ").count <= 3 ? "word" : "normal"
    }
}
