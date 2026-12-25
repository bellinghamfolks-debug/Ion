import Foundation
import Observation

struct QuranRef: Codable, Hashable, Sendable {
    let surah: Int
    let from: Int
    let to: Int
}

/// One piece of a dhikr that mixes said words and Quranic verses (e.g. the travel dua):
/// either a text, or verses shown from the verified Quran database.
struct DhikrPart: Codable, Hashable, Sendable {
    let text: String?
    let quran: QuranRef?
}

struct DhikrItem: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case quran, hadith }
    let id: String
    let type: Kind
    let quran: QuranRef?
    /// The words to say (never the instructions; those are in `note`).
    let text: String?
    /// Said words and verses in order, when a dhikr contains Quranic verses.
    let parts: [DhikrPart]?
    let repeatCount: Int
    let source: String
    /// When to say it, how often, or how it is done; read before the dhikr.
    let note: String?
    let noteEn: String?
    let meaningEn: String?

    enum CodingKeys: String, CodingKey {
        case id, type, quran, text, parts, source, note
        case repeatCount = "repeat"
        case noteEn = "note_en"
        case meaningEn = "meaning_en"
    }

    /// The note in the interface language.
    var localizedNote: String? {
        let value = L10n.isArabic ? note : (noteEn ?? note)
        return (value ?? "").isEmpty ? nil : value
    }
}

struct DhikrCategory: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let titleKey: String
    let symbol: String
    let items: [DhikrItem]
}

struct DhikrCollection: Codable, Sendable {
    let version: Int
    let reviewStatus: String
    let categories: [DhikrCategory]
}

struct DailyAyatList: Codable, Sendable {
    let version: Int
    let refs: [String]
}

struct Reciter: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let nameAr: String
    let nameEn: String
    let style: String
    let urlTemplate: String
    /// Other hosts serving the same files, tried in order when the primary fails.
    let fallbackTemplates: [String]?
    let licenseStatus: String

    enum CodingKeys: String, CodingKey {
        case id, style, urlTemplate, fallbackTemplates, licenseStatus
        case nameAr = "name_ar"
        case nameEn = "name_en"
    }

    init(id: String, nameAr: String, nameEn: String, style: String, urlTemplate: String,
         fallbackTemplates: [String]? = nil, licenseStatus: String) {
        self.id = id; self.nameAr = nameAr; self.nameEn = nameEn; self.style = style
        self.urlTemplate = urlTemplate; self.fallbackTemplates = fallbackTemplates; self.licenseStatus = licenseStatus
    }

    var localizedName: String { L10n.isArabic ? nameAr : nameEn }

    func url(surah: Int, ayah: Int) -> URL? { urls(surah: surah, ayah: ayah).first }

    /// The primary URL first, then each fallback host. Only HTTPS is accepted.
    func urls(surah: Int, ayah: Int) -> [URL] {
        let s = String(format: "%03d", surah)
        let a = String(format: "%03d", ayah)
        return ([urlTemplate] + (fallbackTemplates ?? [])).compactMap { template in
            guard template.hasPrefix("https://") else { return nil }
            return URL(string: template.replacingOccurrences(of: "{surah3}", with: s).replacingOccurrences(of: "{ayah3}", with: a))
        }
    }

    /// Valid when it has an id, names and an HTTPS template with both placeholders.
    var isUsable: Bool {
        !id.isEmpty && !nameAr.isEmpty && urlTemplate.hasPrefix("https://")
            && urlTemplate.contains("{surah3}") && urlTemplate.contains("{ayah3}")
    }
}

struct ReciterList: Codable, Sendable {
    let version: Int
    let reciters: [Reciter]
}

/// Loads curated JSON content. A newer copy published from the admin dashboard (signed,
/// verified by `ContentUpdater`) overrides the bundled copy when its version is higher.
@Observable
final class ContentRepository: @unchecked Sendable {
    static let shared = ContentRepository()

    private(set) var adhkar: DhikrCollection
    private(set) var duas: DhikrCollection
    private(set) var dailyAyat: DailyAyatList
    private(set) var reciters: [Reciter]

    static var overridesDirectory: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ContentOverrides", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init(bundle: Bundle = .main) {
        adhkar = Self.load("adhkar.json", bundle: bundle) ?? DhikrCollection(version: 0, reviewStatus: "missing", categories: [])
        duas = Self.load("duas.json", bundle: bundle) ?? DhikrCollection(version: 0, reviewStatus: "missing", categories: [])
        dailyAyat = Self.load("daily_ayat.json", bundle: bundle) ?? DailyAyatList(version: 0, refs: ["2:255"])
        reciters = ((Self.load("reciters.json", bundle: bundle) as ReciterList?)?.reciters ?? []).filter(\.isUsable)
    }

    /// The reciter catalogue from the server (version, hosts and fallbacks change without an app update).
    /// Saved only when it decodes, every reciter is usable and its version is newer than what the app has.
    @discardableResult
    func applyRemoteReciters(_ data: Data) -> Bool {
        guard let list = try? JSONDecoder().decode(ReciterList.self, from: data),
              !list.reciters.isEmpty, list.reciters.allSatisfy(\.isUsable),
              list.version >= Self.installedRecitersVersion(),
              list.reciters != reciters else { return false }
        do {
            try data.write(to: Self.overridesDirectory.appendingPathComponent("reciters.json"), options: .atomic)
        } catch { return false }
        reciters = list.reciters
        return true
    }

    static func installedRecitersVersion(bundle: Bundle = .main) -> Int {
        var best = 0
        if let url = bundle.url(forResource: "reciters", withExtension: "json"), let data = try? Data(contentsOf: url) {
            best = max(best, version(of: data))
        }
        if let data = try? Data(contentsOf: overridesDirectory.appendingPathComponent("reciters.json")) {
            best = max(best, version(of: data))
        }
        return best
    }

    func reload() {
        let fresh = ContentRepository()
        adhkar = fresh.adhkar; duas = fresh.duas; dailyAyat = fresh.dailyAyat; reciters = fresh.reciters
    }

    private static func load<T: Decodable>(_ name: String, bundle: Bundle) -> T? {
        let decoder = JSONDecoder()
        var candidates: [(Int, T)] = []
        if let url = bundle.url(forResource: name.replacingOccurrences(of: ".json", with: ""), withExtension: "json"),
           let data = try? Data(contentsOf: url), let value = try? decoder.decode(T.self, from: data) {
            candidates.append((version(of: data), value))
        }
        let overrideURL = overridesDirectory.appendingPathComponent(name)
        if let data = try? Data(contentsOf: overrideURL), let value = try? decoder.decode(T.self, from: data) {
            candidates.append((version(of: data), value))
        }
        return candidates.max { $0.0 < $1.0 }?.1
    }

    private static func version(of data: Data) -> Int {
        struct V: Decodable { let version: Int? }
        return (try? JSONDecoder().decode(V.self, from: data))?.version ?? 0
    }

    /// The ayah reference for a given day (same for everyone on that day).
    func dailyAyahRef(dayIndex: Int) -> (surah: Int, ayah: Int) {
        let refs = dailyAyat.refs
        let ref = refs[((dayIndex % refs.count) + refs.count) % refs.count]
        let parts = ref.split(separator: ":").compactMap { Int($0) }
        return (parts.first ?? 2, parts.count > 1 ? parts[1] : 255)
    }

    func category(_ id: String) -> DhikrCategory? {
        adhkar.categories.first { $0.id == id } ?? duas.categories.first { $0.id == id }
    }
}
