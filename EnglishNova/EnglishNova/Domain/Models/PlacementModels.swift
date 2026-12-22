import Foundation

enum LanguageSkill: String, Codable, CaseIterable, Identifiable, Hashable {
    case vocabulary
    case grammar
    case reading
    case listening
    case practicalCommunication

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .vocabulary: return L("المفردات")
        case .grammar: return L("القواعد")
        case .reading: return L("القراءة")
        case .listening: return L("الاستماع")
        case .practicalCommunication: return L("التواصل العملي")
        }
    }

    var systemImage: String {
        switch self {
        case .vocabulary: return "character.book.closed.fill"
        case .grammar: return "textformat"
        case .reading: return "book.fill"
        case .listening: return "headphones"
        case .practicalCommunication: return "bubble.left.and.bubble.right.fill"
        }
    }
}

// Make `[LanguageSkill: T]` dictionaries serialize as a JSON object keyed by
// the skill's rawValue (e.g. {"reading": …}) instead of the default
// alternating-array form Swift uses for non-String/Int keys. This keeps the
// persisted progress shape consistent with the String-keyed collections and
// lets an empty `{}` decode cleanly during migration.
extension LanguageSkill: CodingKeyRepresentable {
    private struct SkillCodingKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    var codingKey: CodingKey { SkillCodingKey(stringValue: rawValue) }

    init?<T: CodingKey>(codingKey: T) {
        self.init(rawValue: codingKey.stringValue)
    }
}

struct PlacementQuestion: Identifiable, Codable, Hashable {
    let id: String
    let level: CEFRLevel
    let skill: LanguageSkill
    let prompt: String
    let promptAr: String?
    let choices: [String]
    let answer: String
    let explanationAr: String
    let speechText: String?
    let discrimination: Double
    /// Item difficulty on the level scale (A0 = 0 … C1 = 5).
    let difficulty: Double

    init(id: String, level: CEFRLevel, skill: LanguageSkill, prompt: String, promptAr: String?, choices: [String],
         answer: String, explanationAr: String, speechText: String?, discrimination: Double, difficulty: Double? = nil) {
        self.id = id
        self.level = level
        self.skill = skill
        self.prompt = prompt
        self.promptAr = promptAr
        self.choices = choices
        self.answer = answer
        self.explanationAr = explanationAr
        self.speechText = speechText
        self.discrimination = discrimination
        self.difficulty = difficulty ?? Double(CEFRLevel.allCases.firstIndex(of: level) ?? 0)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let level = try c.decode(CEFRLevel.self, forKey: .level)
        self.init(id: try c.decode(String.self, forKey: .id), level: level,
                  skill: try c.decode(LanguageSkill.self, forKey: .skill),
                  prompt: try c.decode(String.self, forKey: .prompt),
                  promptAr: try c.decodeIfPresent(String.self, forKey: .promptAr),
                  choices: try c.decode([String].self, forKey: .choices),
                  answer: try c.decode(String.self, forKey: .answer),
                  explanationAr: try c.decode(String.self, forKey: .explanationAr),
                  speechText: try c.decodeIfPresent(String.self, forKey: .speechText),
                  discrimination: try c.decodeIfPresent(Double.self, forKey: .discrimination) ?? 1,
                  difficulty: try c.decodeIfPresent(Double.self, forKey: .difficulty))
    }
}

struct PlacementResponse: Codable, Hashable {
    let questionID: String
    let level: CEFRLevel
    let skill: LanguageSkill
    let selectedAnswer: String
    let wasCorrect: Bool
    let answeredAt: Date
    /// The learner chose "I don't know" instead of guessing.
    var dontKnow: Bool? = nil
}

struct PlacementSkillResult: Identifiable, Codable, Hashable {
    var id: LanguageSkill { skill }
    let skill: LanguageSkill
    let score: Double
    let answered: Int
    /// The level this skill on its own points to (nil when too few answers).
    var level: CEFRLevel? = nil
}

/// Optional spoken and written parts of the placement test.
struct PlacementProductiveResult: Codable, Hashable {
    var level: CEFRLevel
    var score: Double          // 0…1
    var feedbackAr: String
    var detail: [String: String] = [:]
}

struct PlacementResult: Codable, Hashable {
    let recommendedLevel: CEFRLevel
    let ability: Double
    let confidence: Double
    let responses: [PlacementResponse]
    let skills: [PlacementSkillResult]
    let completedAt: Date
    var standardError: Double? = nil
    var startedAt: Date? = nil
    var startingLevel: CEFRLevel? = nil
    var speaking: PlacementProductiveResult? = nil
    var writing: PlacementProductiveResult? = nil

    var correctCount: Int { responses.filter(\.wasCorrect).count }
    var dontKnowCount: Int { responses.filter { $0.dontKnow == true }.count }
    var durationMinutes: Int? {
        guard let startedAt else { return nil }
        return max(1, Int((completedAt.timeIntervalSince(startedAt) / 60).rounded()))
    }
    var strongest: PlacementSkillResult? { skills.filter { $0.answered > 0 }.max { $0.score < $1.score } }
    var weakest: PlacementSkillResult? { skills.filter { $0.answered > 0 }.min { $0.score < $1.score } }
}
