import XCTest

@testable import EnglishNova

final class AdaptivePlacementEngineTests: XCTestCase {
    private let bank = PlacementQuestionBank.all

    func testBankIsLargeBalancedAndWellFormed() {
        XCTAssertGreaterThanOrEqual(bank.count, 390)
        XCTAssertEqual(Set(bank.map(\.id)).count, bank.count)
        for level in CEFRLevel.allCases {
            let items = bank.filter { $0.level == level }
            XCTAssertGreaterThanOrEqual(items.count, 60, "\(level)")
            for skill in LanguageSkill.allCases {
                XCTAssertGreaterThanOrEqual(items.filter { $0.skill == skill }.count, 10, "\(level) \(skill)")
            }
        }
        for item in bank {
            XCTAssertEqual(item.choices.count, 4, item.id)
            XCTAssertEqual(Set(item.choices).count, 4, item.id)
            XCTAssertTrue(item.choices.contains(item.answer), item.id)
            if item.skill == .listening { XCTAssertNotNil(item.speechText, item.id) }
        }
    }

    func testCorrectAnswerRaisesAbility() {
        var engine = AdaptivePlacementEngine(questions: bank, startingLevel: .a1, seed: 1)
        let question = bank.first { $0.level == .b1 }!
        let before = engine.ability
        engine.submit(question: question, selectedAnswer: question.answer)
        XCTAssertGreaterThan(engine.ability, before)
    }

    func testIncorrectAnswerLowersAbility() {
        var engine = AdaptivePlacementEngine(questions: bank, startingLevel: .b2, seed: 1)
        let question = bank.first { $0.level == .a2 }!
        let before = engine.ability
        engine.submit(question: question, selectedAnswer: "إجابة غير صحيحة")
        XCTAssertLessThan(engine.ability, before)
    }

    func testDontKnowLowersAbilityAtLeastAsMuchAsAWrongGuess() {
        let question = bank.first { $0.level == .b1 }!
        var guessed = AdaptivePlacementEngine(questions: bank, startingLevel: .b1, seed: 1)
        guessed.submit(question: question, selectedAnswer: "wrong")
        var honest = AdaptivePlacementEngine(questions: bank, startingLevel: .b1, seed: 1)
        honest.submitDontKnow(question: question)
        XCTAssertLessThanOrEqual(honest.ability, guessed.ability + 1e-9)
        XCTAssertEqual(honest.result().dontKnowCount, 1)
        XCTAssertFalse(honest.responses[0].wasCorrect)
    }

    func testEveryAnswerRightReachesTheTopAndAllSkillsAreMeasured() {
        var engine = AdaptivePlacementEngine(questions: bank, startingLevel: .a1, seed: 3)
        while !engine.shouldFinish, let question = engine.nextQuestion() {
            engine.submit(question: question, selectedAnswer: question.answer)
        }
        let result = engine.result()
        XCTAssertGreaterThanOrEqual(AdaptivePlacementEngine.index(of: result.recommendedLevel), 4)
        XCTAssertTrue(LanguageSkill.allCases.allSatisfy { skill in result.skills.first { $0.skill == skill }!.answered >= 2 })
        XCTAssertLessThanOrEqual(result.responses.count, engine.maximumQuestions)
    }

    func testEveryAnswerWrongPlacesAtTheBottom() {
        var engine = AdaptivePlacementEngine(questions: bank, startingLevel: .b1, seed: 4)
        while !engine.shouldFinish, let question = engine.nextQuestion() {
            engine.submitDontKnow(question: question)
        }
        XCTAssertEqual(engine.result().recommendedLevel, .a0)
    }

    /// Simulated learners: the estimate should land within one level of the truth.
    func testSimulatedLearnersArePlacedAccurately() {
        var generator = PlacementRandom(seed: 99)
        func random() -> Double { Double(generator.next() % 1_000_000) / 1_000_000 }
        var within = 0, total = 0
        for trueAbility in [0.0, 1.0, 2.0, 3.0, 4.0, 5.0] {
            for run in 0..<6 {
                var engine = AdaptivePlacementEngine(questions: bank, startingLevel: .a1, seed: UInt64(run + 10))
                while !engine.shouldFinish, let question = engine.nextQuestion() {
                    let knows = 1 / (1 + exp(-1.7 * question.discrimination * (trueAbility - question.difficulty)))
                    if random() < knows {
                        engine.submit(question: question, selectedAnswer: question.answer)
                    } else if random() < 0.25 {
                        engine.submit(question: question, selectedAnswer: question.answer)
                    } else {
                        engine.submitDontKnow(question: question)
                    }
                }
                total += 1
                if abs(engine.ability - trueAbility) <= 1 { within += 1 }
            }
        }
        XCTAssertGreaterThanOrEqual(Double(within) / Double(total), 0.9)
    }

    func testResultAlwaysContainsAllSkillRowsAndARealConfidence() {
        var engine = AdaptivePlacementEngine(questions: bank, seed: 5)
        for _ in 0..<12 {
            guard let question = engine.nextQuestion() else { break }
            engine.submit(question: question, selectedAnswer: question.answer)
        }
        let result = engine.result()
        XCTAssertEqual(result.skills.count, LanguageSkill.allCases.count)
        XCTAssertGreaterThan(result.confidence, 0.05)
        XCTAssertLessThanOrEqual(result.confidence, 0.99)
        XCTAssertNotNil(result.standardError)
    }

    func testRetakesDoNotRepeatTheSameTest() {
        func firstTen(seed: UInt64) -> [String] {
            var engine = AdaptivePlacementEngine(questions: bank, startingLevel: .a2, seed: seed)
            var ids: [String] = []
            for _ in 0..<10 {
                guard let question = engine.nextQuestion() else { break }
                ids.append(question.id)
                engine.submit(question: question, selectedAnswer: question.answer)
            }
            return ids
        }
        XCTAssertNotEqual(firstTen(seed: 1), firstTen(seed: 2))
    }

    func testOldSavedResultsStillDecode() throws {
        let json = #"{"recommendedLevel":"A2","ability":2,"confidence":0.7,"responses":[{"questionID":"x","level":"A2","skill":"grammar","selectedAnswer":"a","wasCorrect":true,"answeredAt":0}],"skills":[{"skill":"grammar","score":1,"answered":1}],"completedAt":0}"#
        let result = try JSONDecoder().decode(PlacementResult.self, from: Data(json.utf8))
        XCTAssertEqual(result.recommendedLevel, .a2)
        XCTAssertNil(result.speaking)
        XCTAssertEqual(result.dontKnowCount, 0)
    }
}
