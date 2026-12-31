import Foundation

/// One thing to do today: a lesson, an article, an episode, a mission… whatever fits the learner's weak spots and time.
struct StudyItem: Codable, Hashable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case review, check, unitTest, unitCheck, lesson
        /// The end of a level: its project, one task at a time, and its test.
        case project, levelTest
        /// Written by the coach for this learner: practice on the cause of their mistakes, and a text about something they care about.
        case made, mytext
        /// The rest of the app: a conversation, a story, one hard sound, stress and fast speech, a text the learner brought, an interview question,
        /// a full STEP test, and the screens in `Activity`.
        case scenario, story, sound, rhythm, own, interview, stepForm, activity, game
        /// A finished lesson that is due again, practice on a target, open mistakes, two sentences aloud, a call, today's lesson from memory, a part of the IELTS plan.
        case lessonReview, target, mistakes, say, tutor, recall, exam
        /// Four sentences on the rule under a repeated mistake, and a few questions on old things that come without warning.
        case probe, surprise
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
    var key: String { kind.rawValue + ":" + id + (part.map { "#\($0)" } ?? "") }
    /// Words from the learner's review that this text uses.
    var returning = 0
    /// Of a lesson divided between two days: 1 or 2.
    var part: Int?

    /// Where its result is kept in the learner's progress.
    var resultID: String {
        switch kind {
        case .check: return DelayedMastery.laterID(LibraryBookmarks.knowledgeID(id))
        case .unitTest: return "unit-test:" + id
        case .unitCheck: return DelayedMastery.laterID("unit-test:" + id)
        case .talk: return LibraryBookmarks.knowledgeID("one-minute")
        case .target: return LibraryBookmarks.knowledgeID("target-" + id)
        case .mistakes: return "remedial-mistakes"
        case .activity, .game: return Activity.resultID(id)
        case .say, .recall, .tutor: return LibraryBookmarks.knowledgeID("day-" + kind.rawValue)
        case .probe: return Diagnosis.probeID(id)
        case .surprise: return Surprise.resultID
        default: return LibraryBookmarks.knowledgeID(id)
        }
    }
}

/// What there is to choose from, and how much each skill needs. The day itself is made by `DayPlanner`.
enum StudyPlanEngine {
    struct Input {
        var level: CEFRLevel
        var mode: StudyMode = .balanced
        var progress: UserProgressSnapshot
        var now = Date.now
        /// The coach's correction to each skill's share.
        var push: [AdvancedSkillDomain: Double] = [:]
        /// Skills whose practice is above or below the learner's level.
        var levels: [AdvancedSkillDomain: CEFRLevel] = [:]
    }

