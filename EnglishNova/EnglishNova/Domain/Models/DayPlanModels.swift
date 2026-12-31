import Foundation

/// Why a step is in the day. Said to the learner as it is, so it is always the true reason.
struct StepReason: Codable, Hashable {
    enum Kind: String, Codable {
        case due, nextLesson, firstHalf, secondHalf, target, mistakes, check, lessonReview
        case weakest, rested, untried, balance, returning, words, daily, recall, tutor, light, added, chosen, exam
        /// The way through the course, and what the learner's coach decided (`detail` is the coach's own sentence).
        case challenge, project, levelTest, measure, coach, stepTest
    }
    var kind: Kind
    var count = 0
    /// A skill or a target topic, by its raw value.
    var detail = ""

    var text: String {
        let skill = AdvancedSkillDomain(rawValue: detail)?.titleAr ?? ""
        let number = "\(count)"
        switch kind {
        case .due: return LfE("%@ كلمة حان وقتها. نبدأ بها قبل أن تُنسى.", "%@ words are due. They come first, before they are forgotten.", number)
        case .nextLesson: return LE("هذا درسك التالي في المسار.", "This is your next lesson on the path.")
        case .firstHalf: return LE("نصف الدرس اليوم، ونصفه الثاني في يومك القادم.", "Half of the lesson today, and the other half on your next day.")
        case .secondHalf: return LE("نكمل الدرس من حيث توقفت.", "We go on with the lesson from where you stopped.")
        case .target:
            return LfE("اخترناها لأنك أخطأت في %@ %@ مرات. يبقى هدفًا لك حتى تنجح فيه في يومين مختلفين.",
                       "Chosen because you slipped on %@ %@ times. It stays your goal until you get it right on two different days.",
                       TargetTopic(rawValue: detail)?.title ?? detail, number)
        case .mistakes: return LfE("عندك %@ أسئلة أخطأت فيها من قبل. تعود إليك حتى تتقنها.", "You have %@ items you missed before. They come back until you master them.", number)
        case .check: return LE("تعلمت هذا قبل أيام. نتأكد أنه ثبت.", "You learned this days ago. We make sure it stayed.")
        case .lessonReview: return LE("أنهيت هذا الدرس من قبل، وحان وقت تثبيته.", "You finished this lesson before, and it is time to fix it in memory.")
        case .weakest: return LfE("%@ أكثر ما تحتاجه الآن: متوسط نتائجك فيها %@ من 100.", "%@ is what you need most now: your average there is %@ out of 100.", skill, number)
        case .rested: return LfE("مرّ %@ يومًا دون تدريب على %@.", "It has been %@ days since you practised %@.", number, skill)
        case .untried: return LfE("لم تتدرب على %@ بعد، ونحتاج أن نعرف مستواك فيها.", "You haven't practised %@ yet, and we need to see where you are.", skill)
        case .balance: return LfE("ليأخذ جانب %@ نصيبه من يومك.", "So %@ gets its share of your day.", skill)
        case .returning: return LfE("تلقى فيها %@ من الكلمات التي تتعلمها.", "You will meet %@ of the words you are learning.", number)
        case .words: return LE("كلمات جديدة بعدد يناسب وقتك، لتبقى في ذاكرتك.", "New words, as many as your time allows, so they stay.")
        case .daily: return LE("نتكلم كل يوم، ولو دقيقتين. الكلام لا يأتي إلا بالكلام.", "We speak every day, even for two minutes. Speaking only comes from speaking.")
        case .recall: return LE("اكتب ما تعلمته اليوم دون أن تنظر. هكذا يثبت.", "Write what you learned today without looking. That is how it stays.")
        case .tutor: return LE("استعمل ما تعلمته اليوم في كلام حقيقي مع مدرّسك.", "Use what you learned today in real talk with your tutor.")
        case .light: return LE("شيء ممتع وخفيف ليوم المراجعة.", "Something light and enjoyable for review day.")
        case .added: return LfE("إضافة طلبتها. اخترنا لها %@.", "The extra step you asked for. We chose %@.", skill)
        case .chosen: return LE("اخترناها بدل الخطوة التي غيّرتها، وللمهارة نفسها.", "Chosen in place of the step you changed, for the same skill.")
        case .exam: return LE("من خطة IELTS اليومية.", "From the daily IELTS plan.")
        case .challenge:
            return LfE("نتائجك ممتازة. إن أجبت عن 90 بالمئة تجاوزت دروس هذه الوحدة، وعددها %@.", "Your results are excellent. Get 90 percent right and you skip this unit's lessons: %@ of them.", number)
        case .project:
            return LfE("أنهيت دروس مستواك. بقي من مشروعه %@، ونكتفي بواحدة في اليوم.", "You finished your level's lessons. What is left of its project: %@. One a day is enough.",
                       LE(ArabicCount.phrase(count, one: "مهمة", two: "مهمتان", few: "مهام", many: "مهمة"), count == 1 ? "1 task" : "\(count) tasks"))
        case .levelTest: return LfE("أنهيت دروس %@. هذا الاختبار يقرر انتقالك إلى المستوى التالي.", "You finished the lessons of %@. This test decides whether you move up.", detail)
        case .measure: return LfE("مرّ %@ يومًا على آخر قياس لمستواك. نقيس من جديد لتعرف ما تغيّر، ولتبقى أيامك مناسبة لك.", "It has been %@ days since your level was measured. We measure again so you hear what changed and your days still suit you.", number)
        case .coach: return detail
        case .stepTest: return LE("نموذج كامل كل ثلاثة أسابيع يخبرك أين وصلت في STEP.", "A full test every three weeks tells you how far you are in STEP.")
        }
    }
}

