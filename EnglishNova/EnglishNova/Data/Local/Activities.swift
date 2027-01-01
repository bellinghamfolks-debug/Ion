import Foundation

/// Practice that is a screen rather than a piece of the course: a dictation round, a game, a written chat.
/// The day can choose every one of them, and every one of them reports back. The ids are those of `PracticeCatalog`.
struct Activity {
    enum When: Equatable {
        case always
        /// Only for learners with one of these goals.
        case goal(Set<LearningPathwayID>)
        /// Needs something not everyone has (earphones, a braille display): offered once the learner has used it.
        case begun
    }

    let id: String
    let skill: AdvancedSkillDomain
    let minutes: Int
    /// Days before it may come back.
    let every: Double
    var from: CEFRLevel = .a0
    var needsServer = false
    /// Light and enjoyable: for the review day, and whenever a day has room for it.
    var isFun = false
    var when: When = .always

    static let all: [Activity] = [
        Activity(id: "dictation", skill: .listening, minutes: 5, every: 4, from: .a1),
        Activity(id: "listening", skill: .listening, minutes: 6, every: 5, from: .a1),
        Activity(id: "skills-listening", skill: .listening, minutes: 8, every: 5, from: .a1),
        Activity(id: "audio-lessons", skill: .listening, minutes: 8, every: 7),
        Activity(id: "daily-episode", skill: .listening, minutes: 9, every: 7, from: .a1, needsServer: true),
        Activity(id: "skills-reading", skill: .reading, minutes: 8, every: 5, from: .a1),
        Activity(id: "news", skill: .reading, minutes: 8, every: 7, from: .a2, needsServer: true),
        Activity(id: "braille", skill: .reading, minutes: 6, every: 3, when: .begun),
        Activity(id: "shadowing", skill: .speaking, minutes: 7, every: 4),
        Activity(id: "pronunciation", skill: .speaking, minutes: 4, every: 7),
        Activity(id: "echo", skill: .speaking, minutes: 6, every: 6, from: .a1, needsServer: true, when: .begun),
        Activity(id: "voice", skill: .speaking, minutes: 10, every: 6, needsServer: true),
        Activity(id: "voice-diary", skill: .speaking, minutes: 4, every: 28, from: .a1),
        Activity(id: "tutor", skill: .writing, minutes: 8, every: 6, from: .a1, needsServer: true),
        Activity(id: "writing", skill: .writing, minutes: 10, every: 5, from: .a2, needsServer: true),
        Activity(id: "writing-studio", skill: .writing, minutes: 12, every: 7, from: .a2),
        Activity(id: "sentences", skill: .writing, minutes: 5, every: 4),
        Activity(id: "step-practice", skill: .grammar, minutes: 8, every: 2, from: .a1, when: .goal([.stepMastery])),
        Activity(id: "games", skill: .vocabulary, minutes: 5, every: 2, isFun: true),
        Activity(id: "five", skill: .vocabulary, minutes: 5, every: 4, isFun: true),
        Activity(id: "story-adventure", skill: .listening, minutes: 10, every: 14, from: .a1, needsServer: true, isFun: true)
    ]

    static func find(_ id: String) -> Activity? { all.first { $0.id == id } }

    static func needsServer(_ item: StudyItem) -> Bool {
        item.kind == .talk || ([.activity, .game].contains(item.kind) && find(item.id)?.needsServer == true)
    }

    static func resultID(_ id: String) -> String { LibraryBookmarks.knowledgeID("activity-" + id) }

    /// What is open today, the longest untouched first.
    static func open(progress: UserProgressSnapshot, level: CEFRLevel, goal: LearningPathwayID, names: [String: String], now: Date) -> [StudyItem] {
        let shown = level == .a0 ? CEFRLevel.a1 : level
        func last(_ activity: Activity) -> Date? { progress.knowledgeStates[resultID(activity.id)]?.lastReviewedAt }
        return all.filter { activity in
            guard AdaptivePlacementEngine.index(of: activity.from) <= AdaptivePlacementEngine.index(of: level) else { return false }
            let date = last(activity)
            switch activity.when {
            case .always: break
            case .goal(let goals): guard goals.contains(goal) else { return false }
            case .begun: guard date != nil else { return false }
            }
            // Half a day less, so that an evening step can come back on a morning.
            return date.map { now.timeIntervalSince($0) >= (activity.every - 0.5) * 86_400 } ?? true
        }
        .enumerated()
        .sorted { (last($0.element) ?? .distantPast, $0.offset) < (last($1.element) ?? .distantPast, $1.offset) }
        .map { _, activity in
            let name = names[activity.id] ?? activity.id
            return StudyItem(id: activity.id, kind: activity.isFun ? .game : .activity, skill: activity.skill, level: shown.rawValue, title: name, titleAr: name, minutes: activity.minutes)
        }
    }
}

/// How each row of the Practice tab takes part in the day. A new row without an answer here fails a test.
enum PlanReach: Equatable {
    case kinds(Set<StudyItem.Kind>)
    case activity
    /// Chosen by the IELTS plan.
    case exam
    /// Help and settings: the learner opens it when it is needed, and what it says about them reaches the coach.
    case help

