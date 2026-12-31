import Foundation

/// Computer-adaptive placement test based on item response theory.
///
/// * Ability lives on the level scale (A0 = 0 … C1 = 5) and is estimated after
///   every answer as the mean of the posterior over a fine grid (EAP), starting
///   from a prior centred on the learner's own starting level.
/// * Items follow a three-parameter logistic model: four choices give a 25 %
///   guessing floor, and "I don't know" is scored as a wrong answer without
///   that guessing floor, so honesty is never punished more than a wrong guess.
/// * The next item is the one with the most information at the current
///   estimate, chosen at random among the top few (so retakes differ) and
///   balanced so every skill is measured.
/// * The test stops when the estimate is precise enough, or at the maximum.
struct AdaptivePlacementEngine {
    private(set) var responses: [PlacementResponse] = []
    private(set) var ability: Double
    private(set) var standardError: Double
    private let questions: [PlacementQuestion]
    private var usedQuestionIDs: Set<String> = []
    private var skillCounts: [LanguageSkill: Int] = [:]
    private var answered: [(question: PlacementQuestion, correct: Bool, dontKnow: Bool)] = []
    private var rng: PlacementRandom
    private let priorMean: Double
    let startingLevel: CEFRLevel
    /// Questions of the last tests. Asked again only when nothing else measures as well: a remembered answer is not a higher level.
    private let seen: Set<String>

    static let guessing = 0.25
    static let scale = 1.7
    private static let grid: [Double] = stride(from: -1.0, through: 6.0, by: 0.05).map { $0 }
    private static let priorSD = 1.25

    init(questions: [PlacementQuestion], startingLevel: CEFRLevel = .a1, seed: UInt64? = nil, seen: Set<String> = []) {
        self.seen = seen
        self.questions = questions
        self.startingLevel = startingLevel
        self.priorMean = Double(Self.index(of: startingLevel))
        self.ability = priorMean
        self.standardError = Self.priorSD
        self.rng = PlacementRandom(seed: seed ?? UInt64.random(in: 1...UInt64.max))
    }

    var minimumQuestions: Int { 12 }
    var maximumQuestions: Int { 25 }
    /// Precision at which the test can stop: about a third of a level.
    var targetStandardError: Double { 0.36 }

    /// 0…1, for the progress bar: how close the test is to finishing.
    var progress: Double {
        let byCount = Double(responses.count) / Double(maximumQuestions)
        let byPrecision = responses.count >= minimumQuestions
            ? (Self.priorSD - standardError) / (Self.priorSD - targetStandardError)
            : 0
        return min(1, max(byCount, min(0.95, byPrecision)))
    }

    // MARK: - Choosing the next item

    mutating func nextQuestion() -> PlacementQuestion? {
        guard responses.count < maximumQuestions else { return nil }
        let available = questions.filter { !usedQuestionIDs.contains($0.id) }
        guard !available.isEmpty else { return nil }

        // Skill balance: only skills that are not ahead of the least measured one.
        let present = Set(available.map(\.skill))
        let lowest = LanguageSkill.allCases.filter { present.contains($0) }.map { skillCounts[$0, default: 0] }.min() ?? 0
        let balanced = available.filter { skillCounts[$0.skill, default: 0] <= lowest }
        let all = balanced.isEmpty ? available : balanced, fresh = all.filter { !seen.contains($0.id) }
        // Near the learner's level there must still be a choice.
        let near = fresh.filter { abs($0.difficulty - ability) < 1.2 }.count
        let pool = near >= 4 ? fresh : all

        // Most informative items at the current estimate; pick one of the best few.
        let ranked = pool.map { ($0, Self.information($0, at: ability)) }.sorted { $0.1 > $1.1 }
        let top = Array(ranked.prefix(responses.count < 3 ? 6 : 4))
        let selected = top[Int(rng.next() % UInt64(top.count))].0
        usedQuestionIDs.insert(selected.id)
        return selected
    }

    // MARK: - Answers

    mutating func submit(question: PlacementQuestion, selectedAnswer: String, at date: Date = .now) {
        record(question, selectedAnswer: selectedAnswer, correct: selectedAnswer == question.answer, dontKnow: false, at: date)
    }

    mutating func submitDontKnow(question: PlacementQuestion, at date: Date = .now) {
        record(question, selectedAnswer: "", correct: false, dontKnow: true, at: date)
    }

    private mutating func record(_ question: PlacementQuestion, selectedAnswer: String, correct: Bool, dontKnow: Bool, at date: Date) {
        usedQuestionIDs.insert(question.id)
        skillCounts[question.skill, default: 0] += 1
        answered.append((question, correct, dontKnow))
        var response = PlacementResponse(
            questionID: question.id, level: question.level, skill: question.skill,
            selectedAnswer: selectedAnswer, wasCorrect: correct, answeredAt: date)
        response.dontKnow = dontKnow ? true : nil
        responses.append(response)
        let estimate = Self.estimate(answered, priorMean: priorMean, priorSD: Self.priorSD)
        ability = estimate.mean
        standardError = estimate.sd
    }

