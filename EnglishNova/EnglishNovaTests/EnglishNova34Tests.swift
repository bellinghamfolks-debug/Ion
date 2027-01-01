import XCTest
@testable import EnglishNova

/// 3.4: the whole way without a decision to make, and a coach that directs the days.
final class EnglishNova34Tests: XCTestCase {
    private func day(_ offset: Double) -> Date { Date(timeIntervalSince1970: 1_790_000_000 + offset * 86_400) }

    private func lesson(_ id: String, _ score: Double = 0.85, attempts: Int = 1, on date: Date) -> LessonProgress {
        LessonProgress(lessonID: id, completedAt: date, bestScore: score, attempts: attempts, earnedPoints: 10)
    }

    private func result(_ level: CEFRLevel, ability: Double, on date: Date, confidence: Double = 0.8) -> PlacementHistoryEntry {
        PlacementHistoryEntry(result: PlacementResult(recommendedLevel: level, ability: ability, confidence: confidence, responses: [], skills: [], completedAt: date))
    }

    private func finished(_ course: CourseLevel, on date: Date) -> UserProgressSnapshot {
        var progress = UserProgressSnapshot()
        for item in course.units.flatMap(\.lessons) { progress.lessons[item.id] = lesson(item.id, on: date) }
        return progress
    }

    private func course(_ level: CEFRLevel) throws -> CourseLevel {
        try XCTUnwrap(BundledContentLoader().loadCatalog().levels.first { $0.level == level })
    }

    // MARK: - From the first lesson to the end

    /// Somebody who only ever does what the day says, with the app's real lessons.
    @MainActor
    func testTheWayLeadsFromTheFirstLessonToTheEndOfTheCourse() throws {
        let catalog = try BundledContentLoader().loadCatalog()
        var progress = UserProgressSnapshot(), memory = PlanMemory(), level = CEFRLevel.a0
        var levels = [level], tests = 0, projects = 0, lessons = 0, isComplete = false
        for number in 0..<3_000 {
            let now = day(Double(number))
            let place = Journey.place(level: catalog.levels.first { $0.level == level }, progress: progress, moved: Set(memory.moved ?? []), canCall: true, now: now)
            if let next = place.move {
                memory.move(from: level.rawValue)
                if next != level { levels.append(next) }
                level = next
                continue
            }
            if place.isComplete { isComplete = true; break }
            switch place.step?.item.kind {
            case .project:
                let part = try XCTUnwrap(Journey.projectParts.first { progress.knowledgeStates[Journey.projectID(level, $0)] == nil })
                progress.knowledgeStates[Journey.projectID(level, part)] = KnowledgeState(itemID: part, successes: 1, lastReviewedAt: now)
                XCTAssertTrue(StudyPlanEngine.isDone(try XCTUnwrap(place.step).item, progress: progress, dueWords: 0, reviewedToday: 0, now: now))
                projects += 1
            case .levelTest:
                progress.placementHistory.append(result(level, ability: Double(AdaptivePlacementEngine.index(of: level)) + 0.3, on: now))
                XCTAssertTrue(StudyPlanEngine.isDone(try XCTUnwrap(place.step).item, progress: progress, dueWords: 0, reviewedToday: 0, now: now))
                tests += 1
            default:
                if let next = DayPlanStore.nextLessons(catalog, progress, level: level, limit: 1, places: [:]).first {
                    progress.lessons[next.id] = lesson(next.id, on: now)
                    lessons += 1
                }
            }
        }
        XCTAssertTrue(isComplete, "stopped at \(level.rawValue)")
        XCTAssertEqual(levels, CEFRLevel.allCases)
        XCTAssertEqual(lessons, catalog.levels.flatMap(\.units).flatMap(\.lessons).count)
        XCTAssertEqual(projects, 15)
        XCTAssertGreaterThanOrEqual(tests, 5)
    }

