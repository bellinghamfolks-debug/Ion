import Foundation

/// How well one thing is known. It goes up only with proof, and it comes down when the proof turns against it.
enum KnowledgeGrade: Int, CaseIterable, Comparable {
    case unseen, met, understood, helped, alone, applied, kept

    static func < (a: KnowledgeGrade, b: KnowledgeGrade) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .unseen: return LE("لم تتعلمه بعد", "Not met yet")
        case .met: return LE("تعرّفت عليه", "Met once")
        case .understood: return LE("تفهمه", "Understood")
        case .helped: return LE("تستعمله مع الشرح أو بعده مباشرة", "Used with help, or right after the lesson")
        case .alone: return LE("تذكرته وحدك بعد أيام", "Remembered alone, days later")
        case .applied: return LE("استعملته في جمل جديدة", "Used in new sentences")
        case .kept: return LE("ثبت مع مرور الوقت", "Still there after weeks")
        }
    }

    /// A rule, a sentence set or a unit, by its knowledge id.
    static func of(_ id: String, in states: [String: KnowledgeState], now: Date = .now) -> KnowledgeGrade {
        switch DelayedMastery.stage(id, in: states, now: now) {
        case .new: return .unseen
        case .learning: return (states[id]?.successes ?? 0) > 0 ? .understood : .met
        case .waiting, .due: return .helped
        case .mastered, .recheck:
            switch states[DelayedMastery.laterID(id)]?.kept ?? 1 {
            case ...1: return .alone
            case 2: return .applied
            default: return .kept
            }
        }
    }

    static func of(_ card: ReviewCard) -> KnowledgeGrade {
        func right(_ facet: WordFacet) -> Bool { card.facets?[facet.rawValue].map { $0.right > $0.wrong } ?? false }
        guard card.lastReviewedAt != nil else { return .met }
        guard card.repetitions > 0 else { return .met }
        let produced = right(.written) || right(.used)
        if card.stabilityDays >= 45, produced { return .kept }
        if right(.used) { return .applied }
        if right(.written) { return .alone }
        return card.repetitions >= 2 || right(.heard) ? .helped : .understood
    }
}

/// How sure the app is of what it says about something: many results, recent and agreeing, or only a few.
struct Certainty: Equatable {
    let share: Double
    var isLow: Bool { share < 0.5 }

    static func of(_ state: KnowledgeState?, now: Date = .now) -> Certainty {
        guard let state, let last = state.lastReviewedAt else { return Certainty(share: 0) }
        return make(right: state.successes, wrong: state.lapses, last: last, now: now)
    }

    /// Everything that asked about the same thing, together.
    static func of(asked states: [KnowledgeState], now: Date = .now) -> Certainty {
        guard let last = states.compactMap(\.lastReviewedAt).max() else { return Certainty(share: 0) }
        return make(right: states.reduce(0) { $0 + $1.successes }, wrong: states.reduce(0) { $0 + $1.lapses }, last: last, now: now)
    }

    static func make(right: Int, wrong: Int, last: Date, now: Date) -> Certainty {
        let total = Double(right + wrong), agree = total == 0 ? 0 : Double(max(right, wrong)) / total
        let age = max(0, now.timeIntervalSince(last) / 86_400)
        return Certainty(share: min(1, total / (total + 2) * agree * max(0.4, 1 - age / 240)))
    }
}

/// Right one time and wrong the next: not known, only sometimes remembered.
enum Fragile {
    static func isFragile(_ state: KnowledgeState) -> Bool { state.successes > 0 && state.lapses > 0 && state.kept < 2 && state.lapses * 3 >= state.successes }
    static func isFragile(_ card: ReviewCard) -> Bool { card.lapses >= 2 && !ProgressForecast.isMastered(card) }
}

// MARK: - Words

