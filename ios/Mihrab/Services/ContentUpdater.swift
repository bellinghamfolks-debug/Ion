import Foundation
import Observation
import OSLog

/// Installs the Quran database and applies signed content updates published from the admin dashboard.
///
/// Only data is downloaded (JSON, SQLite, audio). No code is ever downloaded or executed,
/// in line with App Store Review Guideline 2.5.2.
@MainActor
@Observable
final class ContentUpdater {
    enum State: Equatable { case idle, installing, ready, missingContent, failed(String) }

    private(set) var state: State = .idle
    private(set) var quran: QuranStore?
    private let log = Logger(subsystem: "Mihrab", category: "content")
    private let versionsKey = "content.installedVersions"

    private var installedVersions: [String: Int] {
        get { (UserDefaults.standard.dictionary(forKey: versionsKey) as? [String: Int]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: versionsKey) }
    }

    /// Opens the installed database, copying the bundled one on first launch.
    /// Copying, opening and checking read the whole file, so none of it runs on the main thread:
    /// after days without use the first read can take seconds.
    func prepare() async {
        state = .installing
        let installedVersion = installedVersions["quran.sqlite"] ?? -1
        let bundled = Bundle.main.url(forResource: "quran", withExtension: "sqlite")
        let copied = await Task.detached(priority: .userInitiated) { () -> Result<Int, Error>? in
            guard let bundled else { return nil }
            let target = QuranStore.installedURL, fm = FileManager.default
            let version = (try? QuranStore(url: bundled))?.metadata("content_version").flatMap(Int.init) ?? 0
            guard !fm.fileExists(atPath: target.path) || version > installedVersion else { return nil }
            try? fm.removeItem(at: target)
            return Result { try fm.copyItem(at: bundled, to: target); return version }
        }.value
        switch copied {
        case .success(let version)?: installedVersions["quran.sqlite"] = version
        case .failure(let error)?: log.error("copy failed: \(error.localizedDescription)")
        case nil: break
        }
        await openInstalled()
        if quran == nil { await checkForUpdates() }
    }

    private func openInstalled() async {
        let store = await Task.detached(priority: .userInitiated) { () -> QuranStore? in
            guard FileManager.default.fileExists(atPath: QuranStore.installedURL.path),
                  let store = try? QuranStore(url: QuranStore.installedURL),
                  (try? store.verify()) == true else { return nil }
            return store
        }.value
        guard let store else {
            DiagnosticLog.shared.record("content", "Quran database missing or failed verification")
            quran = nil
            state = .missingContent
            return
        }
        quran = store
        state = .ready
    }

    /// Downloads newer items listed in the signed manifest. Safe to call often: it uses
    /// HTTP caching and only downloads items whose version increased.
    func checkForUpdates() async {
        guard let api = APIClient() else {
            if quran == nil { state = .missingContent }
            return
        }
        do {
            let manifest = try await api.signedManifest()
            for item in manifest.items where item.version > (installedVersions[item.key] ?? -1) {
                try await install(item, api: api)
            }
            if quran == nil { await openInstalled() }
        } catch APIError.badStatus(404) {
            // No signed content update is published: the verified mushaf in the app stays in use.
            if quran == nil { await openInstalled() }
        } catch {
            log.error("update failed: \(String(describing: error))")
            DiagnosticLog.shared.record("content", "update failed: \(String(describing: error))")
            if quran == nil { state = .failed(L10n.t("content.downloadFailed")) }
        }
    }

    private func install(_ item: ContentManifest.Item, api: APIClient) async throws {
        let temp = try await api.download(item.url)
        guard try FileHash.sha256Hex(of: temp) == item.sha256.lowercased() else {
            throw APIError.badSignature
        }
        let fm = FileManager.default
        let destination: URL
        switch item.kind {
        case "database":
            // Verify before replacing the working copy.
            guard let candidate = try? QuranStore(url: temp), (try? candidate.verify()) == true else { throw APIError.decoding }
            destination = QuranStore.installedURL
            quran = nil
        case "sound":
            destination = AdhanLibrary.soundsDirectory.appendingPathComponent((item.key as NSString).lastPathComponent)
        default:
            destination = ContentRepository.overridesDirectory.appendingPathComponent((item.key as NSString).lastPathComponent)
        }
        try? fm.removeItem(at: destination)
        try fm.moveItem(at: temp, to: destination)
        installedVersions[item.key] = item.version
        if item.kind == "database" { await openInstalled() }
        if item.kind == "json" { ContentRepository.shared.reload() }
        if item.kind == "sound" {
            AdhanLibrary.shared.registerDownloaded(key: item.key, title: item.title, license: item.license)
        }
        log.info("installed \(item.key) v\(item.version)")
    }
}

/// Remote configuration and feature flags with percentage rollouts.
@MainActor
@Observable
final class RemoteConfigService {
    private(set) var config: RemoteConfig = .empty
    private(set) var announcements: [Announcement] = []
    /// Set by the last refresh when the official Hijri date changed.
    private(set) var hijriChanged = false
    private(set) var lastRefresh: Date?
    private let cacheKey = "remoteConfig.cache"
    private let bucketKey = "remoteConfig.bucket"

    init() {
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode(RemoteConfig.self, from: data) {
            config = cached
        }
    }

    /// A stable 0..<100 bucket, generated on this device and never sent anywhere.
    private var bucket: Int {
        if UserDefaults.standard.object(forKey: bucketKey) == nil {
            UserDefaults.standard.set(Int.random(in: 0..<100), forKey: bucketKey)
        }
        return UserDefaults.standard.integer(forKey: bucketKey)
    }

    func isEnabled(_ flag: String, default value: Bool = false) -> Bool {
        guard let f = config.flags[flag] else { return value }
        if let min = f.minAppVersion, AppConfig.appVersion.compare(min, options: .numeric) == .orderedAscending { return false }
        return f.enabled && bucket < f.rolloutPercent
    }

    func value(_ key: String) -> String? { config.values[key] }

    var needsUpdate: Bool {
        guard let min = config.minSupportedVersion else { return false }
        return AppConfig.appVersion.compare(min, options: .numeric) == .orderedAscending
    }

    func refresh() async {
        guard let api = APIClient() else { return }
        lastRefresh = Date()
        if let fresh = try? await api.get("v1/config", as: RemoteConfig.self) {
            config = fresh
            if let data = try? JSONEncoder().encode(fresh) { UserDefaults.standard.set(data, forKey: cacheKey) }
        }
        let country = SharedStore.shared.settings.location?.countryCode ?? ""
        if let list = try? await api.get("v1/announcements?country=\(country)", as: [Announcement].self) {
            let now = Date()
            announcements = list.filter { ($0.expiresAt ?? .distantFuture) > now }
            await ServerSync.notifyUrgent(announcements)
        }
        hijriChanged = await ServerSync.refreshHijri(api: api)
        if let data = try? await api.data("v1/reciters") {
            ContentRepository.shared.applyRemoteReciters(data)
        }
    }
}