    func testTheTestDecidesTheNextLevelAndNobodyIsHeldBackForEver() throws {
        let a1 = try course(.a1)
        var progress = finished(a1, on: day(0))
        func place(_ offset: Double, canCall: Bool = false, moved: Set<String> = []) -> Journey.Place { Journey.place(level: a1, progress: progress, moved: moved, canCall: canCall, now: day(offset)) }
        XCTAssertEqual(place(1, canCall: true).step?.item.kind, .project)
        XCTAssertEqual(place(1).step?.item.kind, .levelTest, "without the internet the test comes without the project")
        XCTAssertEqual(place(11, canCall: true).step?.item.kind, .levelTest, "the project doesn't wait for ever")

        progress.placementHistory = [result(.a1, ability: 1.4, on: day(-30))]
        XCTAssertNil(place(1).move, "a test from before the lessons were finished decides nothing")
        progress.placementHistory = [result(.a1, ability: 0.8, on: day(2))]
        XCTAssertEqual(place(3), Journey.Place(), "practice first")
        XCTAssertEqual(place(17).step?.reason.kind, .levelTest)
        progress.placementHistory.append(result(.a0, ability: 0.4, on: day(17)))
        XCTAssertEqual(place(17.5).move, .a2)
        progress.placementHistory = [result(.b1, ability: 3, on: day(2))]
        XCTAssertEqual(place(3).move, .b1)
        XCTAssertNil(place(3, moved: ["A1"]).move, "whoever goes back by choice stays")
        XCTAssertNil(place(3, moved: ["A1"]).step)
    }

    func testAKnownUnitIsTestedInsteadOfTaught() throws {
        let a1 = try course(.a1), units = a1.units
        var progress = UserProgressSnapshot()
        for (index, item) in units[0].lessons.enumerated() { progress.lessons[item.id] = lesson(item.id, 1, on: day(Double(index))) }
        let step = try XCTUnwrap(Journey.place(level: a1, progress: progress, now: day(7)).step)
        XCTAssertEqual(step.item.kind, .unitTest)
        XCTAssertEqual(step.item.id, units[1].id)
        XCTAssertEqual(step.reason.kind, .challenge)

        var weaker = progress
        weaker.lessons[units[0].lessons.last!.id]?.bestScore = 0.8
        XCTAssertNil(Journey.place(level: a1, progress: weaker, now: day(7)).step)
        XCTAssertNotNil(Journey.place(level: a1, progress: weaker, coachSaysReady: true, now: day(7)).step)

        var failed = progress
        failed.knowledgeStates[UnitMastery.knowledgeID(units[1])] = KnowledgeState(itemID: "x", lapses: 1, lastReviewedAt: day(7))
        XCTAssertNil(Journey.place(level: a1, progress: failed, now: day(8)).step, "offered once")

        for item in units[1].lessons { progress.knowledgeStates[Journey.skipID(item.id)] = KnowledgeState(itemID: item.id, successes: 1, lastReviewedAt: day(7)) }
        XCTAssertEqual(Journey.place(level: a1, progress: progress, now: day(8)).step?.item.id, units[2].id)
        XCTAssertEqual(ProgressForecast.board(cards: [], course: a1, progress: progress, now: day(8)).lessonsLeft, a1.units.dropFirst(2).flatMap(\.lessons).count)
    }

    func testMeasuredEveryEightWeeksAndMovedOnlyByATestInThePlan() throws {
        let a1 = try course(.a1), path = a1.units.flatMap(\.lessons)
        var progress = UserProgressSnapshot()
        for item in path.prefix(path.count * 2 / 3) { progress.lessons[item.id] = lesson(item.id, on: day(0)) }
        progress.placementHistory = [result(.a1, ability: 1, on: day(0))]
        XCTAssertNil(Journey.place(level: a1, progress: progress, now: day(30)).step)
        XCTAssertEqual(Journey.place(level: a1, progress: progress, now: day(57)).step?.reason.kind, .measure)
        progress.placementHistory.append(result(.a2, ability: 2, on: day(57)))
        XCTAssertNil(Journey.place(level: a1, progress: progress, now: day(57.1)).move)
        XCTAssertEqual(Journey.place(level: a1, progress: progress, tested: true, now: day(57.1)).move, .a2)
    }

    // MARK: - In the day

