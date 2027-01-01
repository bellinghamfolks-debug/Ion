import Foundation

enum StudyMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case balanced
    case exam
    case conversation
    case career
    case calm

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .balanced: return L("متوازن")
        case .exam: return L("استعداد للاختبارات")
        case .conversation: return L("محادثة وطلاقة")
        case .career: return L("عمل ومقابلات")
        case .calm: return LE("هادئ", "Calm")
        }
    }

    var detailAr: String {
        switch self {
        case .balanced: return LE("كل مهارة تأخذ من الوقت بقدر ما تحتاجه نتائجك.", "Each skill gets as much time as your results call for.")
        case .exam: return LE("وقت أكثر للقراءة والقواعد والمفردات.", "More time for reading, grammar and vocabulary.")
        case .conversation: return LE("وقت أكثر للكلام والاستماع.", "More time for speaking and listening.")
        case .career: return LE("وقت أكثر للكلام والكتابة.", "More time for speaking and writing.")
        case .calm: return LE("وقت أكثر للاستماع والقراءة. ولأيام أقصر استخدم الخيار التالي.", "More time for listening and reading. For shorter days, use the option below.")
        }
    }
}

enum LearningPathwayID: String, Codable, CaseIterable, Identifiable, Hashable {
    case foundations
    case dailyFluency
    case academicIELTS
    case stepMastery
    case careerEnglish
    case legalGovernance

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .foundations: return L("تأسيس من الصفر")
        case .dailyFluency: return L("الطلاقة اليومية")
        case .academicIELTS: return L("IELTS Academic إلى Band 6.0")
        case .stepMastery: return L("إتقان STEP")
        case .careerEnglish: return L("الإنجليزية المهنية")
        case .legalGovernance: return L("القانون والحوكمة")
        }
    }

    var systemImage: String {
        switch self {
        case .foundations: return "building.columns.fill"
        case .dailyFluency: return "bubble.left.and.bubble.right.fill"
        case .academicIELTS: return "text.book.closed.fill"
        case .stepMastery: return "checkmark.seal.fill"
        case .careerEnglish: return "briefcase.fill"
        case .legalGovernance: return "scalemass.fill"
        }
    }
}

enum AdvancedSkillDomain: String, Codable, CaseIterable, Identifiable, Hashable {
    case reading
    case listening
    case writing
    case speaking
    case grammar
    case vocabulary

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .reading: return L("القراءة")
        case .listening: return L("الاستماع")
        case .writing: return L("الكتابة")
        case .speaking: return L("التحدث")
        case .grammar: return L("القواعد")
        case .vocabulary: return L("المفردات")
        }
    }

    var systemImage: String {
        switch self {
        case .reading: return "book.fill"
        case .listening: return "headphones"
        case .writing: return "pencil.line"
        case .speaking: return "waveform.and.mic"
        case .grammar: return "textformat"
        case .vocabulary: return "character.book.closed.fill"
        }
    }

    var languageSkill: LanguageSkill {
        switch self {
        case .reading: return .reading
        case .listening: return .listening
        case .writing, .grammar: return .grammar
        case .speaking: return .practicalCommunication
        case .vocabulary: return .vocabulary
        }
    }
}

struct PracticeSessionRecord: Codable, Hashable, Identifiable {
    let id: String
    let domain: AdvancedSkillDomain
    let sourceID: String
    let titleAr: String
    let level: CEFRLevel
    let score: Double
    let minutes: Int
    let createdAt: Date
    let details: [String]
    /// False: it was done, and nobody can say how well. Its score only keeps the day going. Nil: measured.
    var isMeasured: Bool?
}

/// One time something learned was asked again days later. Kept so that the app can say how much really stays.
struct Recall: Codable, Hashable {
    var at: Date
    /// Days since the time before.
    var days: Double
    var right: Bool
    /// How likely it was to be remembered, by the usual curve, when it was asked.
    var expected: Double?

    static let least = 5.0, most = 6

    static func add(_ list: [Recall]?, since last: Date?, right: Bool, expected: Double? = nil, now: Date) -> [Recall]? {
        guard let last else { return list }
        let days = now.timeIntervalSince(last) / 86_400
        guard days >= least else { return list }
        return Array(((list ?? []) + [Recall(at: now, days: (days * 10).rounded() / 10, right: right, expected: expected.map { ($0 * 1_000).rounded() / 1_000 })]).suffix(most))
    }
}

struct KnowledgeState: Codable, Hashable, Identifiable {
    var id: String { itemID }
    let itemID: String
    var difficulty: Double
    var stabilityDays: Double
    var successes: Int
    var lapses: Int
    var lastReviewedAt: Date?
    var nextReviewAt: Date
    /// Times in a row it went right on different days, and times in a row it went wrong. Missing in what older versions saved.
    var streak: Int?
    var failures: Int?
    var recalls: [Recall]?
    /// The probability that it is known, after every result so far.
    var belief: Double?

