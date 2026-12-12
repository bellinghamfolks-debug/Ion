import Foundation

/// A translation or tafsir published on QuranEnc.com.
struct TranslationInfo: Codable, Identifiable, Hashable, Sendable {
    var id: String { key }
    let key: String
    let direction: String?
    let languageISOCode: String?
    let version: String?
    let lastUpdate: Int?
    let title: String?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case key, direction, version, title, description
        case languageISOCode = "language_iso_code"
        case lastUpdate = "last_update"
    }

    var isRightToLeft: Bool { direction == "rtl" }
}

struct TranslatedAyah: Decodable, Hashable, Sendable {
    let sura: String
    let aya: String
    let translation: String
    let footnotes: String?

    enum CodingKeys: String, CodingKey { case sura, aya, translation, footnotes }

    /// The API returns numbers as strings; accept either form to be safe.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func flexible(_ key: CodingKeys) throws -> String {
            if let s = try? c.decode(String.self, forKey: key) { return s }
            return String(try c.decode(Int.self, forKey: key))
        }
        sura = try flexible(.sura)
        aya = try flexible(.aya)
        translation = try c.decode(String.self, forKey: .translation)
        footnotes = try c.decodeIfPresent(String.self, forKey: .footnotes)
    }
}

/// Client for the public QuranEnc API (https://quranenc.com/en/home/api/).
///
/// QuranEnc's terms for republishing: no change to the text, cite the publisher and
/// QuranEnc.com, show the version number, keep the translation's own notes, and keep
/// the copy up to date. The app follows them: text is stored as received, the
/// reader shows title + version + "QuranEnc.com", and updates are offered when the
/// published version changes.
struct QuranEncService: Sendable {
    static let base = URL(string: "https://quranenc.com/api/v1/")!
    let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    /// The Arabic tafsirs QuranEnc serves verse by verse but leaves out of its published list.
    static let arabicTafsirs: [TranslationInfo] = [
        TranslationInfo(key: "arabic_moyassar", direction: "rtl", languageISOCode: "ar", version: nil, lastUpdate: nil,
                        title: "التفسير الميسر", description: "مجمع الملك فهد لطباعة المصحف الشريف"),
        TranslationInfo(key: "arabic_mokhtasar", direction: "rtl", languageISOCode: "ar", version: nil, lastUpdate: nil,
                        title: "المختصر في تفسير القرآن الكريم", description: "مركز تفسير للدراسات القرآنية"),
    ]

    /// One edition per interface language, shown online when nothing is downloaded yet.
    static func defaultKey(for language: String) -> String {
        ["ar": "arabic_moyassar", "ur": "urdu_junagarhi", "fa": "persian_ih", "tr": "turkish_rwwad",
         "id": "indonesian_affairs", "bn": "bengali_rwwad"][language] ?? "english_saheeh"
    }

    /// The app's server first (cached copy, list fixes), QuranEnc directly if the server is unreachable.
    private func get<T: Decodable>(server path: String, direct: String, as type: T.Type) async throws -> T {
        var urls: [URL] = []
        if let base = AppConfig.apiBaseURL { urls.append(base.appendingPathComponent("v1/translations/" + path)) }
        urls.append(Self.base.appendingPathComponent(direct))
        var lastError: Error = URLError(.badServerResponse)
        for url in urls {
            do {
                let (data, response) = try await session.data(from: url)
                try Self.check(response)
                return try JSONDecoder().decode(T.self, from: data)
            } catch { lastError = error }
        }
        throw lastError
    }

    func list(language: String) async throws -> [TranslationInfo] {
        struct Response: Decodable { let translations: [TranslationInfo] }
        var list = try await get(server: "list/\(language)", direct: "translations/list/\(language)", as: Response.self).translations
        if language == "ar" {
            list = Self.arabicTafsirs.filter { t in !list.contains { $0.key == t.key } } + list
        }
        return list
    }

    /// One ayah's translation or tafsir, fetched online.
    func aya(key: String, sura: Int, aya: Int) async throws -> TranslatedAyah {
        struct Response: Decodable { let result: TranslatedAyah }
        return try await get(server: "aya/\(key)/\(sura)/\(aya)", direct: "translation/aya/\(key)/\(sura)/\(aya)", as: Response.self).result
    }

    func sura(key: String, sura: Int) async throws -> [TranslatedAyah] {
        struct Response: Decodable { let result: [TranslatedAyah] }
        return try await get(server: "sura/\(key)/\(sura)", direct: "translation/sura/\(key)/\(sura)", as: Response.self).result
    }

    private static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}

/// Downloaded translations and tafsir, stored as received for offline use.
final class TranslationStore: @unchecked Sendable {
    private let db: SQLiteDatabase

    static var url: URL {
        QuranStore.installedURL.deletingLastPathComponent().appendingPathComponent("translations.sqlite")
    }