    private func item(_ id: String, _ kind: StudyItem.Kind, _ skill: AdvancedSkillDomain, _ minutes: Int = 10) -> StudyItem {
        StudyItem(id: id, kind: kind, skill: skill, level: "A2", title: id, titleAr: id, minutes: minutes)
    }

    private func input(_ minutes: Int) -> DayPlanner.Input {
        let kinds: [(StudyItem.Kind, AdvancedSkillDomain, Int)] = [
            (.episode, .listening, 9), (.situation, .listening, 7), (.article, .reading, 9), (.mission, .speaking, 12), (.drill, .speaking, 8), (.talk, .speaking, 4),
            (.writing, .writing, 15), (.produce, .writing, 14), (.grammar, .grammar, 15), (.contrast, .grammar, 7), (.words, .vocabulary, 6)]
        var input = DayPlanner.Input(minutes: minutes, level: .a2, progress: UserProgressSnapshot(), dueWords: 30,
                                     library: kinds.flatMap { kind, skill, length in (0..<9).map { item("\(kind.rawValue)-\($0)", kind, skill, length) } })
        input.lessons = (1...5).map { item("lesson-\($0)", .lesson, .grammar, 12) }
        return input
    }

    func testABigStepFitsEveryDay() {
        let test = DayStep(item: item("A2", .levelTest, .grammar, Journey.testMinutes), reason: StepReason(kind: .levelTest, detail: "A2"), block: 0)
        let unit = DayStep(item: item("u2", .unitTest, .vocabulary, 8), reason: StepReason(kind: .challenge, count: 6), block: 0)
        for minutes in [10, 15, 30, 45, 60, 90, 120, 240] {
            for step in [test, unit] {
                var value = input(minutes)
                value.milestone = step
                if step.item.kind == .levelTest { value.lessons = [] }
                let (steps, breaks) = DayPlanner.plan(value)
                let total = steps.reduce(0) { $0 + $1.item.minutes } + breaks.reduce(0, +), name = "\(minutes) minutes, \(step.item.kind.rawValue): \(steps.map { $0.item.kind.rawValue })"
                XCTAssertEqual(steps.filter { $0.id == step.id }.count, 1, name)
                XCTAssertLessThanOrEqual(total, max(minutes + max(4, minutes / 6), step.item.minutes), name)
                XCTAssertFalse(steps.contains { $0.item.kind == .lesson } && step.reason.kind == .challenge, name)
                XCTAssertTrue(steps.allSatisfy { !$0.reason.text.isEmpty && !$0.reason.text.contains("%@") }, name)
            }
        }
        var review = input(60)
        review.kind = .review
        review.milestone = test
        XCTAssertFalse(DayPlanner.plan(review).steps.contains { $0.item.kind == .levelTest })
    }