struct DayStep: Codable, Hashable, Identifiable {
    var item: StudyItem
    var reason: StepReason
    /// Long days are divided, with a rest between one block and the next.
    var block: Int
    var id: String { item.key }
}

enum DayFeedback: String, Codable, CaseIterable, Identifiable {
    case easy, right, hard
    var id: String { rawValue }
    var title: String {
        switch self {
        case .easy: return LE("سهل", "Easy")
        case .right: return LE("مناسب", "Just right")
        case .hard: return LE("صعب", "Hard")
        }
    }
}

/// One learner's day: what to do, in order, and how far it got.
struct DayPlan: Codable, Equatable {
    enum Kind: String, Codable {
        case study
        /// Once a week: review, mistakes and light listening. Nothing new.
        case review
        case rest
        /// The first day after several days away.
        case comeback
        /// The learner said today is hard.
        case short
    }
    enum Place: Equatable { case step(DayStep), rest(minutes: Int, block: Int), finished }

    var day: String
    var kind: Kind
    /// The daily time in the settings when it was made. Another time means another plan.
    var goal: Int
    var level: String
    var steps: [DayStep]
    /// Minutes of rest after each block, except the last.
    var breaks: [Int] = []
    var done: Set<String> = []
    var skipped: Set<String> = []
    /// Steps the learner changed for others. Not offered again today.
    var rejected: Set<String> = []
    var rested: Set<Int> = []
    var feedback: DayFeedback?
    /// Study on a day off, because the learner asked for it.
    var asked = false
    /// The coach's advice it was made with.
    var coach: String?
    var updatedAt = Date.now

    var isExam: Bool { steps.contains { $0.item.kind == .exam } }
    func isOver(_ step: DayStep) -> Bool { done.contains(step.id) || skipped.contains(step.id) }
    var minutes: Int { steps.reduce(0) { $0 + $1.item.minutes } }
    var minutesLeft: Int { steps.filter { !isOver($0) }.reduce(0) { $0 + $1.item.minutes } }
    var doneCount: Int { steps.filter { done.contains($0.id) }.count }
    var started: Bool { !done.isEmpty || !skipped.isEmpty }
    var isFinished: Bool { !steps.isEmpty && steps.allSatisfy(isOver) }
    var next: DayStep? { steps.first { !isOver($0) } }
    var progress: Double { steps.isEmpty ? 0 : Double(steps.filter(isOver).count) / Double(steps.count) }
    func number(of step: DayStep) -> Int { (steps.firstIndex { $0.id == step.id } ?? 0) + 1 }

    /// What comes now. A rest is offered only after the learner has worked in the block before it.
    var place: Place {
        guard let next else { return .finished }
        let before = next.block - 1
        if before >= 0, breaks.indices.contains(before), breaks[before] > 0, !rested.contains(before),
           steps.contains(where: { $0.block == before && done.contains($0.id) }),
           !steps.contains(where: { $0.block == next.block && isOver($0) }) {
            return .rest(minutes: breaks[before], block: before)
        }
        return .step(next)
    }