/// Which side of a word to ask about next, and how an answer that was typed is marked.
enum WordCheck {
    /// The side with the least proof, among those the learner is ready for. Writing and using wait until the word can be recognised.
    static func facet(for card: ReviewCard) -> WordFacet {
        var open: [WordFacet] = [.read]
        if card.repetitions >= 1 { open.append(.heard) }
        if card.repetitions >= 2, card.stabilityDays >= 2, isTypable(card.word.english) {
            open.append(.written)
            if card.repetitions >= 3, card.stabilityDays >= 6, gap(card.word) != nil { open.append(.used) }
        }
        func proof(_ facet: WordFacet) -> Int {
            let result = card.facets?[facet.rawValue] ?? FacetResult()
            // Reading was already shown by coming this far. A side that keeps failing gives the others a turn.
            return result.right - (result.wrong >= 3 ? 0 : result.wrong) + (facet == .read && card.repetitions >= 1 ? 1 : 0)
        }
        return open.enumerated().min { (proof($0.element), $0.offset) < (proof($1.element), $1.offset) }?.element ?? .read
    }

    static func isTypable(_ english: String) -> Bool {
        english.count <= 28 && english.split(separator: " ").count <= 3 && english.range(of: #"^[A-Za-z][A-Za-z' -]*$"#, options: .regularExpression) != nil
    }

    /// The word's own example without the word.
    static func gap(_ word: VocabularyWord) -> String? {
        guard let range = word.example.range(of: #"(?<![A-Za-z])"# + NSRegularExpression.escapedPattern(for: word.english) + #"(?![A-Za-z])"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return word.example.replacingCharacters(in: range, with: "____")
    }

    /// Near-synonyms share a meaning, so the first letter and the length say which one is asked for.
    static func hint(_ english: String) -> String {
        let first = english.prefix(1).lowercased(), words = english.split(separator: " ").count
        return words > 1 ? LfE("عبارة من %@ كلمات، تبدأ بحرف %@", "%@ words, beginning with %@", "\(words)", first)
                         : LfE("تبدأ بحرف %@، وعدد حروفها %@", "Begins with %@, %@ letters", first, "\(english.count)")
    }

    /// Good when it is right, hard when one letter slipped, again when it is another word.
    static func mark(_ typed: String, for english: String) -> ReviewGrade {
        func plain(_ text: String) -> String {
            var value = text.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .,!?\n\t"))
            for start in ["to ", "a ", "an ", "the "] where value.hasPrefix(start) { value.removeFirst(start.count) }
            return value.split(separator: " ").joined(separator: " ")
        }
        let mine = plain(typed), right = plain(english)
        if mine == right { return .good }
        return right.count >= 4 && LearningTargets.distance(mine, right) <= (right.count >= 7 ? 2 : 1) ? .hard : .again
    }

    /// The card after one side of it was asked. Not being able to write a word doesn't mean that reading it was forgotten.
    static func reviewed(_ card: ReviewCard, facet: WordFacet, grade: ReviewGrade, right: Bool, now: Date = .now, factor: Double = 1) -> ReviewCard {
        let production = facet == .written || facet == .used
        var result = AdaptiveReviewEngine.reviewed(card, grade: production && grade == .again ? .hard : grade, now: now, factor: factor)
        if production, grade == .again {
            result.stabilityDays = max(0.5, card.stabilityDays * 0.7)
            result.repetitions = card.repetitions
            result.dueDate = now.addingTimeInterval(86_400)
            result.scheduledIntervalDays = 1
            result.intervalDays = 1
            if let last = result.recalls?.indices.last, result.recalls?[last].at == now { result.recalls?[last].right = false }
        }
        var facets = card.facets ?? [:], side = facets[facet.rawValue] ?? FacetResult()
        if right { side.right += 1 } else { side.wrong += 1 }
        side.last = now
        facets[facet.rawValue] = side
        result.facets = facets
        return result
    }
}

// MARK: - Does it stay?

/// What the learner's results prove, and nothing they don't: how much is still there after a week, a month and three months.
struct Proof: Equatable {
    struct Share: Equatable, Identifiable {
        let id: Int
        let right: Int
        let total: Int
        var percent: Int { total == 0 ? 0 : Int((Double(right) / Double(total) * 100).rounded()) }
        /// Fewer than this, and a percentage would only look exact.
        var isEnough: Bool { total >= 8 }
    }

    /// After 7, 30 and 90 days.
    let kept: [Share]
    /// Sentences the learner had never seen, on rules learned before.
    let fresh: Share
    let mistakesFound: Int
    let mistakesSolved: Int
    let hours: Int
    /// Words that can be recognised, and those that were also written or used.
    let recognised: Int
    let produced: Int
    /// The learner's own memory against the usual one, once there is enough to say. 1.2: forgets a fifth more slowly.
    var memory: Double?

    static func make(cards: [ReviewCard], progress: UserProgressSnapshot, mistakes: [LearningMistake], now: Date = .now) -> Proof {
        let recalls = cards.flatMap { $0.recalls ?? [] } + progress.knowledgeStates.values.flatMap { $0.recalls ?? [] }
        func share(_ id: Int, _ range: Range<Double>) -> Share {
            let list = recalls.filter { range.contains($0.days) }
            return Share(id: id, right: list.filter(\.right).count, total: list.count)
        }
        let checks = progress.practiceSessions.filter { $0.sourceID.hasPrefix(DelayedMastery.laterID("")) && now.timeIntervalSince($0.createdAt) < 90 * 86_400 }
        let history = LearningTargets.history(mistakes: mistakes, sessions: progress.practiceSessions)
        let grades = cards.map { KnowledgeGrade.of($0) }
        return Proof(kept: [share(7, 5..<15), share(30, 15..<60), share(90, 60..<4_000)],
                     fresh: Share(id: 0, right: checks.filter { $0.score >= DelayedMastery.passMark }.count, total: checks.count),
                     mistakesFound: history.found, mistakesSolved: history.solved,
                     hours: progress.activity.reduce(0) { $0 + max(0, $1.minutes) } / 60,
                     recognised: grades.filter { $0 >= .understood }.count, produced: grades.filter { $0 >= .alone }.count,
                     memory: cards.reduce(0) { $0 + ($1.recalls ?? []).filter { $0.expected != nil }.count } >= Forgetting.enough ? Forgetting.factor(cards.flatMap { $0.recalls ?? [] }) : nil)
    }
}

// MARK: - The level that is proved

/// The level somebody studies and the level they have shown are two different things.
struct ProvenLevel: Equatable {
    let level: CEFRLevel
    let date: Date
    /// Only the skills the test measured.
    let skills: [AdvancedSkillDomain: CEFRLevel]

    static func of(_ progress: UserProgressSnapshot) -> ProvenLevel? {
        guard let last = progress.placementHistory.last(where: { $0.confidence >= 0.4 }) else { return nil }
        func level(_ keys: String...) -> CEFRLevel? { keys.lazy.compactMap { last.skills[$0].flatMap(CEFRLevel.init(rawValue:)) }.first }
        var skills: [AdvancedSkillDomain: CEFRLevel] = [:]
        skills[.reading] = level("reading")
        skills[.listening] = level("listening")
        skills[.grammar] = level("grammar")
        skills[.vocabulary] = level("vocabulary")
        skills[.speaking] = level("speaking")
        skills[.writing] = level("writing")
        return ProvenLevel(level: last.level, date: last.date, skills: skills)
    }
}

/// Reading can be a level ahead of speaking. Each skill gets its practice at its own level; the lessons keep the learner's.
enum SkillLevels {
    static func map(_ progress: UserProgressSnapshot, level: CEFRLevel, now: Date = .now) -> [AdvancedSkillDomain: CEFRLevel] {
        guard level != .a0 else { return [:] }
        let all = CEFRLevel.allCases, here = AdaptivePlacementEngine.index(of: level)
        let proven = ProvenLevel.of(progress).flatMap { now.timeIntervalSince($0.date) < 180 * 86_400 ? $0.skills : nil } ?? [:]
        var result: [AdvancedSkillDomain: CEFRLevel] = [:]
        for skill in AdvancedSkillDomain.allCases {
            var index = min(here + 1, max(here - 1, proven[skill].map(AdaptivePlacementEngine.index(of:)) ?? here))
            // What was done since the test says more than the test.
            let recent = progress.practiceSessions.filter { $0.domain == skill && now.timeIntervalSince($0.createdAt) < 45 * 86_400 }.prefix(6)
            let average = Recency.average(recent.map { ($0.score, $0.createdAt) }, now: now) ?? 0
            let hard = recent.filter { AdaptivePlacementEngine.index(of: $0.level) >= index }.count
            if recent.count >= 5, average >= 0.88, hard >= 4 { index += 1 } else if recent.count >= 4, average <= 0.5 { index -= 1 }
            index = min(here + 1, max(1, max(here - 1, index)))
            if index != here { result[skill] = all[min(all.count - 1, index)] }
        }
        return result
    }
}