    private static let answer = """
{
 "guide": {
  "studiedAt": "2026-12-31T18:32:06.765808Z",
  "day": "2027-01-02",
  "level": "A1",
  "message": "أصبت الماضي أربع مرات أمس. اليوم نثبت حرف s.",
  "causes": [
   {
    "id": "third-person",
    "title": "حرف s مع المفرد",
    "cause": "تترجم من العربية فلا يتغير الفعل.",
    "evidence": [
     "she work → she works",
     "he like → he likes"
    ],
    "skill": "grammar",
    "status": "new",
    "how": "تقابل بين I وhe.",
    "since": "2027-01-02",
    "practised": 0
   }
  ],
  "weights": {
   "listening": 1.6,
   "reading": 0.6,
   "grammar": 1.3
  },
  "newWords": 0.8,
  "picks": [
   {
    "key": "grammar:g-a1-02",
    "reason": "لأنك أخطأت في هذه القاعدة أمس."
   }
  ],
  "call": {
   "goal": "Describe a friend's day",
   "goalAr": "صف يوم صديقك",
   "scenario": "You tell the tutor about your friend.",
   "words": [
    "works"
   ]
  },
  "ready": false,
  "readyWhy": "",
  "week": {
   "at": "2026-12-31T18:32:06.765808Z",
   "report": "",
   "next": "",
   "wins": []
  },
  "sets": [
   {
    "id": "made-1",
    "cause": "third-person",
    "skill": "grammar",
    "title": "حرف s مع المفرد",
    "level": "A1",
    "at": "2026-12-31T18:32:06.773132Z",
    "titleAr": "الفعل مع he وshe",
    "explain": "نضيف s.",
    "tasks": [
     {
      "kind": "tr",
      "ask": "ترجم",
      "given": "أخي يعمل في المكتب رقم 1",
      "answers": [
       "My brother works in office one",
       "My brother's work is in office one"
      ],
      "why": "الفعل مع المفرد يأخذ s."
     },
     {
      "kind": "tr",
      "ask": "ترجم",
      "given": "أخي يعمل في المكتب رقم 2",
      "answers": [
       "My brother works in office two",
       "My brother's work is in office two"
      ],
      "why": "الفعل مع المفرد يأخذ s."
     }
    ]
   }
  ],
  "texts": [
   {
    "id": "mytext-1",
    "level": "A1",
    "at": "2026-12-31T18:32:06.773132Z",
    "subject": "A nurse's first night shift",
    "why": "لأنك تعمل في مستشفى",
    "piece": {
     "title": "The night shift",
     "titleAr": "نوبة ليلية",
     "lines": [
      {
       "text": "Line 0.",
       "ar": "سطر"
      },
      {
       "text": "Line 1.",
       "ar": "سطر"
      },
      {
       "text": "Line 2.",
       "ar": "سطر"
      },
      {
       "text": "Line 3.",
       "ar": "سطر"
      },
      {
       "text": "Line 4.",
       "ar": "سطر"
      }
     ],
     "words": [],
     "quiz": [],
     "discuss": ""
    }
   }
  ],
  "said": [
   "أعمل ممرضة"
  ]
 },
 "fresh": true
}
"""

    private struct Answer: Decodable { let guide: CoachGuide? }

    private func guide() throws -> CoachGuide { try XCTUnwrap(JSONDecoder().decode(Answer.self, from: Data(Self.answer.utf8)).guide) }

    /// Exactly what the server sends.
    func testTheServersAnswerIsRead() throws {
        let guide = try guide()
        XCTAssertNotNil(guide.date)
        XCTAssertEqual(guide.causes.first?.evidence.count, 2)
        XCTAssertEqual(guide.sets?.first?.tasks.first?.kind, .tr)
        XCTAssertEqual(guide.texts?.first?.library.lines.count, 5)
        XCTAssertEqual(guide.said, ["أعمل ممرضة"])
        XCTAssertEqual(guide.skillWeights[.grammar], 1.3)
        XCTAssertEqual(try JSONDecoder().decode(CoachGuide.self, from: JSONEncoder().encode(guide)), guide)
        XCTAssertTrue(guide.isFresh(try XCTUnwrap(guide.date).addingTimeInterval(86_400)))
        XCTAssertFalse(guide.isFresh(try XCTUnwrap(guide.date).addingTimeInterval(11 * 86_400)))
    }

    func testTheDayFollowsTheCoachAndSaysWhy() throws {
        var value = input(120)
        let guide = try guide()
        value.library.append(item("g-a1-02", .grammar, .grammar, 15))
        value.library += guide.items(value.progress)
        value.coach = guide
        value.canCall = true
        let steps = DayPlanner.plan(value).steps
        XCTAssertEqual(steps.first { $0.item.kind == .made }?.reason.text.contains("حرف s مع المفرد"), true)
        XCTAssertEqual(steps.first { $0.item.kind == .mytext }?.reason.text, "لأنك تعمل في مستشفى")
        XCTAssertEqual(steps.first { $0.item.kind == .made }?.reason.kind, .coach)

        // Without the practice there is room for the rule it chose.
        value.library.removeAll { $0.kind == .made }
        XCTAssertEqual(DayPlanner.plan(value).steps.first { $0.item.id == "g-a1-02" }?.reason.text, "لأنك أخطأت في هذه القاعدة أمس.")

        var long = value
        long.minutes = 240
        XCTAssertEqual(DayPlanner.plan(long).steps.first { $0.item.kind == .tutor }?.reason.text.contains("صف يوم صديقك"), true)
    }

