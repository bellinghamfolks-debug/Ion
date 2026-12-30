import XCTest
@testable import EnglishNova

@MainActor
final class EnglishNova3Tests: XCTestCase {
    private func word(_ english: String, _ arabic: String, _ example: String) -> VocabularyWord {
        VocabularyWord(id: "w-" + english, english: english, arabic: arabic, example: example, exampleArabic: "مثال " + arabic, partOfSpeech: "noun", phonetic: nil)
    }

    private var words: [VocabularyWord] {
        [word("bread", "خبز", "She bakes bread at dawn."), word("river", "نهر", "The river froze last winter."),
         word("ticket", "تذكرة", "I lost my ticket on the bus."), word("neighbour", "جار", "Our neighbour plays the oud.")]
    }

    // MARK: - Free test runs

    func testPaidRequestsAreRecognisedAndNeverBlockedForLearners() {
        for path in ["ai/tutor", "coach/lesson", "coach/analysis", "fun/story", "fun/episode", "ielts/writing",
                     "speech/assess", "library/news", "placement/report", "voice/speak", "live"] {
            XCTAssertTrue(PaidRequestGuard.isPaid(path), path)
            XCTAssertFalse(PaidRequestGuard.blocks(path), "\(path) must work outside the simulator test run")
        }
        for path in ["auth/login", "me", "progress", "groups", "certificates", "privacy", "ai/quota",
                     "placement/result", "voice/clip", "v1/content/manifest"] {
            XCTAssertFalse(PaidRequestGuard.isPaid(path), path)
        }
    }

    // MARK: - Bundled library

    func testEveryLibraryFileDecodesAndEveryQuestionHasItsAnswer() async {
        let store = LibraryStore.shared
        let podcasts = await store.podcasts(), books = await store.books(), seasons = await store.seasons(), careers = await store.careers()
        let foundation = await store.foundation(), contrast = await store.contrast(), step = await store.stepForms()
        let extra = await store.extraWords(), sounds = await store.sounds(), stress = await store.stress(), fast = await store.fastSpeech(), phrases = await store.phrases()
        let counts: [String: Int] = [
            "podcasts": podcasts.count,
            "books": books.count,
            "seasons": seasons.count,
            "careers": careers.count,
            "foundation": foundation.count,
            "contrast": contrast.count,
            "step": step.count,
            "words": extra.count,
            "sounds": sounds.count,
            "stress": stress.count,
            "fast": fast.count,
            "phrases": phrases.count,
        ]
        for (name, count) in counts { XCTAssertGreaterThan(count, 0, name) }
        var pieces: [LibraryPiece] = podcasts
        pieces += careers
        for series in books { pieces += series.parts }
        for series in seasons { pieces += series.parts }
        XCTAssertEqual(Set(pieces.map(\.id)).count, pieces.count)
        var quizzes: [LibraryQuiz] = pieces.flatMap(\.quiz)
        quizzes += foundation.flatMap(\.quiz)
        quizzes += contrast.flatMap(\.quiz)
        for form in step {
            for passage in form.reading { quizzes += passage.quiz }
            for recording in form.listening { quizzes += recording.quiz }
            quizzes += form.structure
            quizzes += form.analysis
        }
        for quiz in quizzes {
            XCTAssertTrue(quiz.choices.contains(quiz.answer), quiz.q)
            XCTAssertEqual(Set(quiz.choices).count, quiz.choices.count, quiz.q)
        }
    }

    func testBaseFormsReachTheDictionaryWord() {
        XCTAssertTrue(LibraryStore.baseForms("studied").contains("study"))
        XCTAssertTrue(LibraryStore.baseForms("running").contains("run"))
        XCTAssertTrue(LibraryStore.baseForms("making").contains("make"))
        XCTAssertTrue(LibraryStore.baseForms("Boxes,").contains("box"))
        XCTAssertTrue(LibraryStore.baseForms("biggest").contains("big"))
        XCTAssertTrue(LibraryStore.baseForms("teacher’s").contains("teacher"))
        XCTAssertEqual(LibraryStore.baseForms("I"), ["i"])
    }

    // MARK: - Questions made from examples

    func testClozeHidesTheWordAndNeverRepeatsAChoice() {
        let quiz = ClozeQuiz.make(words)
        XCTAssertEqual(quiz.count, 4)
        for item in quiz {
            XCTAssertTrue(item.q.contains("____"))
            XCTAssertFalse(item.q.lowercased().contains(item.answer.lowercased()))
            XCTAssertEqual(Set(item.choices).count, 3)
        }
        XCTAssertEqual(ClozeQuiz.make(words), quiz, "The same words must give the same questions")
        XCTAssertTrue(ClozeQuiz.make(Array(words.prefix(2))).isEmpty)
    }

    // MARK: - Forecast

    func testForecastGivesNoDateWithoutEnoughStudy() {
        let board = ProgressForecast.board(cards: [], course: nil, progress: UserProgressSnapshot())
        XCTAssertNil(board.nextLevelDate)
        XCTAssertEqual(board.mastered, 0)
    }

    func testOnlyLongRememberedWordsCountAsMastered() {
        var card = ReviewCard(word: words[0])
        XCTAssertFalse(ProgressForecast.isMastered(card))
        card.repetitions = 4
        card.stabilityDays = 30
        XCTAssertTrue(ProgressForecast.isMastered(card))
    }

