import AVFoundation
import CryptoKit
import Foundation

/// Natural, human-like English voices from the EnglishNova server.
///
/// Clips are generated once on the server and kept there, then cached on the
/// device, so lessons play instantly and work offline after the first play.
/// When a clip is not available quickly, the caller falls back to the best
/// voice installed on the phone and the clip keeps downloading for next time.
actor NaturalVoiceStore {
    static let shared = NaturalVoiceStore()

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

    /// Returns the clip's local file, downloading (or asking the server to
    /// generate) it when needed. Shares one download per clip.
    func clip(text: String, voice: String, style: String) async -> URL? {
        if let local = localFile(text: text, voice: voice, style: style) { return local }
        let key = Self.key(text: text, voice: voice, style: style)
        if let running = inFlight[key] { return await running.value }
        let folder = self.folder
        let task = Task<URL?, Never> {
            guard let data = await Self.download(text: text, voice: voice, style: style) else { return nil }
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
    func clipForPlayback(text: String, voice: String, style: String) async -> URL? {
        if let local = localFile(text: text, voice: voice, style: style) { return local }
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
        if file == nil {
            let seconds = Date().timeIntervalSince(started)
            DiagnosticsCenter.shared.log("voice", "صوت الجوال بدل الصوت الطبيعي",
                                         ["reason": seconds >= wait - 0.1 ? "timeout" : "unavailable",
                                          "ms": String(Int(seconds * 1000)), "voice": voice, "style": style,
                                          "chars": String(text.count)])
        }
        return file
    }

    /// Downloads ahead of time (e.g. the words and sentences of a lesson).
    func prefetch(_ items: [(text: String, style: String)], voice: String) async {
        for item in items where localFile(text: item.text, voice: voice, style: item.style) == nil {
            _ = await clip(text: item.text, voice: voice, style: item.style)
        }
    }

    /// Saves a clip only if the server already has it. Never asks for a new one, so it costs nothing.
    func savePrepared(text: String, voice: String, style: String) async {
        guard localFile(text: text, voice: voice, style: style) == nil, let data = await Self.prepared(text: text, voice: voice, style: style) else { return }
        try? data.write(to: folder.appendingPathComponent(Self.key(text: text, voice: voice, style: style) + ".m4a"), options: .atomic)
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

    private static func download(text: String, voice: String, style: String) async -> Data? {
        let started = Date()
        let result = await fetch(text: text, voice: voice, style: style)
        DiagnosticsCenter.shared.measure("voice", result.data == nil ? "تعذر تحميل الصوت الطبيعي" : "تحميل صوت طبيعي",
                                         started: started, ["source": result.source, "voice": voice, "style": style,
                                                            "chars": String(text.count)])
        return result.data
    }

    /// A clip prepared on the server (no account needed).
    private static func prepared(text: String, voice: String, style: String) async -> Data? {
        guard let base = ServerEndpoint.currentURL else { return nil }
        var components = URLComponents(url: base.appendingPathComponent("voice/clip"), resolvingAgainstBaseURL: false)
        components?.queryItems = [.init(name: "text", value: text), .init(name: "voice", value: voice),
                                  .init(name: "style", value: style)]
        if let url = components?.url {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.cachePolicy = .returnCacheDataElseLoad
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty {
                return data
            }
        }
        return nil
    }

    private static func fetch(text: String, voice: String, style: String) async -> (data: Data?, source: String) {
        guard let base = ServerEndpoint.currentURL else { return (nil, "no-server") }
        // 1. What the server already has.
        if let data = await prepared(text: text, voice: voice, style: style) { return (data, "prepared") }
        // 2. Ask the server to generate it (signed-in learners).
        if PaidRequestGuard.blocks("voice/speak") { return (nil, "free-test") }
        guard let token = KeychainStore().string(for: "server.authToken"), !token.isEmpty else { return (nil, "signed-out") }
        var request = URLRequest(url: base.appendingPathComponent("voice/speak"), timeoutInterval: 40)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["text": text, "voice": voice, "style": style])
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return (nil, "network-error") }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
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