    func testAShortDayMakesRoomForTheCoach() throws {
        var value = input(10)
        let guide = try guide()
        value.library += guide.items(value.progress)
        value.coach = guide
        XCTAssertFalse(DayPlanner.plan(value).steps.contains { $0.item.kind == .made })
        // It has waited a few days, and its turn comes.
        value.waited = [.made: 10]
        let steps = DayPlanner.plan(value).steps
        XCTAssertTrue(steps.contains { $0.item.kind == .made })
        XCTAssertFalse(steps.contains { $0.item.kind == .lesson })
    }

    func testMadePracticeComesBackUntilItIsRightTwice() throws {
        let guide = try guide(), now = Date.now
        var progress = UserProgressSnapshot()
        let made = try XCTUnwrap(guide.items(progress, now: now).first { $0.kind == .made })
        progress.knowledgeStates[made.resultID] = KnowledgeState(itemID: "x", successes: 1, lastReviewedAt: now.addingTimeInterval(-3_600))
        XCTAssertFalse(guide.items(progress, now: now).contains(made), "not twice in a day")
        XCTAssertTrue(guide.items(progress, now: now.addingTimeInterval(2 * 86_400)).contains(made))
        progress.knowledgeStates[made.resultID]?.successes = 2
        XCTAssertFalse(guide.items(progress, now: now.addingTimeInterval(9 * 86_400)).contains(made))
    }

    // MARK: - What costs money happens only when it is worth it

    func testTheCoachReadsOnceADayAndOnlyWhenThereIsSomethingNew() throws {
        let now = Calendar.current.startOfDay(for: .now).addingTimeInterval(18 * 3_600)
        let today = (0..<6).map { now.addingTimeInterval(-Double($0) * 60) }, yesterday = today.map { $0.addingTimeInterval(-86_400) }
        func occasion(_ guide: CoachGuide?, _ results: [Date], over: Bool = false, told: Bool = false) -> String? {
            CoachGuideStore.occasion(guide: guide, results: results, dayIsOver: over, told: told, now: now)
        }
        func studied(_ date: Date) -> CoachGuide { CoachGuide(studiedAt: ISO8601DateFormatter().string(from: date), day: DayPlanStore.dayKey(date), message: "") }
        XCTAssertNil(occasion(nil, Array(today.prefix(4)), over: true), "too little to understand anything")
        XCTAssertNil(occasion(nil, today), "the day isn't over")
        XCTAssertNotNil(occasion(nil, today, over: true))
        XCTAssertNotNil(occasion(nil, yesterday), "a day that was never finished is read the next morning")
        XCTAssertNil(occasion(studied(now), today, over: true))
        let morning = studied(Calendar.current.startOfDay(for: now).addingTimeInterval(60))
        XCTAssertEqual(occasion(morning, today, over: true)?.hasSuffix("/more"), true, "they went on, so the whole day is read")
        XCTAssertNil(occasion(morning, today), "but only once they have finished")
        XCTAssertNil(occasion(morning, Array(today.prefix(3)), over: true), "a little more isn't worth it")
        XCTAssertNil(occasion(studied(now.addingTimeInterval(-3_600 * 20)), yesterday, over: true), "nothing new since")
        XCTAssertNotNil(occasion(studied(now.addingTimeInterval(-86_400)), today, over: true))
        XCTAssertNotNil(occasion(studied(now), [], told: true), "a message is always worth reading")
    }