    /// What still stands: one mistake takes it back to nothing, and it is built again.
    var kept: Int { streak ?? (successes > 0 ? 1 : 0) }

    init(
        itemID: String,
        difficulty: Double = 5,
        stabilityDays: Double = 1,
        successes: Int = 0,
        lapses: Int = 0,
        lastReviewedAt: Date? = nil,
        nextReviewAt: Date = .now
    ) {
        self.itemID = itemID
        self.difficulty = difficulty
        self.stabilityDays = stabilityDays
        self.successes = successes
        self.lapses = lapses
        self.lastReviewedAt = lastReviewedAt
        self.nextReviewAt = nextReviewAt
    }
}

struct LearningPathwayMilestone: Codable, Hashable, Identifiable {
    let id: String
    let titleAr: String
    let detailAr: String
    let requiredSessions: Int
    let requiredAverageScore: Double
    let requiredDomains: [AdvancedSkillDomain]
}

struct LearningPathwayDefinition: Hashable, Identifiable {
    let id: LearningPathwayID
    let titleAr: String
    let detailAr: String
    let targetLevel: CEFRLevel
    let estimatedWeeks: Int
    let milestones: [LearningPathwayMilestone]
}

struct LearningPathwayProgress: Hashable {
    let pathway: LearningPathwayDefinition
    let completedMilestones: Int
    let totalMilestones: Int
    let overallProgress: Double
    let currentMilestone: LearningPathwayMilestone?
    let currentMilestoneProgress: Double
}

struct ComprehensionQuestion: Codable, Hashable, Identifiable {
    let id: String
    let prompt: String
    let promptAr: String
    let choices: [String]
    let answer: String
    let explanationAr: String
}

struct ReadingPassage: Hashable, Identifiable {
    let id: String
    let level: CEFRLevel
    let title: String
    let titleAr: String
    let text: String
    let estimatedMinutes: Int
    let topicAr: String
    let questions: [ComprehensionQuestion]
}

struct ListeningPassage: Hashable, Identifiable {
    let id: String
    let level: CEFRLevel
    let titleAr: String
    let transcript: String
    let contextAr: String
    let recommendedReplays: Int
    let questions: [ComprehensionQuestion]
}

enum WritingPromptKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case sentence
    case message
    case email
    case paragraph
    case opinion
    case report

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .sentence: return L("جمل قصيرة")
        case .message: return L("رسالة يومية")
        case .email: return L("بريد إلكتروني")
        case .paragraph: return L("فقرة مترابطة")
        case .opinion: return L("رأي وحجة")
        case .report: return L("تقرير مهني")
        }
    }
}

struct WritingPrompt: Hashable, Identifiable {
    let id: String
    let level: CEFRLevel
    let kind: WritingPromptKind
    let titleAr: String
    let prompt: String
    let promptAr: String
    let minimumWords: Int
    let suggestedWords: [String]
    let checklistAr: [String]
    let sampleAnswer: String
}

struct WritingEvaluation: Codable, Hashable {
    let wordCount: Int
    let taskAchievement: Double
    let organization: Double
    let languageRange: Double
    let mechanics: Double
    let overall: Double
    let strengthsAr: [String]
    let improvementsAr: [String]
    let detectedConnectors: [String]
    let repeatedWords: [String]
}

struct WeeklyLearningReport: Hashable {
    let startDate: Date
    let endDate: Date
    let activeDays: Int
    let totalMinutes: Int
    let completedLessons: Int
    let practiceSessions: Int
    let averagePracticeScore: Double
    let dueReviewCount: Int
    let strongestDomain: AdvancedSkillDomain?
    let focusDomain: AdvancedSkillDomain?
    let narrativeAr: String
    let nextWeekActions: [String]

    var shareText: String {
        var lines = [
            "تقرير EnglishNova الأسبوعي",
            "الفترة: \(startDate.formatted(date: .abbreviated, time: .omitted)) إلى \(endDate.formatted(date: .abbreviated, time: .omitted))",
            "الأيام النشطة: \(activeDays)",
            "وقت التعلم: \(totalMinutes) دقيقة",
            "الدروس المكتملة: \(completedLessons)",
            "جلسات المهارات: \(practiceSessions)",
            "متوسط جلسات المهارات: \(Int(averagePracticeScore * 100))٪",
            "المراجعات المستحقة: \(dueReviewCount)",
            narrativeAr,
            "خطوات الأسبوع القادم:"
        ]
        lines.append(contentsOf: nextWeekActions.enumerated().map { "\($0.offset + 1). \($0.element)" })
        return lines.joined(separator: "\n")
    }
}
