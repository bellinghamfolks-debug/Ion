import Foundation

/// One thing to do today: a lesson, an article, an episode, a mission… whatever fits the learner's weak spots and time.
struct StudyItem: Codable, Hashable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case review, check, unitTest, unitCheck, lesson
        case foundation, grammar, contrast, produce, writing, article, situation, episode, part, career, mission, drill, talk, words, phrases
    }
    /// The content's own id ("g-a1-01", "pod-A1-01"…).
    let id: String
    let kind: Kind
    let skill: AdvancedSkillDomain
    let level: String
    let title: String
    let titleAr: String
    var minutes: Int
    /// The same lesson can be there twice: to learn, and to check again.
    var key: String { kind.rawValue + ":" + id }
    /// Words from the learner's review that this text uses.
    var returning = 0

    /// Where its result is kept in the learner's progress.
    var resultID: String {
        switch kind {
        case .check: return DelayedMastery.laterID(LibraryBookmarks.knowledgeID(id))
        case .unitTest: return "unit-test:" + id
        case .unitCheck: return DelayedMastery.laterID("unit-test:" + id)
        case .talk: return LibraryBookmarks.knowledgeID("one-minute")
        default: return LibraryBookmarks.knowledgeID(id)
        }
    }
}

/// Chooses a day's work from everything in the app. Time goes to each skill by how weak it is, an area practised
/// yesterday gets less, one left for a week gets more, and nothing already finished is offered again.
enum StudyPlanEngine {
    struct Input {
        var minutes: Int
        var level: CEFRLevel
        var mode: StudyMode = .balanced
        var progress: UserProgressSnapshot
        var dueWords = 0
        /// Lessons and tests passed days ago, ready for their second check.
        var checks: [StudyItem] = []
        var lessons: [StudyItem] = []
        /// In order of use inside each level.
        var library: [StudyItem] = []
        var now = Date.now
    }

    static let skills: [AdvancedSkillDomain] = [.listening, .speaking, .reading, .writing, .grammar, .vocabulary]

    static func plan(_ input: Input) -> [StudyItem] {
        let goal = max(5, input.minutes)
        var items: [StudyItem] = [], left = goal
        func add(_ item: StudyItem) { items.append(item); left -= item.minutes }

        if input.dueWords > 0 {
            let minutes = min(max(3, Int((Double(input.dueWords) * 0.4).rounded(.up))), max(4, goal / 5))
            let words = min(input.dueWords, Int(Double(minutes) / 0.4))
            add(StudyItem(id: "review", kind: .review, skill: .vocabulary, level: input.level.rawValue, title: "Review \(words) words",
                          titleAr: ArabicCount.agree("راجع \(words) كلمة"), minutes: minutes))
        }
        for check in input.checks.prefix(goal >= 90 ? 4 : (goal >= 30 ? 2 : 1)) where left >= check.minutes { add(check) }
        for lesson in input.lessons.prefix(goal >= 180 ? 2 : 1) where left >= lesson.minutes || items.count < 2 { add(lesson) }

        let weights = weights(input)
        let total = weights.values.reduce(0, +)
        let share = Double(max(0, left))
        var given: [AdvancedSkillDomain: Double] = [:]
        var taken = Set<String>(), kinds: [StudyItem.Kind: Int] = [:]
        while left >= 3 {
            // The skill furthest behind its share of the time goes next, if something of its fits.
            let order = skills.sorted { a, b in
                let x = share * (weights[a] ?? 0) / total - (given[a] ?? 0), y = share * (weights[b] ?? 0) / total - (given[b] ?? 0)
                return x == y ? a.rawValue < b.rawValue : x > y
            }
            var picked: StudyItem?
            for skill in order {
                let open = input.library.filter { $0.skill == skill && $0.minutes <= left + 6 && !taken.contains($0.key) }
                picked = best(open, input: input, kinds: kinds)
                if picked != nil { break }
            }
            guard let picked else { break }
            taken.insert(picked.key)
            kinds[picked.kind, default: 0] += 1
            given[picked.skill, default: 0] += Double(picked.minutes)
            add(picked)
        }
        return items
    }

