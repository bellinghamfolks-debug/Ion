import Foundation

/// Which rules stand on which. A mistake in the passive is often a past participle that was never learned, and more practice of the
/// passive doesn't mend that.
enum RuleMap {
    static let base: [String: [String]] = [
        "g-a1-02": ["g-a1-01"], "g-a1-03": ["g-a1-02"], "g-a1-04": ["g-a1-03"], "g-a1-05": ["g-a1-01"], "g-a1-06": ["g-a1-05"], "g-a1-07": ["g-a1-01", "g-a1-03"],
        "g-a1-09": ["g-a1-01"], "g-a1-11": ["g-a1-08"],
        "g-a2-01": ["g-a1-01"], "g-a2-02": ["g-a1-05"], "g-a2-03": ["g-a2-02"], "g-a2-04": ["g-a1-06", "g-a2-03"], "g-a2-05": ["g-a1-09"], "g-a2-06": ["g-a2-05"],
        "g-a2-07": ["g-a1-03"], "g-a2-08": ["g-a2-07"], "g-a2-10": ["g-a2-09"], "g-a2-13": ["g-a1-05"], "g-a2-14": ["g-a1-10"],
        "g-b1-01": ["g-a2-03"], "g-b1-02": ["g-b1-01"], "g-b1-03": ["g-b1-01"], "g-b1-04": ["g-a1-09", "g-a2-03"], "g-b1-05": ["g-a2-03"], "g-b1-06": ["g-a2-06", "g-a1-05"],
        "g-b1-07": ["g-b1-06", "g-a2-03"], "g-b1-08": ["g-a2-01", "g-b1-01"], "g-b1-09": ["g-a1-11"], "g-b1-10": ["g-a1-09"], "g-b1-11": ["g-a1-06", "g-a2-04"],
        "g-b1-12": ["g-a2-03", "g-a2-06"], "g-b1-13": ["g-b1-12", "g-b1-11"], "g-b1-14": ["g-a2-09"],
        "g-b2-01": ["g-b1-01"], "g-b2-02": ["g-b1-07", "g-b2-01"], "g-b2-03": ["g-a2-14"], "g-b2-04": ["g-b2-03", "g-b1-01"], "g-b2-05": ["g-b1-08"], "g-b2-06": ["g-b2-05"],
        "g-b2-07": ["g-b1-07", "g-b2-01"], "g-b2-08": ["g-b1-09"], "g-b2-10": ["g-a2-06", "g-b1-01"], "g-b2-11": ["g-b1-10", "g-b1-08"], "g-b2-12": ["g-b1-10", "g-b1-12"],
        "g-c1-01": ["g-b2-01", "g-b1-11"], "g-c1-02": ["g-b1-09"], "g-c1-03": ["g-b2-03"], "g-c1-05": ["g-b2-12"], "g-c1-06": ["g-a2-04"], "g-c1-07": ["g-b2-02"]
    ]

    /// Everything a rule stands on, the deepest first.
    static func under(_ rule: String) -> [String] {
        var depth: [String: Int] = [:]
        func walk(_ id: String, _ level: Int) {
            for next in base[id] ?? [] where (depth[next] ?? -1) < level && level < 12 {
                depth[next] = level
                walk(next, level + 1)
            }
        }
        walk(rule, 0)
        return depth.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
    }
}

/// Finds what is really missing under a mistake that keeps coming back, and makes sure of it before treating it.
enum Diagnosis {
    enum Next: Equatable {
        /// Four sentences that say whether the rule below is standing.
        case probe(String)
        /// It isn't: it is taught again before anything that needs it.
        case relearn(String)
    }

    static let probeDays = 45.0
    static func probeID(_ rule: String) -> String { "probe:" + rule }

    /// `rules`: what the learner keeps missing, the most important first.
    static func next(for rules: [String], in states: [String: KnowledgeState], now: Date = .now) -> Next? {
        var seen = Set<String>()
        for rule in rules {
            for below in RuleMap.under(rule) where seen.insert(below).inserted {
                let id = LibraryBookmarks.knowledgeID(below), probe = states[probeID(below)]
                if let probe, let last = probe.lastReviewedAt, now.timeIntervalSince(last) < probeDays * 86_400 {
                    if (probe.failures ?? 0) == 0 { continue }
                    // Studied again since then: its own checks look after it from here.
                    if let studied = states[id]?.lastReviewedAt, studied > last { continue }
                    return .relearn(below)
                }
                switch DelayedMastery.stage(id, in: states, now: now) {
                case .mastered, .recheck: continue
                case .learning: return .relearn(below)
                case .new, .waiting, .due: return .probe(below)
                }
            }
        }
        return nil
    }

    static func item(_ rule: GrammarLesson, probe: Bool) -> StudyItem {
        StudyItem(id: rule.id, kind: probe ? .probe : .grammar, skill: .grammar, level: rule.level, title: rule.title, titleAr: rule.titleAr, minutes: probe ? 4 : 15)
    }

    /// Rules to look under: the learner's targets, then rules whose checks keep failing.
    static func suspects(targets: [LearningTarget], states: [String: KnowledgeState], level: CEFRLevel) -> [String] {
        let failing = RuleMap.base.keys.sorted().filter { rule in
            guard let later = states[DelayedMastery.laterID(LibraryBookmarks.knowledgeID(rule))] else { return false }
            // Wrong twice in a row, or right one time and wrong the next.
            return (later.failures ?? 0) >= 2 || Fragile.isFragile(later)
        }
        // The rule as the learner meets it now, not the one two levels ahead.
        return targets.compactMap { target in
            target.topic.grammar.last { $0.dropFirst(2).prefix(2).uppercased() <= level.rawValue } ?? target.topic.grammar.first
        } + failing
    }
}
