import Foundation

enum IELTSSection: String, Codable, CaseIterable, Identifiable, Hashable {
    case listening
    case reading
    case writing
    case speaking

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .listening: return L("الاستماع")
        case .reading: return L("القراءة")
        case .writing: return L("الكتابة")
        case .speaking: return L("التحدث")
        }
    }

    var systemImage: String {
        switch self {
        case .listening: return "headphones"
        case .reading: return "book.fill"
        case .writing: return "pencil.line"
        case .speaking: return "waveform.and.mic"
        }
    }

    var practiceDomain: AdvancedSkillDomain {
        switch self {
        case .listening: return .listening
        case .reading: return .reading
        case .writing: return .writing
        case .speaking: return .speaking
        }
    }
}

enum IELTSPreparationPhase: String, Codable, CaseIterable, Identifiable, Hashable {
    case foundation
    case bridge
    case examSkills
    case bandSixSimulation

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .foundation: return L("مرحلة التأسيس")
        case .bridge: return L("مرحلة الجسر إلى IELTS")
        case .examSkills: return L("مرحلة مهارات الاختبار")
        case .bandSixSimulation: return L("مرحلة محاكاة Band 6")
        }
    }

    var detailAr: String {
        switch self {
        case .foundation:
            return L("نبني الجملة والمفردات والاستماع الأساسي قبل ضغط أسئلة الاختبار.")
        case .bridge:
            return L("ننقل اللغة العامة إلى قراءة أطول وكتابة فقرات وتحدث ممتد.")
        case .examSkills:
            return L("نتدرب على أنواع أسئلة IELTS وإدارة الوقت ومعايير الكتابة والتحدث.")
        case .bandSixSimulation:
            return L("نكرر محاكاة مقننة ونغلق أضعف فجوة حتى تثبت الجاهزية.")
        }
    }

    var expectedRemainingWeeks: Int {
        switch self {
        case .foundation: return 36
        case .bridge: return 24
        case .examSkills: return 14
        case .bandSixSimulation: return 8
        }
    }
}

enum IELTSStudyArea: String, Codable, CaseIterable, Identifiable, Hashable {
    case course
    case vocabulary
    case listening
    case reading
    case writing
    case speaking
    case correction
    case mock

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .course: return "graduationcap.fill"
        case .vocabulary: return "rectangle.stack.fill"
        case .listening: return "headphones"
        case .reading: return "book.fill"
        case .writing: return "pencil.line"
        case .speaking: return "waveform.and.mic"
        case .correction: return "exclamationmark.bubble.fill"
        case .mock: return "timer"
        }
    }

    var activityKind: LearningActivityKind {
        switch self {
        case .course: return .lesson
        case .vocabulary, .correction: return .review
        case .listening: return .listening
        case .reading: return .reading
        case .writing: return .writing
        case .speaking: return .exam
        case .mock: return .exam
        }
    }
}

struct IELTSStudyBlock: Identifiable, Codable, Hashable {
    let id: String
    let area: IELTSStudyArea
    let titleAr: String
    let detailAr: String
    let minutes: Int
    let breakAfterMinutes: Int

    init(
        id: String,
        area: IELTSStudyArea,
        titleAr: String,
        detailAr: String,
        minutes: Int,
        breakAfterMinutes: Int = 5
    ) {
        self.id = id
        self.area = area
        self.titleAr = titleAr
        self.detailAr = detailAr
        self.minutes = max(1, minutes)
        self.breakAfterMinutes = max(0, breakAfterMinutes)
    }
}

struct IELTSSectionEstimate: Identifiable, Hashable {
    var id: IELTSSection { section }
    let section: IELTSSection
    let estimatedBand: Double?
    let confidence: Double
    let evidenceCount: Int
    let recentAverage: Double?
    let isSufficient: Bool
}

struct IELTSReadinessSnapshot: Hashable {
    let phase: IELTSPreparationPhase
    let targetBand: Double
    let sectionEstimates: [IELTSSectionEstimate]
    let overallBand: Double?
    let confidence: Double
    let isReadyForBandSix: Bool
    let blockersAr: [String]

    var hasCompleteEvidence: Bool {
        sectionEstimates.allSatisfy(\.isSufficient)
    }
}

struct IELTSRoadmapStage: Identifiable, Hashable {
    let id: String
    let weekRangeAr: String
    let titleAr: String
    let outcomeAr: String
    let checkpointAr: String
}

