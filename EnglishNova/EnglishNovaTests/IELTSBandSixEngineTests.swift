import XCTest
@testable import EnglishNova

final class IELTSBandSixEngineTests: XCTestCase {
    func testEveryPhaseProducesExactlyThreeMeasuredHours() {
        for level in CEFRLevel.allCases {
            let blocks = IELTSBandSixEngine.dailyBlocks(
                level: level,
                progress: UserProgressSnapshot(),
                dueCardCount: 12,
                date: Date(timeIntervalSince1970: 1_788_739_200)
            )
            XCTAssertEqual(blocks.reduce(0) { $0 + $1.minutes }, 180, "Failed for \(level.rawValue)")
            XCTAssertTrue(blocks.allSatisfy { $0.minutes >= 10 })
            XCTAssertTrue(blocks.contains { $0.area == .listening })
            XCTAssertTrue(blocks.contains { $0.area == .reading })
            XCTAssertTrue(blocks.contains { $0.area == .writing })
            XCTAssertTrue(blocks.contains { $0.area == .speaking })
        }
    }

    func testIELTSPlanCannotBeShortenedBelow180Minutes() throws {
        let catalog = try BundledContentLoader().loadCatalog()
        let plan = LearningPlanner.makePlan(
            catalog: catalog,
            progress: UserProgressSnapshot(),
            dueCards: [],
            level: .a0,
            targetMinutes: 5,
            reducePressure: true,
            studyMode: .calm,
            pathway: .academicIELTS
        )

        XCTAssertEqual(plan.targetMinutes, 180)
        XCTAssertEqual(plan.items.reduce(0) { $0 + $1.estimatedMinutes }, 180)
        XCTAssertTrue(plan.items.allSatisfy { $0.referenceID?.hasPrefix("ielts:") == true })
    }

    func testConfiguredIELTSTimeAboveMinimumIsPreserved() throws {
        let catalog = try BundledContentLoader().loadCatalog()
        let plan = LearningPlanner.makePlan(
            catalog: catalog,
            progress: UserProgressSnapshot(),
            dueCards: [],
            level: .b1,
            targetMinutes: 210,
            reducePressure: false,
            pathway: .academicIELTS
        )
        XCTAssertEqual(plan.targetMinutes, 210)
        XCTAssertEqual(plan.items.reduce(0) { $0 + $1.estimatedMinutes }, 210)
    }

