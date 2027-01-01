import Foundation

/// Every rule that may decide what is in a day. This is the only list of them.
///
/// The planner grew one condition at a time, and conditions that never met each other on paper met in people's days: finished lessons, always
/// first in one line, kept every other check out for a year, and nothing failed. So a rule can no longer act from inside an `if`. It is named
/// here, with one kind of power and one owner, and it goes through one judge:
///
/// * `claim`: asks for a place in the day. `Judge` alone gives places, by urgency plus the days it has already waited, so nobody waits for ever.
/// * `order`: moves candidates up or down in the library. The criteria are read in the order in which they stand here.
/// * `size`: changes how long a day or a part of it is.
///
/// `DayRuleTests` switches each rule off and fails when nothing changes (a dead rule) or when a rule waits too long (a rule that another one
/// blocks). It also holds the number of rules: a new one has to take the place of an old one, or argue for the limit to move.
enum DayRule: String, Codable, CaseIterable {
    // Places in the day, the most urgent first.
    case milestone, halfLesson, root, lesson, target, openMistakes, made, secondCheck, lessonReview, recheck, unitTest, breadth, surprise
    // The order of the library.
    case coachPick, goalContent, targetContent, level, variety, weary, balance, rotation, continuing, ownWords
    // The size of things.
    case weakest, best

    enum Power: String { case claim, order, size }
    enum Engine: String { case journey, memory, diagnosis, coach, planning, motivation }

    static let limit = 25

    var power: Power {
        switch self {
        case .milestone, .halfLesson, .root, .lesson, .target, .openMistakes, .made, .secondCheck, .lessonReview, .recheck, .unitTest, .breadth, .surprise: return .claim
        case .coachPick, .goalContent, .targetContent, .level, .variety, .weary, .balance, .rotation, .continuing, .ownWords: return .order
        case .weakest, .best: return .size
        }
    }

    var owner: Engine {
        switch self {
        case .milestone, .halfLesson, .lesson, .unitTest, .level: return .journey
        case .secondCheck, .lessonReview, .recheck, .surprise, .ownWords: return .memory
        case .root, .target, .openMistakes, .targetContent: return .diagnosis
        case .made, .coachPick: return .coach
        case .goalContent, .weakest, .best, .balance, .rotation, .continuing: return .planning
        case .breadth, .variety, .weary: return .motivation
        }
    }

    /// For claims: how urgent it is on its first day, and how much more on each day it had to wait.
    var urgency: (first: Int, perDay: Int) {
        switch self {
        case .milestone: return (200, 0)
        // Nobody leaves a lesson in the middle for something new.
        case .halfLesson: return (150, 0)
        case .root: return (75, 10)
        case .lesson: return (66, 45)
        // On a ten-minute day all of these want the one main place. At this pace a beginner has a lesson on about seven days in ten, a learner
        // with everything waiting at once on every other day, and nobody waits longer than about three weeks.
        case .target: return (54, 2)
        case .openMistakes, .made, .secondCheck: return (48, 2)
        case .lessonReview, .recheck, .unitTest: return (40, 2)
        case .breadth: return (36, 5)
        case .surprise: return (30, 5)
        default: return (0, 0)
        }
    }
}

/// Something a rule wants in today's plan.
struct DayClaim {
    let rule: DayRule
    let step: DayStep
    /// Parts of the day it may stand in.
    let places: Set<PlanRules.Role>
    /// It takes the lesson's place, and there is no other step beside it.
    var isWhole = false
}

/// Gives the places. It is the only code that compares one rule with another.
struct Judge {
    private(set) var claims: [DayClaim]
    private(set) var placed: Set<DayRule> = []
    private let asked: Set<DayRule>
    private let waited: [DayRule: Int]

    init(_ claims: [DayClaim], waited: [DayRule: Int], off: Set<DayRule> = []) {
        self.claims = claims.filter { !off.contains($0.rule) }
        self.waited = waited
        asked = Set(self.claims.map(\.rule))
    }

    /// A rule that already has its place lets the others go first.
    func weight(_ rule: DayRule) -> Int { rule.urgency.first + rule.urgency.perDay * min(30, waited[rule] ?? 0) - (placed.contains(rule) ? 1_000 : 0) }

    /// The strongest claim that fits this part of the day, or nil. The order of `DayRule` decides a tie, never the order in the code.
    mutating func next(for role: PlanRules.Role, where fits: (DayClaim) -> Bool = { _ in true }) -> DayClaim? {
        let open = claims.indices.filter { claims[$0].places.contains(role) && fits(claims[$0]) }
        let order = DayRule.allCases
        guard let best = open.max(by: { a, b in
            let x = weight(claims[a].rule), y = weight(claims[b].rule)
            return x != y ? x < y : (order.firstIndex(of: claims[a].rule) ?? 0, a) > (order.firstIndex(of: claims[b].rule) ?? 0, b)
        }) else { return nil }
        placed.insert(claims[best].rule)
        return claims.remove(at: best)
    }

    /// Beside the parts of the day, where nothing competes with it.
    mutating func take(_ rule: DayRule) -> DayClaim? {
        guard let index = claims.firstIndex(where: { $0.rule == rule }) else { return nil }
        placed.insert(rule)
        return claims.remove(at: index)
    }

    /// What it wanted has happened through another rule.
    mutating func satisfy(_ rule: DayRule) { if asked.contains(rule) { placed.insert(rule) } }

    mutating func withdraw(_ rules: Set<DayRule>) { claims.removeAll { rules.contains($0.rule) } }

    /// Rules that wanted a place today and got none. They are stronger tomorrow.
    var passedOver: [DayRule] { DayRule.allCases.filter { asked.contains($0) && !placed.contains($0) } }
}