    func testLevelsLeftBehindAreRememberedOnEveryDevice() throws {
        var mine = PlanMemory(), theirs = PlanMemory()
        mine.move(from: "A0")
        theirs.move(from: "A1")
        XCTAssertEqual(mine.merged(with: theirs).moved, ["A0", "A1"])
        // A memory saved by 3.3 has no such field.
        XCTAssertNil(try JSONDecoder().decode(PlanMemory.self, from: Data(#"{"days":[]}"#.utf8)).moved)
    }

    // MARK: - The whole app, not only its lessons

    /// A row added to Practice without saying how it joins the day fails here.
    @MainActor
    func testEveryRowInPracticeTakesPart() {
        let rows = PracticeCatalog.doors(.standard).flatMap(\.options).flatMap(\.all).filter(\.parts.isEmpty)
        XCTAssertGreaterThan(rows.count, 45)
        for row in rows { XCTAssertNotNil(PlanReach.of(row.id), "\(row.id) is outside the plan") }
        let ids = Set(rows.map(\.id)).union(["news", "step-practice"])
        for activity in Activity.all {
            XCTAssertTrue(ids.contains(activity.id), activity.id)
            XCTAssertNotNil(PracticeCatalog.screen(activity.id), activity.id)
            XCTAssertNotNil(PracticeCatalog.names()[activity.id], activity.id)
        }
    }

    /// Study a season of long days with the real content, finishing every step, and see what was met.
    @MainActor
    private func season(_ goal: LearningPathwayID, _ level: CEFRLevel, days: Int, begun: [String] = []) async throws -> (kinds: Set<StudyItem.Kind>, activities: Set<String>) {
        let catalog = try BundledContentLoader().loadCatalog()
        var progress = UserProgressSnapshot(), kinds = Set<StudyItem.Kind>(), activities = Set<String>(), yesterday = Set<String>()
        for id in begun { progress.knowledgeStates[Activity.resultID(id)] = KnowledgeState(itemID: id, successes: 1, lastReviewedAt: day(-10)) }
        for number in 0..<days {
            let now = day(Double(number)), light = number % 7 == 6
            var input = DayPlanner.Input(minutes: 180, level: level, kind: light ? .review : .study, progress: progress, dueWords: 20)
            input.now = now
            input.goal = goal
            input.canCall = true
            input.yesterday = yesterday
            input.openMistakes = 4
            input.lessons = DayPlanStore.nextLessons(catalog, progress, level: level, limit: 5, places: [:])
            input.library = await StudyPlanEngine.library(progress: progress, cards: [], level: level, goal: goal, now: now)
            let steps = DayPlanner.plan(input).steps
            for step in steps {
                kinds.insert(step.item.kind)
                if [.activity, .game].contains(step.item.kind) { activities.insert(step.item.id) }
                if step.item.kind == .lesson { progress.lessons[step.item.id] = lesson(step.item.id, on: now) }
                progress.knowledgeStates[step.item.resultID] = KnowledgeState(itemID: step.item.resultID, successes: 1, lastReviewedAt: now)
                if step.item.isFromLibrary {
                    progress.practiceSessions.insert(PracticeSessionRecord(id: UUID().uuidString, domain: step.item.skill, sourceID: step.item.resultID, titleAr: "", level: level, score: 0.8,
                                                                           minutes: step.item.minutes, createdAt: now, details: []), at: 0)
                }
            }
            yesterday = Set(steps.map(\.item.kind.rawValue))
        }
        return (kinds, activities)
    }

    @MainActor
    func testASeasonOfDaysMeetsTheWholeApp() async throws {
        let met = try await season(.careerEnglish, .a2, days: 56, begun: ["echo", "braille"])
        let expected: Set<StudyItem.Kind> = [.review, .lesson, .mistakes, .tutor, .recall, .grammar, .contrast, .produce, .writing, .article, .situation, .episode, .part, .career, .mission,
                                             .drill, .talk, .words, .phrases, .scenario, .story, .sound, .rhythm, .interview, .activity, .game]
        XCTAssertTrue(met.kinds.isSuperset(of: expected), "never chosen: \(expected.subtracting(met.kinds).map(\.rawValue).sorted())")
        let wanted = Set(Activity.all.map(\.id)).subtracting(["step-practice"])
        XCTAssertTrue(met.activities.isSuperset(of: wanted), "never chosen: \(wanted.subtracting(met.activities).sorted())")
    }

    @MainActor
    func testTheGoalBringsItsOwnPractice() async throws {
        let step = try await season(.stepMastery, .b1, days: 14)
        XCTAssertTrue(step.activities.contains("step-practice"))
        XCTAssertFalse(step.kinds.contains(.interview))
        let plain = try await season(.foundations, .b1, days: 14)
        XCTAssertFalse(plain.activities.contains("step-practice"))
        XCTAssertFalse(plain.activities.contains("braille"), "offered only after the learner has tried it")
        XCTAssertGreaterThan(GoalFocus.weights(.dailyFluency)[.speaking] ?? 0, 1)
    }

    @MainActor
    func testWhatNeedsTheServerIsLeftOutWithoutIt() async throws {
        let names = PracticeCatalog.names()
        let items = Activity.open(progress: UserProgressSnapshot(), level: .b1, goal: .foundations, names: names, now: .now)
        XCTAssertTrue(items.contains { $0.id == "news" })
        let offline = items.filter { !Activity.needsServer($0) }
        XCTAssertTrue(offline.contains { $0.id == "dictation" })
        XCTAssertFalse(offline.contains { ["news", "voice", "tutor", "writing", "daily-episode", "story-adventure"].contains($0.id) })
        XCTAssertFalse(Activity.open(progress: UserProgressSnapshot(), level: .a0, goal: .foundations, names: names, now: .now).contains { $0.id == "writing" })
    }

    func testAnActivityComesBackAfterItsOwnRest() {
        var progress = UserProgressSnapshot()
        let now = Date.now
        progress.knowledgeStates[Activity.resultID("dictation")] = KnowledgeState(itemID: "x", successes: 1, lastReviewedAt: now)
        func open(_ days: Double) -> Bool {
            Activity.open(progress: progress, level: .a2, goal: .foundations, names: [:], now: now.addingTimeInterval(days * 86_400)).contains { $0.id == "dictation" }
        }
        XCTAssertFalse(open(1))
        XCTAssertTrue(open(4))
        let item = item("dictation", .activity, .listening, 5)
        XCTAssertTrue(StudyPlanEngine.isDone(item, progress: progress, dueWords: 0, reviewedToday: 0, now: now))
        XCTAssertFalse(StudyPlanEngine.isDone(item, progress: progress, dueWords: 0, reviewedToday: 0, now: now.addingTimeInterval(2 * 86_400)))
    }

    func testWhatIsLookedUpIsRememberedOnce() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "asked-\(UUID().uuidString)"))
        for word in ["used to", "although", "Used to", " "] { AskedAbout.add(word, defaults) }
        XCTAssertEqual(AskedAbout.all(defaults), ["Used to", "although"])
    }