/// IELTS question families. Every family works without sight: choices are read
/// aloud as buttons, and completion items are typed answers.
enum IELTSQuestionType: String, Codable, Hashable {
    case mcq          // multiple choice
    case tfng         // True / False / Not Given (facts)
    case ynng         // Yes / No / Not Given (the writer's views)
    case heading      // matching headings to paragraphs
    case match        // matching statements to people or options
    case gap          // form, note, sentence or summary completion (typed)

    var instructionAr: String {
        switch self {
        case .mcq: return "اختر الإجابة الصحيحة."
        case .tfng: return "True إذا وافقت العبارة النص، وFalse إذا خالفته، وNot Given إذا لم يذكر النص ذلك."
        case .ynng: return "Yes إذا وافقت العبارة رأي الكاتب، وNo إذا خالفته، وNot Given إذا لم يذكر الكاتب رأيًا في ذلك."
        case .heading: return "اختر العنوان الأنسب للفقرة. قائمة العناوين واحدة لكل الفقرات، وبعضها لا يُستخدم."
        case .match: return "طابق العبارة مع الخيار الصحيح."
        case .gap: return "اكتب الكلمة الناقصة كما وردت في النص أو التسجيل، والتزم بحد الكلمات."
        }
    }
}

struct IELTSQuestion: Codable, Hashable, Identifiable {
    let id: String
    let type: IELTSQuestionType
    let prompt: String
    let choices: [String]
    let answer: String
    /// Other forms a marker accepts for completion items (digits and words, spelling variants).
    let acceptable: [String]
    /// The completion limit as printed in the test, e.g. "NO MORE THAN TWO WORDS".
    let wordLimit: String?
    let explanationAr: String

    init(id: String, type: IELTSQuestionType, prompt: String, choices: [String] = [], answer: String,
         acceptable: [String] = [], wordLimit: String? = nil, explanationAr: String) {
        self.id = id
        self.type = type
        self.prompt = prompt
        self.choices = choices
        self.answer = answer
        self.acceptable = acceptable
        self.wordLimit = wordLimit
        self.explanationAr = explanationAr
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = (try? c.decode(IELTSQuestionType.self, forKey: .type)) ?? .mcq
        prompt = try c.decode(String.self, forKey: .prompt)
        choices = (try? c.decodeIfPresent([String].self, forKey: .choices)) ?? []
        answer = try c.decode(String.self, forKey: .answer)
        acceptable = (try? c.decodeIfPresent([String].self, forKey: .acceptable)) ?? []
        wordLimit = try? c.decodeIfPresent(String.self, forKey: .wordLimit)
        explanationAr = (try? c.decodeIfPresent(String.self, forKey: .explanationAr)) ?? ""
    }

    var isTyped: Bool { type == .gap }

    /// IELTS marking: choices must match; typed answers are marked like the
    /// official answer key (case, articles and punctuation do not matter,
    /// listed variants are accepted, spelling must be right).
    func isCorrect(_ response: String?) -> Bool {
        guard let response, !response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if !isTyped { return response == answer }
        let given = Self.normalized(response)
        return ([answer] + acceptable).contains { Self.normalized($0) == given }
    }

    static func normalized(_ value: String) -> String {
        var text = value.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "£", with: "")
            .replacingOccurrences(of: "$", with: "")
        text = text.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " ':.%-")).inverted).joined()
        let words = text.split(separator: " ").map(String.init).filter { !["the", "a", "an"].contains($0) }
        return words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ."))
    }
}

/// One spoken turn of a listening recording, read by its own natural voice.
struct IELTSSpokenLine: Codable, Hashable {
    let speaker: String
    let voice: String
    let text: String
}

struct IELTSObjectiveModule: Identifiable, Hashable {
    let id: String
    let section: IELTSSection
    let titleAr: String
    let contextAr: String
    /// The reading passage, or the listening transcript (shown only after marking).
    let sourceText: String
    let recommendedMinutes: Int
    let questions: [IELTSQuestion]
    /// "practice", or the mock test it belongs to ("mock1", "mock2"). Mock material is never used in practice,
    /// so a mock result is not inflated by questions the learner has already seen.
    var group: String = "practice"
    /// Part of the test (Listening 1–4, Reading passage 1–3).
    var part: Int = 1
    var title: String = ""
    var instructionsAr: String = ""
    /// Listening only: the recording as speaker turns, each with its own voice.
    var lines: [IELTSSpokenLine] = []

