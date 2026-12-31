import Foundation

/// The arithmetic behind the days: how likely something is known, how sure we are of it, how fast this learner forgets, and which set of
/// steps is worth the most in the time there is. Small models that can be read, tested and explained; none of them needs much data.

// MARK: - Knowing, as a probability

/// Bayesian knowledge tracing. A right answer can be a guess and a wrong one a slip, so no single result decides.
enum Belief {
    /// Before anything was seen.
    static let prior = 0.2
    /// Practice itself teaches.
    static let learn = 0.12
    /// Sentences are typed, so a lucky guess is rare; a slip of the hand is not.
    static let guess = 0.08, slip = 0.14
    /// A practice of several sentences says more than one sentence, and less than each of them would alone.
    static let weight = 3.0

    static func updated(_ belief: Double, score: Double) -> Double {
        let share = min(1, max(0, score)), known = pow(1 - slip, weight * share) * pow(slip, weight * (1 - share))
        let unknown = pow(guess, weight * share) * pow(1 - guess, weight * (1 - share))
        let after = belief * known / (belief * known + (1 - belief) * unknown)
        return min(0.995, max(0.005, after + (1 - after) * learn * share))
    }

    static func logit(_ p: Double) -> Double { log(p / (1 - p)) }
    static func chance(_ value: Double) -> Double { 1 / (1 + exp(-value)) }

    /// Of one state, from what is saved, or from its counts when an older version saved it.
    static func of(_ state: KnowledgeState) -> Double {
        if let belief = state.belief { return belief }
        var value = prior
        for _ in 0..<min(4, state.lapses) { value = updated(value, score: 0.3) }
        for _ in 0..<min(4, state.successes) { value = updated(value, score: 0.85) }
        return value
    }

    /// How much one more question about it would tell us: most when it could go either way.
    static func doubt(_ p: Double) -> Double { p <= 0 || p >= 1 ? 0 : -(p * log2(p) + (1 - p) * log2(1 - p)) }
}

// MARK: - Forgetting

/// The learner's own forgetting curve. The schedule expects R = 0.9^(t/S); what really came back says whether this person forgets faster or slower.
enum Forgetting {
    static let key = "memory.factor"
    /// Under this, the usual curve is the best guess.
    static let enough = 20

    static func retention(days: Double, stability: Double) -> Double { exp(log(0.9) * max(0, days) / max(0.15, stability)) }

    /// 1 is the usual memory; 1.3 forgets a third more slowly. Pulled towards 1 while there is little to go on.
    static func factor(_ recalls: [Recall]) -> Double {
        let known = recalls.filter { $0.expected != nil }
        guard known.count >= enough else { return 1 }
        // The factor under which these answers are most likely.
        func likelihood(_ m: Double) -> Double {
            known.reduce(0) { sum, recall in
                let p = min(0.995, max(0.005, pow(recall.expected ?? 0.9, 1 / m)))
                return sum + log(recall.right ? p : 1 - p)
            }
        }
        let best = stride(from: 0.4, through: 2.5, by: 0.05).max { likelihood($0) < likelihood($1) } ?? 1
        let trust = Double(known.count) / Double(known.count + 40)
        return min(1.6, max(0.6, exp(trust * log(best))))
    }

    static func current(_ defaults: UserDefaults = .standard) -> Double {
        let value = defaults.double(forKey: key)
        return value == 0 ? 1 : min(1.6, max(0.6, value))
    }

    static func save(_ value: Double, _ defaults: UserDefaults = .standard) { defaults.set(value, forKey: key) }
}

// MARK: - Recent results weigh more

enum Recency {
    static let halfLife = 10.0

    /// The average of scores in which one from ten days ago counts half as much as one from today.
    static func average(_ results: [(score: Double, date: Date)], now: Date) -> Double? {
        var sum = 0.0, total = 0.0
        for result in results {
            let weight = pow(0.5, max(0, now.timeIntervalSince(result.date) / 86_400) / halfLife)
            sum += result.score * weight
            total += weight
        }
        return total > 0 ? sum / total : nil
    }
}

// MARK: - The most useful set that fits

/// Chooses the steps that are worth the most together inside a number of minutes, instead of taking the best one and whatever still fits after it.
enum Budget {
    struct Option { let index: Int; let minutes: Int; let value: Double; let group: String }

    /// At most `limit` options and one of each group. Exact: every combination is weighed, through a table of minutes.
    static func best(_ options: [Option], minutes: Int, limit: Int) -> [Int] {
        guard minutes > 0, limit > 0 else { return [] }
        var groups: [String] = []
        for option in options where !groups.contains(option.group) { groups.append(option.group) }
        // table[count][minutes]: the best value and what it is made of.
        var table = Array(repeating: Array(repeating: (value: 0.0, picks: [Int]()), count: minutes + 1), count: limit + 1)
        for group in groups {
            let own = options.filter { $0.group == group && $0.minutes <= minutes && $0.value > 0 }
            for count in stride(from: limit, through: 1, by: -1) {
                for room in stride(from: minutes, through: 1, by: -1) {
                    for option in own where option.minutes <= room {
                        let before = table[count - 1][room - option.minutes], value = before.value + option.value
                        if value > table[count][room].value + 1e-9 { table[count][room] = (value, before.picks + [option.index]) }
                    }
                }
            }
        }
        return table.map { $0[minutes] }.max { $0.value < $1.value }?.picks ?? []
    }
}