    func testDailyFocusFollowsResultsAndRests() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        func session(_ domain: AdvancedSkillDomain, _ score: Double, daysAgo: Double) -> PracticeSessionRecord {
            PracticeSessionRecord(id: UUID().uuidString, domain: domain, sourceID: "t", titleAr: "", level: .a2, score: score, minutes: 5,
                                  createdAt: now.addingTimeInterval(-daysAgo * 86_400), details: [])
        }
        var progress = UserProgressSnapshot()
        progress.practiceSessions = [session(.listening, 0.9, daysAgo: 4), session(.grammar, 0.3, daysAgo: 4), session(.speaking, 0.8, daysAgo: 4),
                                     session(.reading, 0.9, daysAgo: 5), session(.vocabulary, 0.9, daysAgo: 5)]
        XCTAssertEqual(DailyFocus.pick(progress: progress, fading: 0, now: now), .grammar)
        XCTAssertEqual(DailyFocus.pick(progress: progress, fading: 9, now: now), .fadingWords)
        progress.practiceSessions += [session(.grammar, 0.75, daysAgo: 1)]
        XCTAssertNotEqual(DailyFocus.pick(progress: progress, fading: 0, now: now), .fadingWords)
    }

    func testFocusStepIsPlannedOnlyWhenGiven() {
        func kinds(_ focus: DailyFocus?) -> [DailyStepKind] {
            DailySessionEngine.makeSession(DailySessionInput(hasNextLesson: true, lessonMinutes: 10, lessonCompletedToday: false, dueReviewCount: 0,
                                                             openMistakeCount: 0, plannedToday: [], completedToday: [], dailyGoalMinutes: 20, focus: focus)).steps.map(\.kind)
        }
        XCTAssertTrue(kinds(.listening).contains(.focus))
        XCTAssertFalse(kinds(nil).contains(.focus))
    }

    // MARK: - Audio

    func testAudioLessonLeavesTimeToThinkAndAsksForAnAnswerWhenHandsFree() {
        let quiet = AudioLesson.steps(words: words, english: "us-female", spoken: false)
        XCTAssertFalse(quiet.contains { if case .answer = $0.kind { return true } else { return false } })
        XCTAssertTrue(quiet.contains { if case .wait = $0.kind { return true } else { return false } })
        let spoken = AudioLesson.steps(words: words, english: "us-female", spoken: true)
        XCTAssertTrue(spoken.contains { $0.kind == .answer(expected: "bread") })
        XCTAssertEqual(Set(spoken.map(\.line)), Set(0..<words.count))
    }

    func testSilenceIsMeasuredFromTheRecording() {
        let loud = [Float](repeating: -20, count: 20), quiet = [Float](repeating: -60, count: 20)
        XCTAssertGreaterThan(VoiceRecorder.silence(in: loud + quiet + loud, step: 0.1), 1.5)
        XCTAssertEqual(VoiceRecorder.silence(in: loud + loud, step: 0.1), 0, accuracy: 0.01)
    }

    // MARK: - English inside Arabic

    func testMixedTextGivesEachLanguageItsOwnRun() {
        let runs = SpokenEnglish.runs("كلمة bread تعني خبز")
        XCTAssertEqual(runs.map(\.isArabic), [true, false, true])
        XCTAssertEqual(runs.map(\.text).joined(), "كلمة bread تعني خبز")
    }

    // MARK: - Call report

    func testReportToleratesAnOldServerAndBuildsReviewItems() throws {
        let old = try JSONDecoder().decode(CallReport.self, from: Data(#"{"summary":"جيد","newWords":["bread"]}"#.utf8))
        XCTAssertEqual(old.words.map(\.english), ["bread"])
        XCTAssertTrue(old.vocabulary().isEmpty, "A word without a meaning can't be reviewed")
        let full = try JSONDecoder().decode(CallReport.self, from: Data(#"{"summary":"","corrections":[{"said":"He go home","better":"He goes home","why":"مع he نضيف s"}],"wordCards":[{"english":"bread","arabic":"خبز","example":"Fresh bread."}]}"#.utf8))
        XCTAssertEqual(full.mistakes().first?.correction, "He goes home")
        XCTAssertEqual(full.vocabulary().first?.arabic, "خبز")
    }

    func testArabicNounsAgreeWithTheirNumber() {
        XCTAssertEqual(ArabicCount.agree("بعد 1 أيام"), "بعد 1 يوم")
        XCTAssertEqual(ArabicCount.agree("بعد 11 أيام"), "بعد 11 يومًا")
        XCTAssertEqual(ArabicCount.agree("6 كلمة مستحقة، 25 دقائق"), "6 كلمات مستحقة، 25 دقيقة")
        XCTAssertEqual(ArabicCount.agree("0 من 300 نقطة"), "0 من 300 نقطة")
        XCTAssertEqual(ArabicCount.agree("5 كلماتك"), "5 كلماتك")
        XCTAssertEqual(ArabicCount.dayUnit(1), "يوم")
        XCTAssertEqual(ArabicCount.streakUnit(12), "يومًا متتاليًا")
    }

    // MARK: - Links, widget

    func testLinksOpenTheRightScreen() {
        let router = AppRouter()
        router.open(URL(string: "englishnova://review")!)
        XCTAssertEqual(router.route, .review)
        router.route = nil
        router.open(URL(string: "https://example.com/review")!)
        XCTAssertNil(router.route)
    }

    func testWordOfTheDayChangesDailyAndIsStableWithinADay() {
        let list = DailyWord.all()
        XCTAssertGreaterThan(list.count, 100)
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        XCTAssertEqual(DailyWord.today(from: list, date: day), DailyWord.today(from: list, date: day.addingTimeInterval(60)))
        XCTAssertNotEqual(DailyWord.today(from: list, date: day), DailyWord.today(from: list, date: day.addingTimeInterval(86_400)))
    }
}
