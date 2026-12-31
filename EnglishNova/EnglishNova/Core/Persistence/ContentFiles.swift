import CryptoKit
import Foundation

/// Where every content file is read from: the one that came with the app, or a newer one from a content update.
///
/// An update is a folder with only the files that differ, and `active.json` names it. Nothing in the app reads
/// a file before the whole update is downloaded, checked and named there. When a newer app already
/// holds the same or newer content, the downloaded update is dropped.
final class ContentFiles: @unchecked Sendable {
    static let shared = ContentFiles()

    static let library = ["podcasts", "books", "seasons", "careers", "foundation", "phrases", "contrast", "sounds", "stress", "fast",
                          "step", "words", "grammar", "writing", "produce", "articles", "situations", "missions", "drills"]
    private static let folders = ["curriculum": "Curriculum", "translations": "LocalizationData",
                                  "placement_bank": "Placement", "ielts_bank": "IELTS"]
    /// Every file an update may replace. Others in a newer update are for newer versions of the app.
    static let names = library + folders.keys.sorted()

    enum ReadError: Error { case missing }

    private struct Active: Codable {
        let version: Int
        /// The files kept in the update's folder, by name, with their SHA-256.
        let files: [String: String]
    }

    private struct BundledVersion: Decodable { let version: Int }

    /// Told about a downloaded file that could not be read, and that the app's own was used instead.
    static var report: (_ name: String, _ error: Error) -> Void = { _, _ in }

    let bundledVersion: Int
    /// The simulator test acts as an app with old content, so it can download and install a real update.
    private let actsOld: Bool
    private let root: URL?
    private let lock = NSLock()
    private var active: Active?
    private var changes = 0

    init(root: URL? = ContentFiles.defaultRoot, bundledVersion: Int? = nil) {
        #if DEBUG
        actsOld = ProcessInfo.processInfo.environment["ENGLISHNOVA_UITEST_OLD_CONTENT"] == "1"
        #else
        actsOld = false
        #endif
        let own = Self.bundledURL("content_version").flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(BundledVersion.self, from: $0) }?.version ?? 0
        self.bundledVersion = actsOld ? 0 : bundledVersion ?? own
        self.root = root
        if let root, let data = try? Data(contentsOf: root.appendingPathComponent("active.json")),
           let saved = try? JSONDecoder().decode(Active.self, from: data), saved.version > self.bundledVersion {
            active = saved
        }
        clean()
    }

    /// Removes updates this version of the app has caught up with, and the single file of older versions.
    /// A newer download that stopped half way stays.
    private func clean() {
        guard let root else { return }
        for item in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            let name = item.lastPathComponent
            if let active, name == "active.json" || name == "update-\(active.version)" { continue }
            if name.hasPrefix("incoming-"), let version = Int(name.dropFirst(9)), version > (active?.version ?? bundledVersion) { continue }
            try? FileManager.default.removeItem(at: item)
        }
    }

    static var defaultRoot: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("EnglishNova/Content", isDirectory: true)
    }

    // MARK: - Reading

    /// The version of the content in use.
    var version: Int { lock.withLock { active?.version ?? bundledVersion } }

    /// Changes when an update is installed. Whatever is kept in memory from before must be read again.
    var revision: Int { lock.withLock { changes } }

    /// The updated file first when there is one, then the app's own.
    func candidates(_ name: String) -> [URL] {
        let saved = lock.withLock { active }
        var found: [URL] = []
        if let saved, saved.files[name] != nil, let folder = updateFolder(saved.version) { found.append(Self.file(name, in: folder)) }
        if let own = Self.bundledURL(name) { found.append(own) }
        return found
    }

    /// Reads a file. A damaged update never hides content: the app's own file is used instead.
    func read<Value>(_ name: String, _ decode: (Data) throws -> Value) throws -> Value {
        var problem: Error = ReadError.missing
        for url in candidates(name) {
            do { return try decode(Data(contentsOf: url)) } catch {
                problem = error
                Self.report(name, error)
            }
        }
        throw problem
    }

    // MARK: - Updating

    enum Source: Equatable { case bundled, update, download }

    /// Where the file with this SHA-256 can be taken from.
    func source(of name: String, sha256: String) -> Source {
        if let saved = lock.withLock({ active }), saved.files[name] == sha256, let folder = updateFolder(saved.version),
           FileManager.default.fileExists(atPath: Self.file(name, in: folder).path) { return .update }
        if !actsOld, let own = Self.bundledURL(name), let data = try? Data(contentsOf: own), Self.digest(data) == sha256 { return .bundled }
        return .download
    }

    /// The folder an update is collected in. It is kept when a download stops, so the next try goes on from there.
    func incoming(_ version: Int) throws -> URL {
        guard let root else { throw ReadError.missing }
        let folder = root.appendingPathComponent("incoming-\(version)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Backups don't need it: it can be downloaded again.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var place = root
        try? place.setResourceValues(values)
        return folder
    }

    /// Puts a complete update in use. `files` are all the update's files with their SHA-256.
    func activate(_ version: Int, files: [String: String]) throws {
        let manager = FileManager.default
        let staged = try incoming(version)
        var kept: [String: String] = [:]
        for (name, sha) in files {
            let target = Self.file(name, in: staged)
            switch source(of: name, sha256: sha) {
            case .bundled: try? manager.removeItem(at: target); continue
            case .update:
                if !manager.fileExists(atPath: target.path), let folder = updateFolder(self.version) {
                    try manager.copyItem(at: Self.file(name, in: folder), to: target)
                }
            case .download: break
            }
            guard manager.fileExists(atPath: target.path) else { throw ReadError.missing }
            kept[name] = sha
        }
        guard let root, let folder = updateFolder(version) else { throw ReadError.missing }
        try? manager.removeItem(at: folder)
        try manager.moveItem(at: staged, to: folder)
        let next = Active(version: version, files: kept)
        try JSONEncoder().encode(next).write(to: root.appendingPathComponent("active.json"),
                                             options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        lock.withLock { active = next; changes += 1 }
        clean()
    }

    // MARK: - Places

    static func file(_ name: String, in folder: URL) -> URL { folder.appendingPathComponent(name + ".json") }

    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    private func updateFolder(_ version: Int) -> URL? { root?.appendingPathComponent("update-\(version)", isDirectory: true) }

    static func bundledURL(_ name: String) -> URL? {
        let folder = name == "content_version" ? "Curriculum" : folders[name] ?? "Library"
        if let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: folder)
            ?? Bundle.main.url(forResource: name, withExtension: "json")
            ?? Bundle(for: ContentFiles.self).url(forResource: name, withExtension: "json", subdirectory: folder) { return url }
        // Command-line validation outside the app bundle.
        if let root = ProcessInfo.processInfo.environment["ENGLISHNOVA_ROOT"] {
            return URL(fileURLWithPath: root + "/EnglishNova/Resources/\(folder)/\(name).json")
        }
        return nil
    }
}

/// Something built from content files, kept until an update changes them.
final class ContentCache<Value>: @unchecked Sendable {
    private let make: () -> Value
    private let lock = NSLock()
    private var kept: (revision: Int, value: Value)?

    init(_ make: @escaping () -> Value) { self.make = make }

    var value: Value {
        lock.withLock {
            let revision = ContentFiles.shared.revision
            if let kept, kept.revision == revision { return kept.value }
            let fresh = make()
            kept = (revision, fresh)
            return fresh
        }
    }
}