    /// 0.35 for a strong skill, about 1 for a weak one, before the adjustments.
    static func weights(_ input: Input) -> [AdvancedSkillDomain: Double] {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: input.now) ?? input.now
        let recent = input.progress.practiceSessions.filter { input.now.timeIntervalSince($0.createdAt) < 21 * 86_400 }
        let favoured: Set<AdvancedSkillDomain> = switch input.mode {
        case .balanced: []
        case .exam: [.reading, .grammar, .vocabulary]
        case .conversation: [.speaking, .listening]
        case .career: [.speaking, .writing]
        case .calm: [.listening, .reading]
        }
        return Dictionary(uniqueKeysWithValues: skills.map { skill in
            let sessions = recent.filter { $0.domain == skill }
            let score = sessions.isEmpty ? 0.5 : sessions.map(\.score).reduce(0, +) / Double(sessions.count)
            var weight = max(0.35, 1.35 - score)
            if sessions.contains(where: { calendar.isDate($0.createdAt, inSameDayAs: yesterday) }) { weight *= 0.8 }
            if !sessions.contains(where: { input.now.timeIntervalSince($0.createdAt) < 7 * 86_400 }) { weight *= 1.25 }
            if favoured.contains(skill) { weight *= 1.5 }
            return (skill, weight)
        })
    }

    /// The least used kind first; inside it the learner's level, then what was started, then what brings back their own words.
    private static func best(_ open: [StudyItem], input: Input, kinds: [StudyItem.Kind: Int]) -> StudyItem? {
        let states = input.progress.knowledgeStates
        let day = Calendar.current.ordinality(of: .day, in: .era, for: input.now) ?? 0
        let all = StudyItem.Kind.allCases
        func key(_ position: Int, _ item: StudyItem) -> [Int] {
            let started = DelayedMastery.stage(item.resultID, in: states, now: input.now) == .learning
            return [distance(item.level, input.level), kinds[item.kind] ?? 0, ((all.firstIndex(of: item.kind) ?? 0) + day) % all.count,
                    started ? 0 : 1, -min(item.returning, 9), position]
        }
        return open.enumerated().map { (key: key($0.offset, $0.element), item: $0.element) }.min { $0.key.lexicographicallyPrecedes($1.key) }?.item
    }

    /// The learner's level, then the next one, then the one before, and so on.
    private static func distance(_ level: String, _ learner: CEFRLevel) -> Int {
        let all = CEFRLevel.allCases.map(\.rawValue)
        let from = max(1, all.firstIndex(of: learner.rawValue) ?? 1), to = all.firstIndex(of: level) ?? from
        return to >= from ? (to - from) * 2 : (from - to) * 2 + 1
    }

    static func isDone(_ item: StudyItem, progress: UserProgressSnapshot, dueWords: Int, reviewedToday: Int, now: Date = .now) -> Bool {
        func today(_ date: Date?) -> Bool { date.map { Calendar.current.isDate($0, inSameDayAs: now) } ?? false }
        switch item.kind {
        case .review: return dueWords == 0 || Double(reviewedToday) >= Double(item.minutes) / 0.4 - 1
        case .lesson: return today(progress.lessons[item.id]?.completedAt)
        default: return today(progress.knowledgeStates[item.resultID]?.lastReviewedAt)
        }
    }

    // MARK: - Everything there is to choose from

    static func library(progress: UserProgressSnapshot, cards: [ReviewCard], level: CEFRLevel) async -> [StudyItem] {
        let store = LibraryStore.shared
        let states = progress.knowledgeStates
        let near = Set(CEFRLevel.allCases.map(\.rawValue).enumerated().filter { abs($0.offset - max(1, CEFRLevel.allCases.firstIndex(of: level) ?? 1)) <= 1 }.map(\.element))
        // Words the learner is still learning are worth meeting in a real text.
        let learning = cards.filter { !ProgressForecast.isMastered($0) && $0.lastReviewedAt != nil }.suffix(250)
        func open(_ id: String) -> Bool { [.new, .learning].contains(DelayedMastery.stage(LibraryBookmarks.knowledgeID(id), in: states)) }
        func piece(_ p: LibraryPiece, _ kind: StudyItem.Kind, _ skill: AdvancedSkillDomain, extra: Int) async -> StudyItem {
            let words = near.contains(p.level) ? await store.returning(Array(learning), in: p).count : 0
            return StudyItem(id: p.id, kind: kind, skill: skill, level: p.level, title: p.title, titleAr: p.titleAr, minutes: p.minutes + extra, returning: words)
        }
        let shown = level == .a0 ? "A1" : level.rawValue
        var items: [StudyItem] = []
        for x in await store.situations() where open(x.id) { items.append(await piece(x, .situation, .listening, extra: 5)) }
        for x in await store.podcasts() where open(x.id) { items.append(await piece(x, .episode, .listening, extra: 4)) }
        for series in await store.seasons() + store.books() {
            if let next = series.parts.first(where: { open($0.id) }) { items.append(await piece(next, .part, .listening, extra: 4)) }
        }
        for x in await store.articles() where level != .a0 && open(x.id) { items.append(await piece(x.piece, .article, .reading, extra: 6)) }
        for x in await store.careers() where open(x.id) { items.append(await piece(x, .career, .speaking, extra: 8)) }
        for x in await store.missions() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .mission, skill: .speaking, level: x.level, title: x.title, titleAr: x.titleAr, minutes: 12))
        }
        for x in await store.drills() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .drill, skill: .speaking, level: shown, title: x.title, titleAr: x.titleAr, minutes: 8))
        }
        // A complete beginner reads letters and sounds before articles.
        if level == .a0 {
            for x in await store.foundation() where open(x.id) {
                items.append(StudyItem(id: x.id, kind: .foundation, skill: .reading, level: "A1", title: x.title, titleAr: x.titleAr, minutes: 8))
            }
        }
        items.append(StudyItem(id: "one-minute", kind: .talk, skill: .speaking, level: shown, title: "One minute non-stop", titleAr: "دقيقة بلا توقف", minutes: 4))
        for x in await store.grammar() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .grammar, skill: .grammar, level: x.level, title: x.title, titleAr: x.titleAr, minutes: 15))
        }
        for x in await store.contrast() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .contrast, skill: .grammar, level: x.level, title: x.title, titleAr: x.titleAr, minutes: 7))
        }
        for x in await store.produceSets() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .produce, skill: .writing, level: x.level, title: x.title, titleAr: x.titleAr, minutes: 14))
        }
        for x in await store.writing() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .writing, skill: .writing, level: x.level, title: x.title, titleAr: x.titleAr,
                                   minutes: ["A1": 12, "A2": 15, "B1": 20, "B2": 25][x.level] ?? 30))
        }
        for x in await store.phrases() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .phrases, skill: .vocabulary, level: x.items.first?.level ?? "B1", title: x.title, titleAr: x.titleAr, minutes: 8))
        }
        let known = Set(cards.map(\.id))
        for set in await store.wordSets() where !set.words.allSatisfy({ known.contains($0.id) }) {
            items.append(StudyItem(id: set.id, kind: .words, skill: .vocabulary, level: set.words[0].l, title: set.words.prefix(4).map(\.w).joined(separator: ", ") + "…",
                                   titleAr: "عشر كلمات جديدة", minutes: 6))
        }
        return items
    }

    /// Grammar rules, sentence sets and unit tests that were passed at least three days ago, then finished units not yet tested.
    static func checks(progress: UserProgressSnapshot, catalog: CourseCatalog?, now: Date = .now) async -> [StudyItem] {
        let store = LibraryStore.shared
        func due(_ id: String) -> Bool { DelayedMastery.stage(id, in: progress.knowledgeStates, now: now) == .due }
        var items: [StudyItem] = []
        for x in await store.grammar() where due(LibraryBookmarks.knowledgeID(x.id)) {
            items.append(StudyItem(id: x.id, kind: .check, skill: .grammar, level: x.level, title: x.title, titleAr: x.titleAr, minutes: 4))
        }
        for x in await store.produceSets() where due(LibraryBookmarks.knowledgeID(x.id)) {
            items.append(StudyItem(id: x.id, kind: .check, skill: .writing, level: x.level, title: x.title, titleAr: x.titleAr, minutes: 5))
        }
        for level in catalog?.levels ?? [] {
            for unit in level.units where due(UnitMastery.knowledgeID(unit)) {
                items.append(StudyItem(id: unit.id, kind: .unitCheck, skill: .vocabulary, level: level.level.rawValue, title: unit.titleEn, titleAr: unit.titleAr, minutes: 8))
            }
        }
        for level in catalog?.levels ?? [] {
            for unit in level.units where [.new, .learning].contains(DelayedMastery.stage(UnitMastery.knowledgeID(unit), in: progress.knowledgeStates, now: now)) {
                guard !unit.lessons.isEmpty, unit.lessons.allSatisfy({ progress.lessons[$0.id]?.completedAt != nil }) else { continue }
                items.append(StudyItem(id: unit.id, kind: .unitTest, skill: .vocabulary, level: level.level.rawValue, title: unit.titleEn, titleAr: unit.titleAr, minutes: 8))
            }
        }
        return items
    }
}