    func testPublishedBandSixObjectiveAnchors() {
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 23, section: .listening), 6.0)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 30, section: .listening), 7.0)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 23, section: .reading), 6.0)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 30, section: .reading), 7.0)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 100, section: .reading), 9.0)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: -5, section: .listening), 0)
    }

    func testOverallBandUsesIELTSHalfBandRounding() {
        XCTAssertEqual(IELTSBandSixEngine.officialOverallBand(sectionBands: [6.5, 6.5, 5.0, 7.0]), 6.5)
        XCTAssertEqual(IELTSBandSixEngine.officialOverallBand(sectionBands: [6.5, 6.5, 5.5, 6.0]), 6.0)
        XCTAssertNil(IELTSBandSixEngine.officialOverallBand(sectionBands: [6, 6, 6]))
    }

    func testProductiveBandRoundTripKeepsBandSixThreshold() {
        XCTAssertEqual(IELTSBandSixEngine.practicePerformance(forEstimatedBand: 6), 0.68, accuracy: 0.001)
        XCTAssertEqual(IELTSBandSixEngine.practicePerformance(forEstimatedBand: 5.5), 0.58, accuracy: 0.001)
        XCTAssertEqual(IELTSBandSixEngine.practicePerformance(forEstimatedBand: 9), 1, accuracy: 0.001)
    }

    func testObjectiveLibraryProvidesFortyUniqueQuestionsPerSection() {
        for (section, modules) in [
            (IELTSSection.reading, IELTSObjectiveLibrary.readingModules),
            (IELTSSection.listening, IELTSObjectiveLibrary.listeningModules)
        ] {
            XCTAssertEqual(modules.count, 4)
            XCTAssertEqual(modules.flatMap(\.questions).count, 40)
            XCTAssertEqual(Set(modules.flatMap(\.questions).map(\.id)).count, 40)
            XCTAssertTrue(modules.allSatisfy { $0.section == section })
            XCTAssertTrue(modules.allSatisfy { !$0.sourceText.isEmpty })
            XCTAssertTrue(modules.allSatisfy { $0.questions.allSatisfy { $0.choices.contains($0.answer) } })
        }
    }

    func testReadinessRefusesBandWhenEvidenceIsMissing() {
        let value = IELTSBandSixEngine.readiness(level: .b2, progress: UserProgressSnapshot())
        XCTAssertNil(value.overallBand)
        XCTAssertFalse(value.isReadyForBandSix)
        XCTAssertEqual(value.blockersAr.count, 4)
    }

    func testReadinessRequiresRecentEvidenceAcrossAllFourSections() {
        let now = Date(timeIntervalSince1970: 1_788_739_200)
        var sessions: [PracticeSessionRecord] = []
        for section in IELTSSection.allCases {
            for index in 0..<4 {
                sessions.append(PracticeSessionRecord(
                    id: "\(section.rawValue)-\(index)",
                    domain: section.practiceDomain,
                    sourceID: "ielts-test-\(section.rawValue)-\(index)",
                    titleAr: section.titleAr,
                    level: .b2,
                    score: section == .reading || section == .listening ? 0.65 : 0.72,
                    minutes: 30,
                    createdAt: now.addingTimeInterval(Double(-index * 2) * 86_400),
                    details: []
                ))
            }
        }
        let progress = UserProgressSnapshot(practiceSessions: sessions)
        let value = IELTSBandSixEngine.readiness(level: .b2, progress: progress, now: now)

        XCTAssertTrue(value.hasCompleteEvidence)
        XCTAssertNotNil(value.overallBand)
        XCTAssertTrue(value.sectionEstimates.allSatisfy { ($0.estimatedBand ?? 0) >= 5.5 })
        XCTAssertTrue(value.isReadyForBandSix)
    }

    func testRetakesOfTheSamePassageDoNotCountAsNewEvidence() {
        let now = Date(timeIntervalSince1970: 1_788_739_200)
        let retakes = (0..<5).map { index in
            PracticeSessionRecord(id: "retake-\(index)", domain: .reading, sourceID: "ielts-reading-shade",
                                  titleAr: "x", level: .b2, score: 1, minutes: 20,
                                  createdAt: now.addingTimeInterval(Double(-index) * 86_400), details: [])
        }
        let value = IELTSBandSixEngine.readiness(level: .b2, progress: UserProgressSnapshot(practiceSessions: retakes), now: now)
        let reading = value.sectionEstimates.first { $0.section == .reading }
        XCTAssertEqual(reading?.evidenceCount, 1, "only the first attempt at a passage is evidence")
        // A full test taken outside the app is recorded by hand and always counts.
        let external = (0..<3).map { index in
            PracticeSessionRecord(id: "ext-\(index)", domain: .reading, sourceID: "ielts-full-reading",
                                  titleAr: "x", level: .b2, score: 0.6, minutes: 60,
                                  createdAt: now.addingTimeInterval(Double(-index) * 86_400), details: [])
        }
        let withExternal = IELTSBandSixEngine.readiness(level: .b2, progress: UserProgressSnapshot(practiceSessions: external), now: now)
        XCTAssertEqual(withExternal.sectionEstimates.first { $0.section == .reading }?.evidenceCount, 3)
    }

    func testOfficialConversionAnchors() {
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 39, section: .reading), 9.0)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 37, section: .reading), 8.5)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 10, section: .listening), 4.0)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 26, section: .listening), 6.5)
        XCTAssertEqual(IELTSBandSixEngine.objectiveBand(correct: 26, section: .reading), 6.0)
    }

    func testTypedAnswersAreMarkedLikeTheAnswerKey() {
        let gap = IELTSQuestion(id: "g", type: .gap, prompt: "Deposit: £____", answer: "60",
                                acceptable: ["sixty"], wordLimit: "ONE WORD AND/OR A NUMBER", explanationAr: "")
        XCTAssertTrue(gap.isCorrect("60"))
        XCTAssertTrue(gap.isCorrect(" Sixty "))
        XCTAssertTrue(gap.isCorrect("£60"))
        XCTAssertFalse(gap.isCorrect("16"))
        XCTAssertFalse(gap.isCorrect(""))
        let word = IELTSQuestion(id: "w", type: .gap, prompt: "a public ____ certificate", answer: "insurance", explanationAr: "")
        XCTAssertTrue(word.isCorrect("Insurance."))
        XCTAssertTrue(word.isCorrect("the insurance"))
        XCTAssertFalse(word.isCorrect("insurence"), "spelling counts in IELTS")
        let choice = IELTSQuestion(id: "c", type: .tfng, prompt: "x", choices: ["True", "False", "Not Given"], answer: "False", explanationAr: "")
        XCTAssertTrue(choice.isCorrect("False"))
        XCTAssertFalse(choice.isCorrect("True"))
    }

    func testOldTranscriptsBecomeSpeakerLinesWithAVoiceEach() {
        let module = IELTSObjectiveLibrary.listeningModules[0]
        let lines = module.spokenLines
        XCTAssertGreaterThan(lines.count, 5)
        XCTAssertTrue(lines.allSatisfy { $0.text.count <= 300 && !$0.text.contains("Librarian:") })
        let voices = Dictionary(grouping: lines, by: \.speaker).mapValues { Set($0.map(\.voice)) }
        XCTAssertTrue(voices.values.allSatisfy { $0.count == 1 }, "each speaker keeps one voice")
        XCTAssertEqual(Set(voices.values.flatMap { $0 }).count, voices.count, "different speakers, different voices")
        let lecture = IELTSObjectiveLibrary.listeningModules[3].spokenLines
        XCTAssertTrue(lecture.allSatisfy { $0.text.count <= 300 })
    }

    func testMockQuestionsNeverAppearInPractice() {
        for section in [IELTSSection.listening, .reading] {
            let practice = Set(IELTSObjectiveLibrary.modules(for: section).flatMap(\.questions).map(\.id))
            for exam in MockExamSection.allTests(section) where exam.test != "practice" {
                XCTAssertTrue(practice.isDisjoint(with: exam.questions.map(\.id)))
                XCTAssertEqual(exam.questions.count, 40)
                XCTAssertEqual(exam.modules.count, section == .listening ? 4 : 3)
            }
        }
    }

    func testEveryBankQuestionIsWellFormed() {
        for module in IELTSObjectiveLibrary.bank {
            XCTAssertFalse(module.questions.isEmpty, module.id)
            for question in module.questions {
                if question.isTyped {
                    XCTAssertTrue(question.prompt.contains("__"), question.id)
                    XCTAssertTrue(question.isCorrect(question.answer), question.id)
                } else {
                    XCTAssertTrue(question.choices.contains(question.answer), question.id)
                    XCTAssertEqual(Set(question.choices).count, question.choices.count, question.id)
                }
            }
            if module.section == .listening {
                XCTAssertFalse(module.lines.isEmpty, module.id)
                XCTAssertTrue(module.lines.allSatisfy { $0.text.count <= 300 }, module.id)
            }
        }
    }

    func testWritingEvaluationIsConservativeAndChecksMinimumLength() {
        let task = IELTSBandSixEngine.writingTasks.first { $0.type == .academicTask1 }!
        let short = IELTSBandSixEngine.evaluateWriting(
            text: "Overall, car use fell while rail use increased.",
            task: task
        )
        XCTAssertLessThanOrEqual(short.estimatedBand, 5.0)
        XCTAssertTrue(short.improvementsAr.contains { $0.contains("كلمة") })
        XCTAssertEqual(IELTSBandSixEngine.writingTasks.count, 12)
        XCTAssertTrue(IELTSBandSixEngine.writingTasks
            .filter { $0.type == .academicTask1 }
            .allSatisfy { $0.accessibleSourceDescription?.isEmpty == false })
    }

    func testLegacyDailyPlanDecodesWithoutLoggedMinutes() throws {
        let json = """
        {"date":0,"targetMinutes":180,"items":[]}
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let plan = try decoder.decode(DailyLearningPlan.self, from: json)
        XCTAssertEqual(plan.loggedMinutes, 0)
        XCTAssertEqual(plan.remainingMinutes, 180)
    }
}