    var shouldFinish: Bool {
        guard responses.count >= minimumQuestions else { return false }
        if responses.count >= maximumQuestions { return true }
        let covered = LanguageSkill.allCases.allSatisfy { skillCounts[$0, default: 0] >= 2 }
        return covered && standardError <= targetStandardError
    }

    // MARK: - Result

    func result(at date: Date = .now, startedAt: Date? = nil) -> PlacementResult {
        let recommended = Self.level(forAbility: ability)
        let skills = LanguageSkill.allCases.map { skill -> PlacementSkillResult in
            let mine = answered.filter { $0.question.skill == skill }
            let correct = mine.filter(\.correct).count
            var row = PlacementSkillResult(
                skill: skill,
                score: mine.isEmpty ? 0 : Double(correct) / Double(mine.count),
                answered: mine.count)
            if mine.count >= 2 {
                // Each skill on its own, gently pulled towards the overall estimate.
                let own = Self.estimate(mine, priorMean: ability, priorSD: 0.9)
                row.level = Self.level(forAbility: own.mean)
            }
            return row
        }
        var result = PlacementResult(
            recommendedLevel: recommended,
            ability: ability,
            confidence: Self.confidence(of: answered, priorMean: priorMean, level: recommended),
            responses: responses,
            skills: skills,
            completedAt: date)
        result.standardError = standardError
        result.startedAt = startedAt
        result.startingLevel = startingLevel
        return result
    }

    // MARK: - Model

    static func probability(_ question: PlacementQuestion, at theta: Double, guessing: Double = AdaptivePlacementEngine.guessing) -> Double {
        let logistic = 1 / (1 + exp(-scale * question.discrimination * (theta - question.difficulty)))
        return guessing + (1 - guessing) * logistic
    }

    static func information(_ question: PlacementQuestion, at theta: Double) -> Double {
        let p = probability(question, at: theta)
        let c = guessing
        let a = scale * question.discrimination
        return a * a * pow((p - c) / (1 - c), 2) * (1 - p) / max(p, 1e-9)
    }

    private static func posterior(_ answers: [(question: PlacementQuestion, correct: Bool, dontKnow: Bool)],
                                  priorMean: Double, priorSD: Double) -> [Double] {
        var weights = grid.map { theta -> Double in
            let z = (theta - priorMean) / priorSD
            return -0.5 * z * z
        }
        for answer in answers {
            for (index, theta) in grid.enumerated() {
                // "I don't know" carries no guessing floor.
                let p = probability(answer.question, at: theta, guessing: answer.dontKnow ? 0 : guessing)
                weights[index] += log(max(1e-12, answer.correct ? p : 1 - p))
            }
        }
        let peak = weights.max() ?? 0
        let raw = weights.map { exp($0 - peak) }
        let total = raw.reduce(0, +)
        return raw.map { $0 / total }
    }

    private static func estimate(_ answers: [(question: PlacementQuestion, correct: Bool, dontKnow: Bool)],
                                 priorMean: Double, priorSD: Double) -> (mean: Double, sd: Double) {
        let weights = posterior(answers, priorMean: priorMean, priorSD: priorSD)
        let mean = zip(grid, weights).reduce(0) { $0 + $1.0 * $1.1 }
        let variance = zip(grid, weights).reduce(0) { $0 + pow($1.0 - mean, 2) * $1.1 }
        return (min(5, max(0, mean)), sqrt(variance))
    }

    /// The probability that the learner's true ability falls in the recommended level's band.
    private static func confidence(of answers: [(question: PlacementQuestion, correct: Bool, dontKnow: Bool)],
                                   priorMean: Double, level: CEFRLevel) -> Double {
        let weights = posterior(answers, priorMean: priorMean, priorSD: priorSD)
        let center = Double(index(of: level))
        let low = level == .a0 ? -Double.infinity : center - 0.5
        let high = level == .c1 ? Double.infinity : center + 0.5
        let mass = zip(grid, weights).filter { $0.0 >= low && $0.0 < high }.reduce(0) { $0 + $1.1 }
        return min(0.99, max(0.05, mass))
    }

    static func index(of level: CEFRLevel) -> Int {
        CEFRLevel.allCases.firstIndex(of: level) ?? 0
    }

    static func level(forAbility ability: Double) -> CEFRLevel {
        let rounded = Int(ability.rounded())
        return CEFRLevel.allCases[min(CEFRLevel.allCases.count - 1, max(0, rounded))]
    }
}

/// Small seeded generator so a test run can be reproduced in tests.
struct PlacementRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Which questions the learner has already been asked in level tests, the newest last.
enum PlacementSeen {
    static let key = "placement.seen", most = 120

    static func all(_ defaults: UserDefaults = .standard) -> Set<String> { Set(defaults.stringArray(forKey: key) ?? []) }

    static func add(_ ids: [String], _ defaults: UserDefaults = .standard) {
        let old = (defaults.stringArray(forKey: key) ?? []).filter { !ids.contains($0) }
        defaults.set(Array((old + ids).suffix(most)), forKey: key)
    }
}
