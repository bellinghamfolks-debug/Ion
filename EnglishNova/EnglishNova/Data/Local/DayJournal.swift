import Foundation

/// One short record a day of what the plan decided, why, and what came of it. With the learner's agreement to personalisation it goes to the
/// server, where it says which rules help and which only stand in the way. Ids and numbers: no answers, no speech, no name.
enum DayJournal {
    struct Step: Codable, Equatable {
        enum State: String, Codable { case open, done, skipped, changed }
        let key: String
        var skill: String?
        var reason: String?
        var rule: String?
        var minutes: Int?
        var took: Double?
        let state: State
        var score: Double?
        /// The learner asked for it after the day was over.
        var added: Bool?
    }

    struct Record: Codable, Equatable {
        let version: String
        let level: String
        let kind: String
        let goal: Int
        /// Minutes of study that day, inside the plan and outside it.
        let studied: Int
        var eased: Bool?
        var feedback: String?
        var asked: Bool?
        var facts: DayFacts?
        let steps: [Step]
        var passedOver: [String]?
        /// How likely each rule in question is to be known, at the end of the day.
        let beliefs: [String: Double]
        /// Right answers and all answers on what came back after about 7, 30 and 90 days.
        let kept: [[Int]]
    }

    private static let key = "day.journal", sentKey = "day.journal.sent"
    /// Days that wait for the internet. The server takes thirty-one at once.
    private static let most = 31

    static func make(_ plan: DayPlan, progress: UserProgressSnapshot, cards: [ReviewCard], minutes: Int, version: String, now: Date = .now) -> Record {
        let today = progress.practiceSessions.filter { DayPlanStore.dayKey($0.createdAt) == plan.day }
        func score(_ step: DayStep) -> Double? {
            let value = step.item.kind == .lesson ? progress.lessons[step.item.id].flatMap { $0.completedAt == nil ? nil : $0.bestScore } : today.first { $0.sourceID == step.item.resultID }?.score
            return value.map { ($0 * 100).rounded() / 100 }
        }
        let steps = plan.steps.map { step -> Step in
            let state: Step.State = plan.done.contains(step.id) ? .done : (plan.skipped.contains(step.id) ? .skipped : .open)
            return Step(key: step.id, skill: step.item.skill.rawValue, reason: step.reason.kind.rawValue, rule: step.rule, minutes: step.item.minutes, took: plan.took?[step.id],
                        state: state, score: state == .done ? score(step) : nil, added: plan.added?.contains(step.id) == true ? true : nil)
        }
        let present = Set(plan.steps.map(\.id)), changed = plan.rejected.subtracting(present).sorted().map { Step(key: $0, state: .changed) }
        let rules = Set((plan.facts?.targets ?? []).compactMap(TargetTopic.init(rawValue:)).flatMap(\.grammar)).union(plan.steps.filter { [.probe, .check, .grammar].contains($0.item.kind) }.map(\.item.id))
        let beliefs = rules.filter { $0.hasPrefix("g-") }.sorted().prefix(12).map { ($0, (Belief.ofRule($0, in: progress.knowledgeStates, now: now) * 100).rounded() / 100) }
        return Record(version: version, level: plan.level, kind: plan.kind.rawValue, goal: plan.goal, studied: minutes, eased: plan.eased, feedback: plan.feedback?.rawValue, asked: plan.asked ? true : nil,
                      facts: plan.facts, steps: steps + changed, passedOver: plan.passedOver, beliefs: Dictionary(uniqueKeysWithValues: beliefs),
                      kept: Proof.make(cards: cards, progress: progress, mistakes: [], now: now).kept.map { [$0.right, $0.total] })
    }

    static func write(_ plan: DayPlan, progress: UserProgressSnapshot, cards: [ReviewCard], minutes: Int, defaults: UserDefaults = .standard) {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = "\(info["CFBundleShortVersionString"] as? String ?? "?") (\(info["CFBundleVersion"] as? String ?? "?"))"
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(make(plan, progress: progress, cards: cards, minutes: minutes, version: version)) else { return }
        var days = all(defaults)
        days[plan.day] = String(decoding: data, as: UTF8.self)
        for old in days.keys.sorted().dropLast(most) { days[old] = nil }
        defaults.set(days, forKey: key)
    }

    static func all(_ defaults: UserDefaults = .standard) -> [String: String] { (defaults.dictionary(forKey: key) as? [String: String]) ?? [:] }

    /// Days the server doesn't have, or has in an older form.
    static func waiting(_ defaults: UserDefaults = .standard) -> [String: String] {
        let sent = (defaults.dictionary(forKey: sentKey) as? [String: String]) ?? [:]
        return all(defaults).filter { sent[$0.key] != stamp($0.value) }
    }

    static func sent(_ days: [String: String], _ defaults: UserDefaults = .standard) {
        var sent = (defaults.dictionary(forKey: sentKey) as? [String: String]) ?? [:]
        for (day, text) in days { sent[day] = stamp(text) }
        let kept = Set(all(defaults).keys)
        defaults.set(sent.filter { kept.contains($0.key) }, forKey: sentKey)
    }

    static func forget(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: sentKey)
    }

    private static func stamp(_ text: String) -> String { String(ExerciseSynthesizer.stableSeed(text), radix: 36) }
}
