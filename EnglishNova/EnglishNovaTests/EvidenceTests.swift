import XCTest
@testable import EnglishNova

/// One door for everything that is held against a learner. If a screen can get past it, this fails.
final class EvidenceTests: XCTestCase {
    private func mistake(_ said: String, _ right: String, category: String = "القواعد", basis: LearningMistake.Basis? = nil, prompt: String = UUID().uuidString) -> LearningMistake {
        LearningMistake(id: UUID().uuidString, category: category, source: "s", prompt: prompt, learnerAnswer: said, correction: right, explanationAr: "", createdAt: .now,
                        reviewCount: 0, resolved: false, basis: basis)
    }

    private func report(_ target: String, _ heard: String) -> PronunciationReport {
        PronunciationAnalyzer.analyze(target: target, recognized: heard, accent: .american, duration: 3, segments: [])
    }

    func testWhatAMachineMisheardIsNotHeldAgainstAnybody() {
        for (said, right) in [("sarah", "sara"), ("romar", "omar"), ("لم تُلتقط", "three"), ("", "three"), ("tree", "three")] {
            XCTAssertNil(Evidence.checked(mistake(said, right, category: "النطق"), reports: []), right)
        }
        XCTAssertNil(Evidence.checked(mistake("hi I am rumor", "Hi, I am Omar.", basis: .heard), reports: []))
        XCTAssertNil(Evidence.checked(mistake("i like tea", "I like tea.", basis: .heard), reports: []))
        let often = [report("I have three cats.", "I have tree cats"), report("Three of us went.", "tree of us went")]
        XCTAssertEqual(Evidence.checked(mistake("tree", "three", category: "النطق"), reports: often)?.basis, .heard, "again and again is a habit")
        XCTAssertNotNil(Evidence.checked(mistake("she go home", "She goes home.", basis: .heard), reports: []), "a whole sentence can be practised again")
    }

    func testWhatWasTypedIsKept() {
        for (said, right) in [("she is Sara", "this is Sara"), ("He live in London", "He lives in London"), ("where are you", "Where are you?"), ("دون إجابة", "B")] {
            XCTAssertNotNil(Evidence.checked(mistake(said, right), reports: []), right)
        }
        XCTAssertNil(Evidence.checked(mistake("the same", "the same"), reports: []))
    }

    func testOldFalseMistakesAreBehindTheLearner() {
        var memory = LearnerMemorySnapshot()
        memory.mistakes = [mistake("sarah", "sara", category: "النطق"), mistake("he go", "he goes"), mistake("my own words", "A model answer.", basis: .model)]
        XCTAssertEqual(Evidence.cleaned(memory).mistakes.map(\.resolved), [true, false, false])
        XCTAssertEqual(Evidence.ofLanguage(memory.mistakes).count, 2)
    }

    func testAModelAnswerAndAMisheardSentenceMakeNoTarget() {
        XCTAssertNil(LearningTargets.topic(of: mistake("She go to school", "She goes to school", basis: .heard)))
        XCTAssertNil(LearningTargets.topic(of: mistake("She go to school", "She goes to school", basis: .model)))
        XCTAssertEqual(LearningTargets.topic(of: mistake("She go to school", "She goes to school")), .thirdPerson)
    }

    func testAScoreNobodyMeasuredMovesNoLevel() {
        func session(_ score: Double, measured: Bool?) -> PracticeSessionRecord {
            PracticeSessionRecord(id: UUID().uuidString, domain: .speaking, sourceID: "x", titleAr: "", level: .a1, score: score, minutes: 2, createdAt: .now, details: [], isMeasured: measured)
        }
        var progress = UserProgressSnapshot()
        progress.practiceSessions = [session(0.7, measured: false), session(0.9, measured: nil)]
        XCTAssertEqual(progress.measuredSessions.map(\.score), [0.9])
        func weight(_ sessions: [PracticeSessionRecord]) -> Double {
            var value = UserProgressSnapshot()
            value.practiceSessions = sessions
            return StudyPlanEngine.weights(StudyPlanEngine.Input(level: .a1, mode: .balanced, progress: value, now: .now))[.speaking] ?? 0
        }
        XCTAssertEqual(weight([session(0.9, measured: nil)]), weight([session(0.9, measured: nil), session(0.7, measured: false)]), accuracy: 0.001)
    }

    /// Whatever screen writes a mistake, the store asks the door.
    func testTheStoreAsksTheDoor() async throws {
        let store = LearningMemoryRepository(store: FileStore()), before = await store.snapshot()
        await store.replace(with: LearnerMemorySnapshot())
        await store.recordMistake(mistake("sarah", "sara", category: "النطق"))
        await store.recordMistake(mistake("he go", "he goes"))
        let kept = await store.snapshot().mistakes
        await store.replace(with: before)
        XCTAssertEqual(kept.map(\.correction), ["he goes"])
    }

    func testWeakWordsAreHabitsAndNeverNames() {
        XCTAssertEqual(Evidence.weakWords(in: [report("Omar has three cats.", "a mark has tree cats"), report("Three friends met Omar.", "tree friends met a mark"), report("Good morning.", "god morning")]), ["three"])
    }
}
