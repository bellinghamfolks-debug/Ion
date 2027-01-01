import Foundation

/// What the next three months look like if the learner goes on as now: the week, the month, and the way to the next level.
/// Made from the learner's own pace. It is a forecast, it says so, and it changes with every day of study.
struct RoadAhead: Equatable {
    enum Span: Int, CaseIterable { case week, month, quarter }

    struct Stop: Equatable, Identifiable {
        enum Kind: Equatable {
            case lessons(Int)
            case unit(ar: String, en: String)
            case words(Int)
            case rules(Int)
            case review(weekday: Int)
            case measure
            case project(String)
            case levelTest(String)
            case level(String, part: Double)
        }
        let span: Span
        let kind: Kind
        let date: Date?
        /// Under a pace somewhat slower than now. A single date would promise more than anyone can know.
        var latest: Date?
        var id: String { "\(span.rawValue)-\(kind)" }
    }

    let lessonsPerWeek: Double
    /// From what was really done, or only from the time chosen in the settings.
    let isMeasured: Bool
    let stops: [Stop]

    /// Lessons a day of this length usually holds.
    static func planned(minutes: Int, days: Int) -> Double {
        let daily = minutes < 15 ? 0.4 : (minutes < 25 ? 0.7 : (minutes < 180 ? 1 : 2))
        return daily * Double(max(1, days))
    }

    /// About how long a level of sixty lessons takes: "نحو" always stands before it. Days of review teach nothing new, so they don't count.
    static func levelTime(minutes: Int, days: Set<Int>, lessons: Int = 60) -> String {
        let studied = days.subtracting(StudyWeek.standardReview(days).map { [$0] } ?? []).count
        let months = max(1, Int((Double(lessons) / planned(minutes: minutes, days: studied) * 7 / 30.4).rounded()))
        return LE(ArabicCount.phrase(months, one: "شهر", two: "شهرين", few: "أشهر", many: "شهرًا"), months == 1 ? "a month" : "\(months) months")
    }

    static func make(course: CourseLevel?, progress: UserProgressSnapshot, cards: [ReviewCard], rules: [String], week: StudyWeek, minutes: Int, now: Date = .now) -> RoadAhead {
        let recent = progress.lessons.values.filter { now.timeIntervalSince($0.completedAt ?? .distantPast) < 28 * 86_400 }.count
        let first = progress.lessons.values.compactMap(\.completedAt).min() ?? now
        let weeks = min(4, max(1, now.timeIntervalSince(first) / (7 * 86_400)))
        let studied = week.days.subtracting(week.review.map { [$0] } ?? []).count
        let isMeasured = recent >= 3
        let pace = isMeasured ? Double(recent) / weeks : planned(minutes: minutes, days: studied)
        var stops: [Stop] = []
        func after(_ days: Double) -> Date { now.addingTimeInterval(days * 86_400) }
        // The pace itself is uncertain, the more so the fewer lessons it is taken from.
        let doubt = 1 / max(1, Double(isMeasured ? recent : 4).squareRoot())
        func add(_ kind: Stop.Kind, in days: Double, uncertain: Bool = true) {
            let span: Span = days <= 7 ? .week : (days <= 31 ? .month : .quarter)
            guard days <= 92 else { return }
            stops.append(Stop(span: span, kind: kind, date: after(days), latest: uncertain && days * doubt >= 4 ? after(days * (1 + min(0.6, doubt))) : nil))
        }

        let units = course?.units ?? [], left = units.flatMap(\.lessons).filter { !Journey.isOver($0, progress) }
        if !left.isEmpty {
            stops.append(Stop(span: .week, kind: .lessons(min(left.count, max(1, Int(pace.rounded())))), date: nil))
            var count = 0
            for unit in units {
                let open = unit.lessons.filter { !Journey.isOver($0, progress) }.count
                guard open > 0 else { continue }
                count += open
                let days = Double(count) / max(0.3, pace) * 7
                // Every unit of the next month, then only the level itself.
                if days <= 31 { add(.unit(ar: unit.titleAr, en: unit.titleEn), in: days) }
            }
            let end = Double(left.count) / max(0.3, pace) * 7, level = course?.level ?? .a1
            if end <= 92 {
                if level != .a0 {
                    add(.project(level.rawValue), in: end)
                    add(.levelTest(level.rawValue), in: end + 4)
                }
            } else {
                let share = Double(units.flatMap(\.lessons).count - left.count) + pace * 13
                stops.append(Stop(span: .quarter, kind: .level(level.rawValue, part: min(1, share / Double(max(1, units.flatMap(\.lessons).count)))), date: after(91)))
            }
        }
        let due = cards.filter { $0.dueDate <= after(7) && $0.lastReviewedAt != nil }.count
        if due > 0 { stops.append(Stop(span: .week, kind: .words(due), date: nil)) }
        if let review = week.review { stops.append(Stop(span: .week, kind: .review(weekday: review), date: nil)) }
        let states = progress.knowledgeStates
        for (span, days) in [(Span.week, 7.0), (.month, 31.0)] {
            let count = rules.filter { rule in
                let id = LibraryBookmarks.knowledgeID(rule)
                return DelayedMastery.stage(id, in: states, now: after(days)).isAsked && (span == .week || !DelayedMastery.stage(id, in: states, now: after(7)).isAsked)
            }.count
            if count > 0 { stops.append(Stop(span: span, kind: .rules(count), date: nil)) }
        }
        if let since = ProgressMeasure.daysSinceLast(progress, now: now) { add(.measure, in: Double(max(0, ProgressMeasure.interval - since)), uncertain: false) }
        return RoadAhead(lessonsPerWeek: pace, isMeasured: isMeasured,
                         stops: stops.enumerated().sorted { ($0.element.span.rawValue, $0.element.date ?? .distantPast, $0.offset) < ($1.element.span.rawValue, $1.element.date ?? .distantPast, $1.offset) }.map(\.element))
    }
}
