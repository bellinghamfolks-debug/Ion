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
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        folder = caches.appendingPathComponent("NaturalVoice", isDirectory: true)
        // Voices were renewed (v2): drop clips saved by the earlier version once.
        if UserDefaults.standard.string(forKey: "naturalVoice.cacheVersion") != "v2" {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults.standard.set("v2", forKey: "naturalVoice.cacheVersion")
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    nonisolated static func key(text: String, voice: String, style: String) -> String {
        let normalized = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let digest = SHA256.hash(data: Data("v2|\(voice)|\(style)|\(normalized)".utf8))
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

    /// Downloads ahead of time (e.g. the words and sentences of a lesson).
    func prefetch(_ items: [(text: String, style: String)], voice: String) async {
        for item in items where localFile(text: item.text, voice: voice, style: item.style) == nil {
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
    }

    private static func download(text: String, voice: String, style: String) async -> Data? {
        guard let base = ServerEndpoint.currentURL else { return nil }
        // 1. A clip prepared on the server (no account needed).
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
        // 2. Ask the server to generate it (signed-in learners).
        guard let token = KeychainStore().string(for: "server.authToken"), !token.isEmpty else { return nil }
        var request = URLRequest(url: base.appendingPathComponent("voice/speak"), timeoutInterval: 40)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["text": text, "voice": voice, "style": style])
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return nil }
        return data
    }
}

/// The learner's natural-voice preferences.
enum NaturalVoicePreferences {
    static let enabledKey = "naturalVoice.enabled"
    static let genderKey = "naturalVoice.gender"   // "female" | "male"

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

    /// Server style for a system speech rate (slower rates ask for a slow, clear reading).
    static func style(for text: String, rate: Float) -> String {
        if rate < 0.4 { return "slow" }
        return text.split(separator: " ").count <= 3 ? "word" : "normal"
    }
}
