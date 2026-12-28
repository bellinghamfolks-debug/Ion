import Foundation
import PrayerKit

struct Surah: Identifiable, Hashable, Sendable {
    let id: Int
    let nameArabic: String
    let nameTransliterated: String
    let nameTranslated: String
    let ayahCount: Int
    let isMeccan: Bool
    let firstPage: Int

    var localizedName: String { L10n.isArabic ? nameArabic : nameTransliterated }
}

struct Ayah: Identifiable, Hashable, Sendable {
    /// Global index 1...6236.
    let id: Int
    let surah: Int
    let number: Int
    let text: String
    /// What VoiceOver reads: the source's imla'i text without waqf and small marks. The Uthmani
    /// digital text writes every final yaa without dots (فى، ٱلَّذِى، ٱلْحَىُّ), which speech
    /// reads as an alif maqsura; the imla'i text writes ي and ى as they are pronounced.
    var spoken: String = ""
    let juz: Int
    let page: Int
    let hizbQuarter: Int
    /// 0 none, 1 recommended, 2 obligatory (per the source's metadata).
    let sajda: Int

    var reference: String { "\(surah):\(number)" }
}

struct JuzInfo: Identifiable, Hashable, Sendable {
    let id: Int
    let surah: Int
    let ayah: Int
}

struct SearchHit: Identifiable, Hashable, Sendable {
    var id: Int { ayah.id }
    let ayah: Ayah
    let surahName: String
}

struct HadithEntry: Identifiable, Hashable, Sendable {
    let id: Int
    let language: String
    let title: String
    let text: String
    let attribution: String
    let grade: String
    let explanation: String
}

struct ContentSource: Identifiable, Hashable, Sendable {
    var id: String { key }
    let key: String
    let name: String
    let version: String
    let license: String
    let url: String
    let retrievedAt: String
}

enum QuranTextStyle: String, CaseIterable, Identifiable, Codable {
    case uthmani, simple
    var id: String { rawValue }
}

/// Read-only access to the verified Quran text database (built by Content/build_content.py
/// from Tanzil and checked to contain 114 surahs and 6236 ayahs).
final class QuranStore: @unchecked Sendable {
    static let expectedAyahCount = 6236
    static let expectedSurahCount = 114

    private let db: SQLiteDatabase
    private(set) var surahs: [Surah] = []