    static func of(_ option: String) -> PlanReach? {
        switch option {
        case "live-call": return .kinds([.tutor])
        case "scenarios": return .kinds([.scenario])
        case "custom": return .kinds([.made, .mistakes])
        case "library": return .kinds([.episode, .part])
        case "situations": return .kinds([.situation])
        case "articles": return .kinds([.article])
        case "stories": return .kinds([.story])
        case "own-text": return .kinds([.own])
        case "missions": return .kinds([.mission])
        case "sounds": return .kinds([.sound])
        case "sound-drills": return .kinds([.drill])
        case "rhythm": return .kinds([.rhythm])
        case "one-minute": return .kinds([.talk])
        case "writing-course": return .kinds([.writing])
        case "produce": return .kinds([.produce])
        case "grammar-course": return .kinds([.grammar])
        case "contrast": return .kinds([.contrast])
        case "top-words": return .kinds([.words])
        case "phrases": return .kinds([.phrases])
        case "letters": return .kinds([.foundation])
        case "remedial": return .kinds([.mistakes])
        case "careers": return .kinds([.career])
        case "placement": return .kinds([.levelTest])
        case "step-forms": return .kinds([.stepForm])
        case "prep": return .kinds([.interview, .activity])
        case "mock", "ielts6": return .exam
        case "coach", "explain", "explain-text", "grammar", "pathways": return .help
        default: return Activity.find(option) == nil ? nil : .activity
        }
    }
}

/// What a goal asks of the days, beside the level's own lessons.
enum GoalFocus {
    static func weights(_ goal: LearningPathwayID) -> [AdvancedSkillDomain: Double] {
        switch goal {
        case .foundations, .academicIELTS: return [:]
        case .dailyFluency: return [.speaking: 1.3, .listening: 1.15]
        case .stepMastery: return [.grammar: 1.3, .reading: 1.25]
        case .careerEnglish: return [.speaking: 1.25, .writing: 1.2]
        case .legalGovernance: return [.reading: 1.2, .writing: 1.2, .speaking: 1.1]
        }
    }

    /// Said to the learner on the goal page. It describes the weights and kinds here, so change them together.
    static func summary(_ goal: LearningPathwayID) -> String {
        switch goal {
        case .foundations: return LE("أيام متوازنة: درس ومراجعة وكل المهارات، بقدر ما تحتاجه نتائجك.", "Balanced days: a lesson, review and every skill, as much as your results call for.")
        case .dailyFluency: return LE("كلام واستماع أكثر، ومحادثات ومواقف ومهمات تكلم أولًا.", "More speaking and listening, with conversations, situations and speaking missions first.")
        case .academicIELTS: return LE("أيام من ثلاث ساعات على الأقل، بأقسام الاختبار الأربعة وتصحيح أخطائك.", "Days of at least three hours, with the four parts of the test and work on your mistakes.")
        case .stepMastery: return LE("قواعد وقراءة أكثر، وعشرة أسئلة STEP كل يومين، ونموذج كامل كل ثلاثة أسابيع في الأيام من ساعتين فأكثر.", "More grammar and reading, ten STEP questions every other day, and a full test every three weeks on days of two hours or more.")
        case .careerEnglish: return LE("كلام وكتابة أكثر، ومواقف من العمل وأسئلة مقابلات.", "More speaking and writing, with work situations and interview questions.")
        case .legalGovernance: return LE("قراءة وكتابة أكثر، ومواقف من العمل وأسئلة مقابلات في القانون والحوكمة.", "More reading and writing, with work situations and interview questions on law and governance.")
        }
    }

    /// Kinds that belong to the goal. They go first every other day, so the rest of the course keeps its place.
    static func kinds(_ goal: LearningPathwayID) -> Set<StudyItem.Kind> {
        switch goal {
        case .careerEnglish, .legalGovernance: return [.career, .interview]
        case .dailyFluency: return [.scenario, .situation, .mission]
        default: return []
        }
    }
}

/// Words and rules the learner asked about. What someone has to look up says a lot about what they need.
enum AskedAbout {
    static let key = "learner.asked", most = 30

    static func add(_ text: String, _ defaults: UserDefaults = .standard) {
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard clean.count > 1 else { return }
        defaults.set(Array(([clean] + all(defaults).filter { $0.caseInsensitiveCompare(clean) != .orderedSame }).prefix(most)), forKey: key)
    }

    static func all(_ defaults: UserDefaults = .standard) -> [String] { defaults.stringArray(forKey: key) ?? [] }
}

extension AppContainer {
    /// An activity is over. Without a score nothing was measured: only the time and the day are kept.
    func practiced(_ id: String, title: String, domain: AdvancedSkillDomain, score: Double?, minutes: Int) async {
        guard let score else {
            await progressRepository.recordKnowledge(itemID: Activity.resultID(id), score: 1, at: .now)
            await progressRepository.recordStudyTime(minutes: StudyClock.minutes(usual: minutes), points: 5)
            await session.award(points: 5)
            return
        }
        await finishedLibrary("activity-" + id, title: title, domain: domain, level: session.selectedLevel.rawValue, score: min(1, max(0, score)), minutes: max(1, minutes))
    }

    /// Stress and tune are practised aloud, sentence by sentence, and those have their own results.
    func finishedRhythm(_ id: String, minutes: Int) async {
        await progressRepository.recordKnowledge(itemID: LibraryBookmarks.knowledgeID(id), score: 1, at: .now)
        await progressRepository.recordStudyTime(minutes: StudyClock.minutes(usual: minutes), points: 5)
        await session.award(points: 5)
    }

    /// The screen already keeps its own result; this only says that the activity was done today.
    func didPractise(_ id: String) async { await progressRepository.recordKnowledge(itemID: Activity.resultID(id), score: 1, at: .now) }

    func keep(_ category: String, source: String, prompt: String, answer: String, right: String, why: String) async {
        await learningMemoryRepository.recordMistake(LearningMistake(id: UUID().uuidString, category: category, source: source, prompt: prompt, learnerAnswer: answer,
                                                                     correction: right, explanationAr: why, createdAt: .now, reviewCount: 0, resolved: false))
    }
}