    func testAHalfFinishedDayIsWhatTheReminderSpeaksOf() {
        var context = ReminderPlanner.Context(hour: 23, minute: 59, studiedToday: false, streak: 5, dueReviews: 0, openMistakes: 0, nextLessonTitle: nil)
        context.minutesLeft = 12
        let morning = Calendar.current.startOfDay(for: .now).addingTimeInterval(8 * 3_600)
        let plan = ReminderPlanner.plan(context, now: morning)
        XCTAssertEqual(plan.first?.body.contains("12"), true)
        XCTAssertNotEqual(plan.dropFirst().first?.body.contains("12"), true)
    }

    /// Ten minutes a day is enough to meet more than lessons.
    func testShortDaysMeetTheRestOfTheAppToo() {
        var others = Set<StudyItem.Kind>(), lessons = 0, waited: [DayRule: Int] = [:]
        for number in 0..<21 {
            var value = input(10)
            value.now = day(Double(number))
            value.waited = waited
            let decision = DayPlanner.decide(value), steps = decision.steps
            waited = Dictionary(uniqueKeysWithValues: decision.passedOver.map { ($0, (waited[$0] ?? 0) + 1) })
            XCTAssertLessThanOrEqual(steps.reduce(0) { $0 + $1.item.minutes }, 16)
            if steps.contains(where: { $0.item.kind == .lesson }) { lessons += 1 }
            others.formUnion(steps.map(\.item.kind).filter { ![.review, .lesson, .say].contains($0) })
        }
        XCTAssertGreaterThanOrEqual(lessons, 14, "most days still have their lesson")
        XCTAssertLessThan(lessons, 21)
        XCTAssertFalse(others.isEmpty)
        var middle = input(10)
        middle.waited = [.breadth: 20]
        middle.lessons[0].part = 2
        for number in 0..<3 { middle.now = day(Double(number)); XCTAssertTrue(DayPlanner.plan(middle).steps.contains { $0.item.kind == .lesson }, "a lesson that is half done is finished first") }
    }