    /// Where the installed content database lives.
    static var installedURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Content", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableDir = dir
        try? mutableDir.setResourceValues(values)
        return dir.appendingPathComponent("quran.sqlite")
    }

    init(url: URL) throws {
        db = try SQLiteDatabase(url: url, readOnly: true)
        surahs = try db.query("""
            SELECT id, name_ar, name_en, name_translation, ayah_count, revelation, first_page FROM surah ORDER BY id
            """) { r in
            Surah(id: r.int(0), nameArabic: r.string(1), nameTransliterated: r.string(2), nameTranslated: r.string(3),
                  ayahCount: r.int(4), isMeccan: r.string(5).lowercased().hasPrefix("mec"), firstPage: r.int(6))
        }
    }

    /// Checks the database against the expected counts before the app trusts it.
    func verify() throws -> Bool {
        let ayahs = try db.query("SELECT COUNT(*) FROM ayah") { $0.int(0) }.first ?? 0
        return surahs.count == Self.expectedSurahCount && ayahs == Self.expectedAyahCount
    }

    func metadata(_ key: String) -> String? {
        (try? db.query("SELECT value FROM meta WHERE key = ?", [.s(key)]) { $0.string(0) })?.first
    }

    private func column(for style: QuranTextStyle) -> String {
        style == .uthmani ? "text_uthmani" : "text_simple"
    }

    private func mapAyah(_ r: SQLiteDatabase.Row) -> Ayah {
        let surah = r.int(1), number = r.int(2)
        var a = Ayah(id: r.int(0), surah: surah, number: number,
                     text: Self.withoutOpeningBasmala(r.string(3), surah: surah, ayah: number), juz: r.int(4),
                     page: r.int(5), hizbQuarter: r.int(6), sajda: r.int(7))
        a.spoken = Self.withoutOpeningBasmala(Self.speakable(r.string(8)), surah: surah, ayah: number)
        return a
    }

    /// The source writes the basmala that opens a surah on the same line as its first ayah. The
    /// reader shows it above the surah, so it is set apart here; no letter of the ayah changes.
    static func withoutOpeningBasmala(_ text: String, surah: Int, ayah: Int) -> String {
        guard ayah == 1, surah != 1, surah != 9 else { return text }
        let parts = text.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
        guard parts.count == 5, ArabicNormalizer.normalize(String(parts[0])) == "بسم" else { return text }
        return String(parts[4])
    }

    /// Waqf signs, small high letters and tatweel removed; letters and vowel marks kept.
    static func speakable(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter {
            !(0x06D6...0x06ED).contains($0.value) && $0.value != 0x0640
        })).split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }

    func ayahs(surah: Int, style: QuranTextStyle = .uthmani) -> [Ayah] {
        (try? db.query("""
            SELECT id, surah, number, \(column(for: style)), juz, page, hizb_quarter, sajda, text_simple
            FROM ayah WHERE surah = ? ORDER BY number
            """, [.i(surah)], map: mapAyah)) ?? []
    }

    func ayahs(page: Int, style: QuranTextStyle = .uthmani) -> [Ayah] {
        (try? db.query("""
            SELECT id, surah, number, \(column(for: style)), juz, page, hizb_quarter, sajda, text_simple
            FROM ayah WHERE page = ? ORDER BY id
            """, [.i(page)], map: mapAyah)) ?? []
    }

    func ayah(surah: Int, number: Int, style: QuranTextStyle = .uthmani) -> Ayah? {
        (try? db.query("""
            SELECT id, surah, number, \(column(for: style)), juz, page, hizb_quarter, sajda, text_simple
            FROM ayah WHERE surah = ? AND number = ?
            """, [.i(surah), .i(number)], map: mapAyah))?.first
    }

    func ayah(globalIndex: Int, style: QuranTextStyle = .uthmani) -> Ayah? {
        (try? db.query("""
            SELECT id, surah, number, \(column(for: style)), juz, page, hizb_quarter, sajda, text_simple
            FROM ayah WHERE id = ?
            """, [.i(globalIndex)], map: mapAyah))?.first
    }

    var pageCount: Int {
        (try? db.query("SELECT MAX(page) FROM ayah") { $0.int(0) })?.first ?? 604
    }

    func juzStarts() -> [JuzInfo] {
        (try? db.query("SELECT id, surah, ayah FROM juz ORDER BY id") { r in
            JuzInfo(id: r.int(0), surah: r.int(1), ayah: r.int(2))
        }) ?? []
    }

    /// Full-text search on the normalized text (diacritics removed, letter variants unified).
    func search(_ query: String, limit: Int = 200) -> [SearchHit] {
        let normalized = ArabicNormalizer.normalize(query)
        guard !normalized.isEmpty else { return [] }
        // Each word becomes a prefix term; quotes keep FTS syntax characters inert.
        let terms = normalized.split(separator: " ")
            .map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"*" }
            .joined(separator: " ")
        let names = Dictionary(uniqueKeysWithValues: surahs.map { ($0.id, $0.localizedName) })
        let rows = (try? db.query("""
            SELECT a.id, a.surah, a.number, a.text_uthmani, a.juz, a.page, a.hizb_quarter, a.sajda, a.text_simple
            FROM ayah_fts f JOIN ayah a ON a.id = f.rowid
            WHERE ayah_fts MATCH ? ORDER BY a.id LIMIT ?
            """, [.s(terms), .i(limit)], map: mapAyah)) ?? []
        return rows.map { SearchHit(ayah: $0, surahName: names[$0.surah] ?? "") }
    }

    /// Every ayah's everyday spelling in mushaf order, for finding where a piece of text comes from.
    func allSimpleTexts() -> [(id: Int, surah: Int, number: Int, text: String)] {
        (try? db.query("SELECT id, surah, number, text_simple FROM ayah ORDER BY id") { r in
            (r.int(0), r.int(1), r.int(2), Self.withoutOpeningBasmala(r.string(3), surah: r.int(1), ayah: r.int(2)))
        }) ?? []
    }

    func hadith(id: Int, language: String) -> HadithEntry? {
        (try? db.query("""
            SELECT id, language, title, text, attribution, grade, explanation FROM hadith WHERE id = ? AND language = ?
            """, [.i(id), .s(language)]) { r in
            HadithEntry(id: r.int(0), language: r.string(1), title: r.string(2), text: r.string(3),
                        attribution: r.string(4), grade: r.string(5), explanation: r.string(6))
        })?.first
    }

    func hadithIDs(language: String) -> [Int] {
        (try? db.query("SELECT id FROM hadith WHERE language = ? ORDER BY id", [.s(language)]) { $0.int(0) }) ?? []
    }

    func sources() -> [ContentSource] {
        (try? db.query("SELECT key, name, version, license, url, retrieved_at FROM sources ORDER BY key") { r in
            ContentSource(key: r.string(0), name: r.string(1), version: r.string(2), license: r.string(3),
                          url: r.string(4), retrievedAt: r.string(5))
        }) ?? []
    }
}