    init(url: URL = TranslationStore.url) throws {
        db = try SQLiteDatabase(url: url, readOnly: false)
        try db.execute("""
            CREATE TABLE IF NOT EXISTS edition(
              key TEXT PRIMARY KEY, title TEXT, language TEXT, direction TEXT,
              version TEXT, last_update INTEGER, kind TEXT, complete INTEGER DEFAULT 0, downloaded_at REAL);
            CREATE TABLE IF NOT EXISTS verse(
              key TEXT NOT NULL, surah INTEGER NOT NULL, ayah INTEGER NOT NULL,
              text TEXT NOT NULL, footnotes TEXT, PRIMARY KEY(key, surah, ayah));
            """)
    }

    func installed() -> [TranslationInfo] {
        (try? db.query("SELECT key, direction, language, version, last_update, title FROM edition WHERE complete = 1 ORDER BY title") { r in
            TranslationInfo(key: r.string(0), direction: r.optionalString(1), languageISOCode: r.optionalString(2),
                            version: r.optionalString(3), lastUpdate: r.int(4), title: r.optionalString(5), description: nil)
        }) ?? []
    }

    func isInstalled(_ key: String) -> Bool { installed().contains { $0.key == key } }

    func text(key: String, surah: Int, ayah: Int) -> (text: String, footnotes: String?)? {
        (try? db.query("SELECT text, footnotes FROM verse WHERE key = ? AND surah = ? AND ayah = ?",
                       [.s(key), .i(surah), .i(ayah)]) { ($0.string(0), $0.optionalString(1)) })?.first
    }

    func texts(key: String, surah: Int) -> [Int: (text: String, footnotes: String?)] {
        let rows = (try? db.query("SELECT ayah, text, footnotes FROM verse WHERE key = ? AND surah = ?",
                                  [.s(key), .i(surah)]) { ($0.int(0), ($0.string(1), $0.optionalString(2))) }) ?? []
        return Dictionary(rows, uniquingKeysWith: { a, _ in a })
    }

    /// Downloads all 114 surahs. Progress is reported 0...1. The edition is marked
    /// complete only after every surah arrived, so a partial download is never shown.
    func download(_ info: TranslationInfo, kind: String, service: QuranEncService = QuranEncService(),
                  progress: @Sendable (Double) -> Void) async throws {
        try db.run("""
            INSERT OR REPLACE INTO edition(key, title, language, direction, version, last_update, kind, complete, downloaded_at)
            VALUES(?, ?, ?, ?, ?, ?, ?, 0, ?)
            """, [.s(info.key), .s(info.title ?? info.key), .s(info.languageISOCode ?? ""), .s(info.direction ?? "ltr"),
                  .s(info.version ?? ""), .i(info.lastUpdate ?? 0), .s(kind), .double(Date().timeIntervalSince1970)])
        for sura in 1...114 {
            try Task.checkCancellation()
            let verses = try await service.sura(key: info.key, sura: sura)
            try db.transaction {
                for v in verses {
                    guard let s = Int(v.sura), let a = Int(v.aya) else { continue }
                    try db.run("INSERT OR REPLACE INTO verse(key, surah, ayah, text, footnotes) VALUES(?, ?, ?, ?, ?)",
                               [.s(info.key), .i(s), .i(a), .s(v.translation), v.footnotes.map { .s($0) } ?? .null])
                }
            }
            progress(Double(sura) / 114)
        }
        let count = (try db.query("SELECT COUNT(*) FROM verse WHERE key = ?", [.s(info.key)]) { $0.int(0) }).first ?? 0
        guard count == QuranStore.expectedAyahCount else { throw URLError(.cannotParseResponse) }
        try db.run("UPDATE edition SET complete = 1 WHERE key = ?", [.s(info.key)])
    }

    func remove(_ key: String) {
        try? db.run("DELETE FROM verse WHERE key = ?", [.s(key)])
        try? db.run("DELETE FROM edition WHERE key = ?", [.s(key)])
    }

    func needsUpdate(installed: TranslationInfo, remote: TranslationInfo) -> Bool {
        (remote.lastUpdate ?? 0) > (installed.lastUpdate ?? 0) || remote.version != installed.version
    }
}

extension TranslationInfo {
    /// Tolerant decoding: numeric fields may arrive as numbers or strings.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func string(_ k: CodingKeys) -> String? {
            if let s = try? c.decode(String.self, forKey: k) { return s }
            if let i = try? c.decode(Int.self, forKey: k) { return String(i) }
            if let d = try? c.decode(Double.self, forKey: k) { return String(d) }
            return nil
        }
        key = try c.decode(String.self, forKey: .key)
        direction = string(.direction)
        languageISOCode = string(.languageISOCode)
        version = string(.version)
        lastUpdate = string(.lastUpdate).flatMap { Int($0) }
        title = string(.title)
        description = string(.description)
    }
}