/// Today's plan stays the same all day, whatever is finished in it, until the goal, the level or the day changes.
enum StudyPlanStore {
    struct Saved: Codable, Equatable { let day: String; let minutes: Int; let level: String; let items: [StudyItem] }
    private static let key = "study.plan"

    static func today(minutes: Int, level: CEFRLevel, defaults: UserDefaults = .standard) -> [StudyItem]? {
        guard let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.day == DailySessionStore.dayKey(.now), saved.minutes == minutes, saved.level == level.rawValue, !saved.items.isEmpty else { return nil }
        return saved.items
    }

    static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    static func save(_ items: [StudyItem], minutes: Int, level: CEFRLevel, defaults: UserDefaults = .standard) {
        let saved = Saved(day: DailySessionStore.dayKey(.now), minutes: minutes, level: level.rawValue, items: items)
        defaults.set(try? JSONEncoder().encode(saved), forKey: key)
    }
}

/// Every eight weeks the learner is measured again, and hears what changed.
enum ProgressMeasure {
    static let interval = 56

    static func daysSinceLast(_ progress: UserProgressSnapshot, now: Date = .now) -> Int? {
        guard let last = progress.placementHistory.last?.date ?? progress.lastPlacementResult?.completedAt else { return nil }
        return Calendar.current.dateComponents([.day], from: last, to: now).day
    }