    func testNoUnitIsSkippedOnWordsAlone() throws {
        for level in try BundledContentLoader().loadCatalog().levels {
            for unit in level.units {
                let sentences = UnitMastery.sentences(for: unit, attempt: 1)
                guard let first = sentences.first else { XCTFail("no sentence in \(unit.id)"); continue }
                XCTAssertEqual(Set(sentences.map(\.id)).count, sentences.count, unit.id)
                XCTAssertTrue(sentences.allSatisfy { $0.isCorrect($0.answer) && !$0.isCorrect("") }, unit.id)
                XCTAssertEqual(UnitMastery.lessons(teaching: [first.answer], in: unit).isEmpty, false, unit.id)
            }
        }
    }

    func testTheExamPlanFollowsTheCoachToo() throws {
        var value = input(90)
        let guide = try guide()
        value.library.append(item("g-a1-02", .grammar, .grammar, 15))
        value.library += guide.items(value.progress)
        value.coach = guide
        let exam = ["listening", "reading", "writing", "correction"].map { DayStep(item: item($0, .exam, .grammar, 22), reason: StepReason(kind: .exam), block: 0) }
        let steps = DayPlanner.joined(exam, value)
        XCTAssertTrue(steps.contains { $0.item.kind == .made })
        XCTAssertTrue(steps.contains { $0.item.id == "g-a1-02" })
        XCTAssertTrue(steps.contains { $0.item.id == "writing" }, "the exam's own practice stays")
        XCTAssertEqual(Set(steps.map(\.id)).count, steps.count)
    }

    // MARK: - The guide and the legal documents

    func testEveryPictureOfTheGuideExists() {
        for picture in GuidePicture.allCases {
            for english in [false, true] {
                XCTAssertNotNil(UIImage(named: picture.asset(english: english)), picture.asset(english: english))
            }
            XCTAssertFalse(picture.summary.isEmpty)
        }
    }

    func testLegalDocumentsAreNumberedAndNameNoHost() {
        for document in [LegalDocuments.privacy, LegalDocuments.terms, LegalDocuments.accessibility] {
            for (index, section) in document.enumerated() {
                XCTAssertTrue(section.title.hasPrefix("\(index + 1). "), section.title)
                XCTAssertFalse(section.paragraphs.isEmpty)
                XCTAssertFalse(section.paragraphs.contains { $0.contains("هولندا") || $0.contains("Gemini") })
            }
        }
    }

    func testAnArabicLineThatBeginsInEnglishStillRunsFromTheRight() {
        XCTAssertEqual(ArabicInterfaceCopy.anchored("STEP والمقابلات"), "\u{200F}STEP والمقابلات")
        XCTAssertEqual(ArabicInterfaceCopy.anchored("6.0 في IELTS"), "6.0 في IELTS")
        XCTAssertEqual(ArabicInterfaceCopy.anchored("Listening"), "Listening")
    }

    func testTheEstimateFollowsALearnerWhoStartedHigher() throws {
        let catalog = try BundledContentLoader().loadCatalog()
        let lessons = try XCTUnwrap(catalog.levels.first { $0.level == .a2 }).units.flatMap(\.lessons)
        var progress = UserProgressSnapshot()
        for item in lessons.prefix(4) { progress.lessons[item.id] = lesson(item.id, on: day(0)) }
        XCTAssertEqual(SkillsDashboardEngine.estimate(catalog: catalog, progress: progress, selectedLevel: .a2).level, .a0, "four lessons are not enough")
        progress.lessons[lessons[4].id] = lesson(lessons[4].id, on: day(1))
        XCTAssertEqual(SkillsDashboardEngine.estimate(catalog: catalog, progress: progress, selectedLevel: .a2).level, .a2)
        progress.lessons = [:]
        progress.testedOutLevels = [.a0, .a1]
        XCTAssertEqual(SkillsDashboardEngine.estimate(catalog: catalog, progress: progress, selectedLevel: .a0).level, .a2)
    }
}
