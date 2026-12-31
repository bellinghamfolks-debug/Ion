import Foundation

/// A word for the widget and the watch. The app shares today's word and the due count; without them (no shared
/// storage, or the app wasn't opened today) a bundled list gives a word for every day of the year.
struct DailyWord: Codable, Hashable, Identifiable {
    let w: String
    let ar: String
    let ex: String
    let exAr: String
    var id: String { w }

    static let group = "group.com.englishnova.app"

    static func all(in bundle: Bundle = .main) -> [DailyWord] {
        guard let url = bundle.url(forResource: "daily_words", withExtension: "json") ?? bundle.url(forResource: "daily_words", withExtension: "json", subdirectory: "Library"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([DailyWord].self, from: data)) ?? []
    }

    static func today(from words: [DailyWord], date: Date = .now) -> DailyWord? {
        guard !words.isEmpty else { return nil }
        return words[(Calendar(identifier: .gregorian).ordinality(of: .day, in: .era, for: date) ?? 0) % words.count]
    }

    /// `left`: minutes left of today's plan, 0 when it is finished.
    struct Shared: Codable { let day: String; let word: DailyWord?; let due: Int; var left: Int? }

    static func dayKey(_ date: Date = .now) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    static func share(_ word: DailyWord?, due: Int, left: Int? = nil) {
        guard let defaults = UserDefaults(suiteName: group), let data = try? JSONEncoder().encode(Shared(day: dayKey(), word: word, due: due, left: left)) else { return }
        defaults.set(data, forKey: "today")
    }

    static func shared(on date: Date = .now) -> Shared? {
        guard let data = UserDefaults(suiteName: group)?.data(forKey: "today"), let value = try? JSONDecoder().decode(Shared.self, from: data), value.day == dayKey(date) else { return nil }
        return value
    }
}