    static func isDue(_ progress: UserProgressSnapshot, now: Date = .now) -> Bool { (daysSinceLast(progress, now: now) ?? 0) >= interval }

    struct Comparison: Equatable {
        struct Skill: Equatable, Identifiable { let id: String; let before: String; let after: String }
        let before: PlacementHistoryEntry
        let after: PlacementHistoryEntry
        let skills: [Skill]
        let minutes: Int
        let lessons: Int
        let newWords: Int
    }

    /// The newest test against the one before it, and the study between them.
    static func compare(_ progress: UserProgressSnapshot, cards: [ReviewCard]) -> Comparison? {
        guard progress.placementHistory.count >= 2 else { return nil }
        let after = progress.placementHistory[progress.placementHistory.count - 1], before = progress.placementHistory[progress.placementHistory.count - 2]
        guard before.date <= after.date else { return nil }
        let span = before.date...after.date
        let skills = after.skills.keys.sorted().compactMap { id -> Comparison.Skill? in
            guard let old = before.skills[id], let new = after.skills[id] else { return nil }
            return .init(id: id, before: old, after: new)
        }
        return Comparison(before: before, after: after, skills: skills,
                          minutes: progress.activity.filter { span.contains($0.date) }.reduce(0) { $0 + max(0, $1.minutes) },
                          lessons: progress.lessons.values.filter { $0.completedAt.map(span.contains) ?? false }.count,
                          newWords: cards.filter { span.contains($0.addedAt) && $0.repetitions >= 2 }.count)
    }
}
