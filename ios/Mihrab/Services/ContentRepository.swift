import Foundation

struct QuranRef: Codable, Hashable, Sendable {
    let surah: Int
    let from: Int
    let to: Int
}

struct DhikrItem: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case quran, hadith }
    let id: String
    let type: Kind
    let quran: QuranRef?
    let text: String?
    let repeatCount: Int
    let source: String
    let meaningEn: String?

    enum CodingKeys: String, CodingKey {
        case id, type, quran, text, source
        case repeatCount = "repeat"
        case meaningEn = "meaning_en"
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
    let licenseStatus: String

    enum CodingKeys: String, CodingKey {
        case id, style, urlTemplate, licenseStatus
        case nameAr = "name_ar"
        case nameEn = "name_en"
    }

    var localizedName: String { L10n.isArabic ? nameAr : nameEn }

    func url(surah: Int, ayah: Int) -> URL? {
        let s = String(format: "%03d", surah)
        let a = String(format: "%03d", ayah)
        return URL(string: urlTemplate.replacingOccurrences(of: "{surah3}", with: s).replacingOccurrences(of: "{ayah3}", with: a))
    }
}

struct ReciterList: Codable, Sendable {
    let version: Int
    let reciters: [Reciter]
}

/// Loads curated JSON content. A newer copy published from the admin dashboard (signed,
/// verified by `ContentUpdater`) overrides the bundled copy when its version is higher.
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
        reciters = (Self.load("reciters.json", bundle: bundle) as ReciterList?)?.reciters ?? []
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