    var isMock: Bool { group.hasPrefix("mock") }

    /// Spoken lines for playback. Older material stored one transcript: it is split into
    /// "Speaker: text" turns (or sentences for a talk) and given a voice per speaker.
    var spokenLines: [IELTSSpokenLine] {
        if !lines.isEmpty { return lines }
        return IELTSSpokenLine.split(transcript: sourceText)
    }
}

extension IELTSSpokenLine {
    static let speakerVoices = ["uk-female", "us-male", "uk-male", "us-female"]

    static func split(transcript: String) -> [IELTSSpokenLine] {
        var voices: [String: String] = [:]
        var result: [IELTSSpokenLine] = []
        for raw in transcript.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            var speaker = "Speaker"
            var text = line
            if let colon = line.firstIndex(of: ":"), line.distance(from: line.startIndex, to: colon) <= 24,
               !line[..<colon].contains(where: { $0.isNumber }) {
                speaker = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                text = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            }
            let voice = voices[speaker] ?? speakerVoices[voices.count % speakerVoices.count]
            voices[speaker] = voice
            for chunk in chunks(text) { result.append(.init(speaker: speaker, voice: voice, text: chunk)) }
        }
        return result
    }

    /// Splits at sentence ends into pieces the voice server accepts (short pieces also start sooner).
    static func chunks(_ text: String, limit: Int = 280) -> [String] {
        guard text.count > limit else { return [text] }
        var pieces: [String] = []
        var current = ""
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence = sentence?.trimmingCharacters(in: .whitespaces), !sentence.isEmpty else { return }
            if !current.isEmpty, current.count + sentence.count + 1 > limit {
                pieces.append(current)
                current = sentence
            } else {
                current = current.isEmpty ? sentence : current + " " + sentence
            }
        }
        if !current.isEmpty { pieces.append(current) }
        return pieces
    }
}

enum IELTSWritingTaskType: String, Codable, CaseIterable, Identifiable, Hashable {
    case academicTask1
    case task2

    var id: String { rawValue }

    var titleAr: String {
        switch self {
        case .academicTask1: return L("Academic Writing Task 1")
        case .task2: return L("Writing Task 2")
        }
    }

    var minimumWords: Int { self == .academicTask1 ? 150 : 250 }
    var recommendedMinutes: Int { self == .academicTask1 ? 20 : 40 }
}

struct IELTSWritingTask: Identifiable, Hashable {
    let id: String
    let type: IELTSWritingTaskType
    let prompt: String
    /// Complete textual equivalent of the visual input. This is required for
    /// screen-reader users and is the authoritative data for the response.
    let accessibleSourceDescription: String?
    let focusWords: [String]
    let checklistAr: [String]
}

struct IELTSWritingEvaluation: Hashable {
    let wordCount: Int
    let taskResponse: Double
    let coherenceAndCohesion: Double
    let lexicalResource: Double
    let grammaticalRangeAndAccuracy: Double
    let estimatedBand: Double
    let strengthsAr: [String]
    let improvementsAr: [String]
    let limitationsAr: String
}

/// One complete Speaking test: Part 1 questions, a Part 2 cue card and Part 3 discussion.
struct IELTSSpeakingSet: Codable, Hashable, Identifiable {
    struct CueCard: Codable, Hashable {
        let title: String
        let titleAr: String
        let points: [String]
    }

    let id: String
    let theme: String
    let themeAr: String
    let part1: [String]
    let cueCard: CueCard
    let part3: [String]
    let tipsAr: [String]

    /// Used if the bundled bank is missing, so the simulator always works.
    static let fallback = IELTSSpeakingSet(
        id: "spk-fallback", theme: "Places", themeAr: "الأماكن",
        part1: ["Where do you live at the moment?", "What do you like most about your area?",
                "Do you prefer quiet or busy places? Why?", "How often do you visit new places?"],
        cueCard: .init(title: "Describe a place where you feel relaxed.", titleAr: "صف مكانًا تشعر فيه بالراحة.",
                       points: ["where it is", "how often you go there", "what you do there",
                                "and explain why you feel relaxed there."]),
        part3: ["Why do people need places to relax?", "Are public parks more important now than in the past?",
                "How can cities make public spaces calmer?", "Will people relax differently in the future?"],
        tipsAr: ["أجب ثم أضف سببًا ومثالًا.", "في الجزء الثاني غطِّ كل نقاط البطاقة بالترتيب."])
}
