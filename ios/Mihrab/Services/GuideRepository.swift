import Foundation

/// A text in the app's languages.
struct GuideText: Codable, Hashable, Sendable {
    private let values: [String: String]

    init(from decoder: Decoder) throws { values = try decoder.singleValueContainer().decode([String: String].self) }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(values) }

    var text: String { values[L10n.languageCode] ?? values["en"] ?? values["ar"] ?? "" }
}

/// Step-by-step guides (umrah, hajj, the Eids, the last ten nights…), built from
/// `content/data/guides_source.py`. Duas and ayahs are references to the verified texts.
struct Guide: Codable, Identifiable, Hashable, Sendable {
    /// How ticks are kept: once, one list a day, or one list a night (which ends at Fajr).
    enum Checklist: String, Codable, Sendable { case once, daily, nightly, none }

    struct Item: Codable, Identifiable, Hashable, Sendable {
        let id: String
        let title: GuideText
        let body: GuideText?
        let source: GuideText?
        let duas: [String]?
        let quran: QuranRef?
        /// "tawaf" or "sai": opens the counter.
        let counter: String?
    }

    struct Section: Codable, Identifiable, Hashable, Sendable {
        let id: String
        let title: GuideText
        let items: [Item]
        /// Things to avoid are listed, not ticked.
        var isTickable: Bool { id != "prohibitions" }
    }

    let id: String
    let symbol: String
    let checklist: Checklist
    let title: GuideText
    let intro: GuideText?
    let notice: GuideText?
    let kids: Bool?
    let sections: [Section]

    var tickableItems: [Item] { sections.filter(\.isTickable).flatMap(\.items) }
}

struct GuideCollection: Codable, Sendable {
    let version: Int
    let reviewStatus: String
    let guides: [Guide]
}

extension ContentRepository {
    static let guides: GuideCollection = {
        guard let url = Bundle.main.url(forResource: "guides", withExtension: "json", subdirectory: "Content")
                ?? Bundle.main.url(forResource: "guides", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(GuideCollection.self, from: data) else {
            return GuideCollection(version: 0, reviewStatus: "missing", guides: [])
        }
        return value
    }()

    static func guide(_ id: String) -> Guide? { guides.guides.first { $0.id == id } }

    /// A dhikr or dua by its id, wherever it is filed.
    func dhikr(_ id: String) -> DhikrItem? {
        for c in duas.categories { if let i = c.items.first(where: { $0.id == id }) { return i } }
        for c in adhkar.categories { if let i = c.items.first(where: { $0.id == id }) { return i } }
        return nil
    }
}