    static let skills: [AdvancedSkillDomain] = [.listening, .speaking, .reading, .writing, .grammar, .vocabulary]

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
            let score = Recency.average(sessions.map { ($0.score, $0.createdAt) }, now: input.now) ?? 0.5
            var weight = max(0.35, 1.35 - score)
            if sessions.contains(where: { calendar.isDate($0.createdAt, inSameDayAs: yesterday) }) { weight *= 0.8 }
            if !sessions.contains(where: { input.now.timeIntervalSince($0.createdAt) < 7 * 86_400 }) { weight *= 1.25 }
            if favoured.contains(skill) { weight *= 1.5 }
            return (skill, weight * (input.push[skill] ?? 1))
        })
    }

    /// What the coach asked for, in its order, then a target's own content. Then the learner's level, what wasn't done last time, the least used kind,
    /// what was started, and what brings back their own words.
    static func best(_ open: [StudyItem], input: Input, kinds: [StudyItem.Kind: Int], first: Set<String> = [], tired: Set<String> = [], harder: Bool = false,
                     wanted: [String: Int] = [:]) -> StudyItem? {
        let states = input.progress.knowledgeStates
        let day = Calendar.current.ordinality(of: .day, in: .era, for: input.now) ?? 0
        let all = StudyItem.Kind.allCases
        func key(_ position: Int, _ item: StudyItem) -> [Int] {
            let own = input.levels[item.skill] ?? input.level
            let aim = harder ? CEFRLevel.allCases.first { $0.rawValue > own.rawValue } ?? own : own
            let started = DelayedMastery.stage(item.resultID, in: states, now: input.now) == .learning
            return [wanted[item.key] ?? (first.contains(item.id) ? 20 : 99), distance(item.level, aim), tired.contains(item.kind.rawValue) ? 1 : 0, kinds[item.kind] ?? 0,
                    ((all.firstIndex(of: item.kind) ?? 0) + day) % all.count, started ? 0 : 1, -min(item.returning, 9), position]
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
        case .lesson:
            // The first half is over when the saved place is past the middle.
            if item.part == 1, let place = LessonPlaces.place(item.id), place.index >= place.half { return true }
            return today(progress.lessons[item.id]?.completedAt)
        case .lessonReview: return today(progress.lessonReviews[item.id]?.lastReviewedAt)
        case .project: return Journey.projectParts.contains { today(progress.knowledgeStates["project:\(item.id)-\($0)"]?.lastReviewedAt) }
        case .levelTest: return today(progress.placementHistory.last?.date)
        case .target:
            return TargetTopic(rawValue: item.id)?.evidence.contains { today(progress.knowledgeStates[$0]?.lastReviewedAt) } ?? false
        case .exam:
            // A mock test or a round of corrections is over when the learner says so.
            guard ["listening", "reading", "writing", "speaking"].contains(item.id) else { return false }
            return progress.practiceSessions.contains { $0.domain == item.skill && today($0.createdAt) }
        default: return today(progress.knowledgeStates[item.resultID]?.lastReviewedAt)
        }
    }

    // MARK: - Everything there is to choose from

    static func library(progress: UserProgressSnapshot, cards: [ReviewCard], level: CEFRLevel, goal: LearningPathwayID = .foundations, now: Date = .now) async -> [StudyItem] {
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
        // The rest of the app.
        for x in ConversationLibrary.scenarios where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .scenario, skill: .speaking, level: x.level.rawValue, title: x.titleEn, titleAr: x.titleAr, minutes: 8))
        }
        for (id, level, title, titleAr) in InteractiveStoryLibrary.stories.map({ ($0.id, $0.level, $0.titleEn, $0.titleAr) }) + ReferenceLibrary.stories.map({ ($0.recordID, $0.level, $0.titleEn, $0.titleAr) })
        where progress.stories[id]?.completedAt == nil && open(id) {
            items.append(StudyItem(id: id, kind: .story, skill: .reading, level: level.rawValue, title: title, titleAr: titleAr, minutes: 8))
        }
        for x in await store.sounds() where open(x.id) {
            items.append(StudyItem(id: x.id, kind: .sound, skill: .speaking, level: shown, title: x.title, titleAr: x.titleAr, minutes: 6))
        }
        for (id, title, titleAr) in await store.stress().map({ ($0.id, $0.title, $0.titleAr) }) + store.fastSpeech().map({ ($0.id, $0.title, $0.titleAr) }) where level != .a0 && open(id) {
            items.append(StudyItem(id: id, kind: .rhythm, skill: .speaking, level: shown, title: title, titleAr: titleAr, minutes: 6))
        }
        // What the learner brought is what they want to read.
        for x in ImportedPieces.all() where open(x.id) { items.append(await piece(x, .own, .reading, extra: 6)) }
        if [.careerEnglish, .legalGovernance].contains(goal) {
            for x in AdvancedPracticeLibrary.interviewQuestions where open(x.id) && (goal == .legalGovernance || x.category != .legalGovernance) {
                items.append(StudyItem(id: x.id, kind: .interview, skill: .speaking, level: x.level.rawValue, title: x.question, titleAr: x.questionAr, minutes: 6))
            }
        }
        return items + Activity.open(progress: progress, level: level, goal: goal, names: await PracticeCatalog.names(), now: now)
    }

    /// Grammar rules, sentence sets and unit tests that were passed at least three days ago, then finished units not yet tested.
    static func checks(progress: UserProgressSnapshot, catalog: CourseCatalog?, now: Date = .now) async -> [StudyItem] {
        let store = LibraryStore.shared
        func due(_ id: String) -> Bool { DelayedMastery.stage(id, in: progress.knowledgeStates, now: now).isAsked }
        var items: [StudyItem] = []
        if let catalog {
            for candidate in LessonReviewEngine.dueCandidates(catalog: catalog, snapshot: progress, now: now).prefix(6) {
                items.append(StudyItem(id: candidate.id, kind: .lessonReview, skill: .vocabulary, level: candidate.lesson.levelHint.rawValue,
                                       title: candidate.lesson.titleEn, titleAr: candidate.lesson.titleAr, minutes: 5))
            }
        }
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
                guard !unit.lessons.isEmpty, unit.lessons.allSatisfy({ Journey.isOver($0, progress) }) else { continue }
                items.append(StudyItem(id: unit.id, kind: .unitTest, skill: .vocabulary, level: level.level.rawValue, title: unit.titleEn, titleAr: unit.titleAr, minutes: 8))
            }
        }
        return inTurns(items, states: progress.knowledgeStates, now: now)
    }

    /// Finished lessons come back so often that, first in the line, they would leave no day for anything else. So second checks, old rules,
    /// lesson reviews and unit tests take turns, and another of them leads every day.
    static func inTurns(_ items: [StudyItem], states: [String: KnowledgeState], now: Date) -> [StudyItem] {
        func isOld(_ item: StudyItem) -> Bool { DelayedMastery.stage(item.checkedID, in: states, now: now) == .recheck }
        let checks = items.filter { [.check, .unitCheck].contains($0.kind) }
        var lines = [checks.filter { !isOld($0) }, items.filter { $0.kind == .lessonReview }, checks.filter(isOld), items.filter { $0.kind == .unitTest }].filter { !$0.isEmpty }
        guard !lines.isEmpty else { return [] }
        let start = (Calendar.current.ordinality(of: .day, in: .era, for: now) ?? 0) % lines.count
        lines = Array(lines[start...] + lines[..<start])
        return (0..<(lines.map(\.count).max() ?? 0)).flatMap { place in lines.compactMap { $0.indices.contains(place) ? $0[place] : nil } }
    }
}

extension StudyItem {
    /// What a check is about: the id of the thing learned, without the mark that this is a later check.
    var checkedID: String { kind == .unitCheck ? "unit-test:" + id : LibraryBookmarks.knowledgeID(id) }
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