    /// The same day from another device: whatever is finished there is finished here.
    func merged(with other: DayPlan) -> DayPlan {
        guard other.day == day, other.goal == goal, other.level == level else { return self }
        var result = other.updatedAt > updatedAt ? other : self
        let ids = Set(result.steps.map(\.id))
        result.done = done.union(other.done).intersection(ids)
        result.skipped = skipped.union(other.skipped).intersection(ids).subtracting(result.done)
        result.rested = rested.union(other.rested)
        result.rejected = rejected.union(other.rejected)
        result.feedback = result.feedback ?? feedback ?? other.feedback
        result.updatedAt = max(updatedAt, other.updatedAt)
        return result
    }
}

/// How the last weeks went. The days ahead follow it.
struct PlanMemory: Codable, Equatable {
    struct Day: Codable, Equatable {
        var day: String
        var kind: DayPlan.Kind
        var steps: Int
        var done: Int
        var feedback: DayFeedback?
        /// The average result of the day, when something was measured.
        var score: Double?
        var activities: [String] = []
    }

    static let kept = 60
    private(set) var days: [Day] = []
    /// Levels finished and left behind. The learner is moved out of each of them once.
    private(set) var moved: [String]?

    mutating func move(from level: String) { moved = Array(Set(moved ?? []).union([level])).sorted() }

    mutating func record(_ day: Day) {
        days.removeAll { $0.day == day.day }
        days.append(day)
        days = Array(days.sorted { $0.day < $1.day }.suffix(Self.kept))
    }

    /// From -2 (less new work) to 2 (more). What the learner says counts first; without it, the results do.
    var load: Int {
        var load = 0, high = 0
        for day in days {
            var change = 0
            switch day.feedback {
            case .easy: change = 1
            case .hard: change = -1
            case .right: high = 0
            case nil:
                let score = day.score ?? 0.7
                if day.done > 0, day.done == day.steps, score >= 0.85 { high += 1 } else { high = 0 }
                if high == 3 { change = 1; high = 0 }
                if day.score != nil, score < 0.55 { change = -1 }
            }
            load = min(2, max(-2, load + change))
        }
        return load
    }

    func activities(on day: String) -> Set<String> { Set(days.first { $0.day == day }?.activities ?? []) }

    /// Days recorded on another device are kept, and for the same day the one with more work.
    func merged(with other: PlanMemory) -> PlanMemory {
        var result = self
        for day in other.days {
            let mine = days.first { $0.day == day.day }
            if mine == nil || (mine?.done ?? 0) < day.done { result.record(day) }
        }
        for level in other.moved ?? [] { result.move(from: level) }
        return result
    }
}

/// The learner's week: study days, one day of review, and rest.
struct StudyWeek: Equatable {
    enum Day: Equatable { case study, review, rest }
    /// Calendar weekdays: 1 is Sunday, 7 is Saturday.
    var days: Set<Int>
    var review: Int?

    func kind(of date: Date, calendar: Calendar = .current) -> Day {
        let weekday = calendar.component(.weekday, from: date)
        if weekday == review { return .review }
        return days.contains(weekday) ? .study : .rest
    }

    /// A day that was never promised does not break a streak.
    func isFree(_ date: Date, calendar: Calendar = .current) -> Bool { !days.contains(calendar.component(.weekday, from: date)) }

    /// A sensible week for a number of days. Friday rests first, then Saturday.
    static func standardDays(_ count: Int) -> Set<Int> {
        switch count {
        case ...3: return [1, 3, 5]
        case 4: return [1, 2, 4, 5]
        case 5: return [1, 2, 3, 4, 5]
        case 6: return [1, 2, 3, 4, 5, 7]
        default: return [1, 2, 3, 4, 5, 6, 7]
        }
    }

    /// From five days a week, one lighter day: inside six or seven study days, or next to five.
    static func standardReview(_ days: Set<Int>) -> Int? {
        guard days.count >= 5 else { return nil }
        if days.count == 5 { return [7, 6, 1, 2, 3, 4, 5].first { !days.contains($0) } }
        return [7, 6, 5, 4, 3, 2, 1].first { days.contains($0) }
    }

    static func name(_ weekday: Int) -> String {
        [LE("الأحد", "Sunday"), LE("الإثنين", "Monday"), LE("الثلاثاء", "Tuesday"), LE("الأربعاء", "Wednesday"),
         LE("الخميس", "Thursday"), LE("الجمعة", "Friday"), LE("السبت", "Saturday")][min(7, max(1, weekday)) - 1]
    }
}
