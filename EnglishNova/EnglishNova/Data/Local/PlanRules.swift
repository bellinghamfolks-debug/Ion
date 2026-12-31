import Foundation

/// How a day is divided, by its length. These come with the app and work offline; the server may send newer ones,
/// so a step's time or the order of the doors can be corrected without a new version of the app.
struct PlanRules: Codable, Equatable {
    enum Role: String, Codable, CaseIterable {
        case review, lesson, mistakes, recheck
        /// Grammar or writing.
        case language
        /// Whole sentences from memory.
        case sentences
        case words
        /// Listening or reading.
        case input
        /// Listening or reading one day, grammar or writing the next.
        case turn
        case listen, read, pronounce, speak, say, tutor, recall, apply
        /// Enjoyable listening, for the light day.
        case fun
    }

    struct Slot: Codable, Equatable {
        var role: Role
        var minutes: Int
        var block: Int
    }

    struct Recipe: Codable, Equatable {
        var minutes: Int
        var slots: [Slot]
        var breaks: [Int]

        private struct AnySlot: Decodable { let role: String; let minutes: Int; let block: Int }

        init(minutes: Int, breaks: [Int] = [], _ blocks: [[(Role, Int)]]) {
            self.minutes = minutes
            self.breaks = breaks
            slots = blocks.enumerated().flatMap { block, list in list.map { Slot(role: $0.0, minutes: $0.1, block: block) } }
        }

        /// A role from a newer version of the rules is left out, not refused.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            minutes = try container.decode(Int.self, forKey: .minutes)
            breaks = try container.decodeIfPresent([Int].self, forKey: .breaks) ?? []
            slots = try container.decode([AnySlot].self, forKey: .slots).compactMap { slot in
                Role(rawValue: slot.role).map { Slot(role: $0, minutes: slot.minutes, block: slot.block) }
            }
        }
    }

    struct Cap: Codable, Equatable { var minutes: Int; var words: Int }

    var version: Int
    var recipes: [Recipe]
    /// New words in a day, by its length.
    var newWords: [Cap]
    /// The order of the doors in the practice tab.
    var doors: [String]
    /// Content being corrected. Not put in anyone's day until it is back.
    var paused: [String]

    init(version: Int, recipes: [Recipe], newWords: [Cap], doors: [String], paused: [String] = []) {
        self.version = version
        self.recipes = recipes
        self.newWords = newWords
        self.doors = doors
        self.paused = paused
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        recipes = try container.decode([Recipe].self, forKey: .recipes)
        newWords = try container.decode([Cap].self, forKey: .newWords)
        doors = try container.decodeIfPresent([String].self, forKey: .doors) ?? []
        paused = try container.decodeIfPresent([String].self, forKey: .paused) ?? []
    }

    static let standard = PlanRules(
        version: 1,
        recipes: [
            Recipe(minutes: 10, [[(.review, 3), (.lesson, 5), (.say, 2)]]),
            Recipe(minutes: 15, [[(.review, 3), (.lesson, 10), (.say, 2)]]),
            Recipe(minutes: 30, [[(.review, 5), (.lesson, 12), (.turn, 8), (.speak, 5)]]),
            Recipe(minutes: 45, [[(.review, 7), (.lesson, 12), (.language, 11), (.input, 9), (.speak, 6)]]),
            Recipe(minutes: 60, breaks: [3], [[(.review, 10), (.lesson, 12), (.language, 15)], [(.input, 12), (.speak, 8)]]),
            Recipe(minutes: 90, breaks: [5], [[(.review, 12), (.lesson, 12), (.language, 15), (.mistakes, 5)],
                                              [(.listen, 13), (.read, 12), (.speak, 16)]]),
            Recipe(minutes: 120, breaks: [10], [[(.review, 12), (.lesson, 12), (.language, 20), (.words, 6), (.mistakes, 5)],
                                                [(.listen, 18), (.read, 15), (.pronounce, 7), (.speak, 15)]]),
            Recipe(minutes: 240, breaks: [10, 20, 10], [[(.review, 15), (.lesson, 24), (.words, 6), (.mistakes, 5)],
                                                        [(.language, 20), (.sentences, 14), (.recheck, 8), (.apply, 8)],
                                                        [(.listen, 25), (.read, 25)],
                                                        [(.pronounce, 10), (.speak, 15), (.tutor, 15), (.recall, 10)]])
        ],
        newWords: [Cap(minutes: 10, words: 4), Cap(minutes: 60, words: 8), Cap(minutes: 120, words: 16), Cap(minutes: 240, words: 25)],
        doors: PracticeDoor.ID.allCases.map(\.rawValue)
    )

    /// Rules that could leave someone without a day are refused.
    var isUsable: Bool {
        guard recipes.count >= 3, !newWords.isEmpty, newWords.allSatisfy({ (0...60).contains($0.words) && $0.minutes > 0 }) else { return false }
        return recipes.allSatisfy { recipe in
            let work = recipe.slots.reduce(0) { $0 + $1.minutes }, rest = recipe.breaks.reduce(0, +)
            return (5...300).contains(recipe.minutes) && recipe.slots.contains { $0.role == .lesson }
                && recipe.slots.allSatisfy { (1...60).contains($0.minutes) && (0...5).contains($0.block) }
                && recipe.breaks.allSatisfy { (0...60).contains($0) } && abs(work + rest - recipe.minutes) <= max(3, recipe.minutes / 10)
        }
    }

    /// The nearest recipe, stretched to the learner's own time.
    func slots(for minutes: Int) -> (slots: [Slot], breaks: [Int]) {
        let goal = Double(max(5, minutes))
        guard let recipe = recipes.min(by: { abs(log(goal / Double($0.minutes))) < abs(log(goal / Double($1.minutes))) }) else { return ([], []) }
        let factor = goal / Double(recipe.minutes)
        let breaks = recipe.breaks.map { Int((Double($0) * factor).rounded()) }
        guard factor != 1 else { return (recipe.slots, breaks) }
        return (recipe.slots.map { Slot(role: $0.role, minutes: max(2, Int((Double($0.minutes) * factor).rounded())), block: $0.block) }, breaks)
    }

    func newWords(for minutes: Int) -> Int {
        let caps = newWords.sorted { $0.minutes < $1.minutes }
        guard let first = caps.first, let last = caps.last else { return 8 }
        if minutes <= first.minutes { return first.words }
        if minutes >= last.minutes { return last.words }
        for (low, high) in zip(caps, caps.dropFirst()) where minutes <= high.minutes {
            let part = Double(minutes - low.minutes) / Double(high.minutes - low.minutes)
            return low.words + Int((part * Double(high.words - low.words)).rounded())
        }
        return last.words
    }
}

/// The newest usable rules: the app's own, or the server's when they are newer.
enum PlanRulesStore {
    private static let key = "plan.rules"

    static func current(_ defaults: UserDefaults = .standard) -> PlanRules {
        guard let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(PlanRules.self, from: data),
              saved.version > PlanRules.standard.version, saved.isUsable else { return .standard }
        return saved
    }

    static func save(_ data: Data, defaults: UserDefaults = .standard) {
        guard let rules = try? JSONDecoder().decode(PlanRules.self, from: data), rules.isUsable else { return }
        defaults.set(data, forKey: key)
    }
}
