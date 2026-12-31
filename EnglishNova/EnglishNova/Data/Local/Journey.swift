import Foundation

/// The way from the first lesson to the end of the course: units a learner already knows are tested instead of taught, and each level
/// ends with a project and a test that decide the next one. Rules on the phone: no internet needed, no cost, and nobody has to ask.
enum Journey {
    struct Place: Equatable {
        /// The next big step, for the day's plan.
        var step: DayStep?
        /// The level the learner has earned.
        var move: CEFRLevel?
        /// False when the lessons go on although two tests, weeks apart, said "not yet". The level itself is not called mastered.
        var isProven = true
        /// The whole course is behind them.
        var isComplete = false
    }

    /// Passing a unit's test at this mark before studying it: its lessons are not needed.
    static let skipMark = 0.9
    static let projectParts = ["call", "story", "writing"]
    static let testMinutes = 20
    /// Days of practice between a test that said "not yet" and the next one.
    static let waitDays = 14
    /// The project waits this long for the learner. After that the test comes without it.
    static let projectDays = 10

    static func skipID(_ lessonID: String) -> String { UserProgressSnapshot.skipID(lessonID) }

    static func isOver(_ lesson: Lesson, _ progress: UserProgressSnapshot) -> Bool { progress.isOver(lesson.id) }

    static func projectID(_ level: CEFRLevel, _ part: String) -> String { "project:\(level.rawValue)-\(part)" }

    static func partsLeft(_ level: CEFRLevel, _ progress: UserProgressSnapshot) -> Int {
        projectParts.filter { progress.knowledgeStates[projectID(level, $0)] == nil }.count
    }

    /// `moved`: levels already left behind once. Whoever goes back to one by choice is not sent away again.
    /// `tested`: the level test was a step of today's plan and is done.
    static func place(level: CourseLevel?, progress: UserProgressSnapshot, moved: Set<String> = [], canCall: Bool = false, coachSaysReady: Bool = false,
                      tested: Bool = false, now: Date = .now) -> Place {
        guard let course = level else { return Place() }
        let level = course.level, path = course.units.flatMap(\.lessons)
        guard !path.isEmpty else { return Place() }
        let left = path.filter { !isOver($0, progress) }
        let here = AdaptivePlacementEngine.index(of: level)

        guard left.isEmpty else {
            // Measured in the middle of a level and already above it.
            if tested, let last = progress.placementHistory.last, last.confidence >= 0.5, !moved.contains(level.rawValue),
               AdaptivePlacementEngine.index(of: last.level) > here, left.count * 2 <= path.count { return Place(move: last.level) }
            if ProgressMeasure.isDue(progress, now: now) { return Place(step: test(level, .measure, count: ProgressMeasure.daysSinceLast(progress, now: now) ?? 0)) }
            return Place(step: challenge(course, progress, coachSaysReady: coachSaysReady))
        }

        if moved.contains(level.rawValue) { return Place(isComplete: level == .c1) }
        guard let next = CEFRLevel.allCases.dropFirst(here + 1).first ?? (level == .c1 ? CEFRLevel.c1 : nil) else { return Place() }
        // Letters and first words need no test: the first real level begins.
        if level == .a0 { return Place(move: next) }
        let finished = path.compactMap { progress.lessons[$0.id]?.completedAt ?? progress.knowledgeStates[skipID($0.id)]?.lastReviewedAt }.max() ?? now
        let tests = progress.placementHistory.filter { $0.date > finished }
        guard let last = tests.last else {
            let parts = partsLeft(level, progress)
            if parts > 0, canCall, now.timeIntervalSince(finished) < Double(projectDays) * 86_400 {
                let item = StudyItem(id: level.rawValue, kind: .project, skill: .speaking, level: level.rawValue, title: "\(level.rawValue) project: one task",
                                     titleAr: "مشروع المستوى \(level.rawValue): مهمة واحدة", minutes: 10)
                return Place(step: DayStep(item: item, reason: StepReason(kind: .project, count: parts), block: 0))
            }
            return Place(step: test(level, .levelTest))
        }
        if level == .c1 { return Place(move: .c1, isComplete: true) }
        let measured = AdaptivePlacementEngine.index(of: last.level)
        if measured > here { return Place(move: last.level) }
        // The upper half of the level, or a second try after more practice: nobody is held back for ever.
        if last.ability >= Double(here) + 0.2 { return Place(move: next) }
        if tests.count >= 2 { return Place(move: next, isProven: false) }
        return now.timeIntervalSince(last.date) >= Double(waitDays) * 86_400 ? Place(step: test(level, .levelTest)) : Place()
    }

    private static func test(_ level: CEFRLevel, _ reason: StepReason.Kind, count: Int = 0) -> DayStep {
        DayStep(item: StudyItem(id: level.rawValue, kind: .levelTest, skill: .grammar, level: level.rawValue, title: "Your level test", titleAr: "اختبار مستواك", minutes: testMinutes),
                reason: StepReason(kind: reason, count: count, detail: level.rawValue), block: 0)
    }

    /// The next unit hasn't been touched, and the last lessons were nearly perfect the first time, or the coach is sure.
    private static func challenge(_ course: CourseLevel, _ progress: UserProgressSnapshot, coachSaysReady: Bool) -> DayStep? {
        guard let unit = course.units.first(where: { unit in unit.lessons.contains { !isOver($0, progress) } }), unit.lessons.count >= 2,
              unit.lessons.allSatisfy({ progress.lessons[$0.id] == nil && !isOver($0, progress) }),
              progress.knowledgeStates[UnitMastery.knowledgeID(unit)] == nil else { return nil }
        let recent = progress.lessons.values.filter { $0.completedAt != nil }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }.prefix(4)
        let perfect = recent.count == 4 && recent.allSatisfy { $0.bestScore >= 0.95 && $0.attempts <= 1 }
        guard perfect || (coachSaysReady && recent.count >= 2) else { return nil }
        let item = StudyItem(id: unit.id, kind: .unitTest, skill: .vocabulary, level: course.level.rawValue, title: "Do you know this unit? \(unit.titleEn)",
                             titleAr: "هل تعرف هذه الوحدة؟ \(unit.titleAr)", minutes: 8)
        return DayStep(item: item, reason: StepReason(kind: .challenge, count: unit.lessons.count), block: 0)
    }
}

/// What the learner hasn't been told yet: they moved to a new level, or finished the course.
enum JourneyNews {
    static let key = "journey.news", finished = "finished"
    /// After the level: the lessons went on, and the level behind them is still to be proved.
    static let notYet = "?"
}
