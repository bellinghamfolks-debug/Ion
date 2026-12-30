import Foundation

/// The teacher's written report after a call.
struct CallReport: Decodable, Equatable {
    struct Correction: Decodable, Equatable, Identifiable {
        let said: String
        let better: String
        let why: String
        var id: String { said + better }
    }

    struct Drill: Decodable, Equatable, Identifiable {
        let type: String
        let prompt: String
        let answer: String
        let choices: [String]
        let why: String
        var id: String { prompt + answer }
    }

    struct WordCard: Decodable, Equatable, Identifiable {
        let english: String
        let arabic: String
        let example: String
        var id: String { english }
    }

    struct Homework: Decodable, Equatable { let task: String }
    struct NextLesson: Decodable, Equatable { let goal: String; let words: [String] }
    struct Numbers: Decodable, Equatable {
        let learnerWords: Int
        let tutorWords: Int
        let longestTurn: Int
        let talkShare: Int
    }

    let text: String
    let wins: [String]
    let toPractise: [String]
    let scores: [String: Int]
    let corrections: [Correction]
    let exercises: [Drill]
    let words: [WordCard]
    let homework: String
    let nextGoal: String
    let nextWords: [String]
    let numbers: Numbers?

    private enum Keys: String, CodingKey {
        case summary, wins, toPractise, scores, corrections, exercises, wordCards, newWords, homework, nextLesson, numbers
    }

    /// Every part is optional: an older server, or a very short call, sends less.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        text = (try? c.decode(String.self, forKey: .summary)) ?? ""
        wins = (try? c.decode([String].self, forKey: .wins)) ?? []
        toPractise = (try? c.decode([String].self, forKey: .toPractise)) ?? []
        scores = (try? c.decode([String: Int].self, forKey: .scores)) ?? [:]
        corrections = (try? c.decode([Correction].self, forKey: .corrections)) ?? []
        exercises = (try? c.decode([Drill].self, forKey: .exercises)) ?? []
        let cards = (try? c.decode([WordCard].self, forKey: .wordCards)) ?? []
        words = cards.isEmpty
            ? ((try? c.decode([String].self, forKey: .newWords)) ?? []).map { WordCard(english: $0, arabic: "", example: "") }
            : cards
        homework = (try? c.decode(Homework.self, forKey: .homework))?.task ?? ""
        let next = try? c.decode(NextLesson.self, forKey: .nextLesson)
        nextGoal = next?.goal ?? ""
        nextWords = next?.words ?? []
        numbers = try? c.decode(Numbers.self, forKey: .numbers)
    }

    /// Mistakes from the call, ready for "Practise your mistakes".
    func mistakes(now: Date = .now) -> [LearningMistake] {
        corrections.map {
            LearningMistake(id: "call-" + String(ExerciseSynthesizer.stableSeed($0.said.lowercased() + "|" + $0.better.lowercased()), radix: 36),
                            category: LE("المحادثة", "Speaking"), source: LE("مكالمة المدرّس", "Tutor call"),
                            prompt: LE("صحّح ما قلته في المكالمة: ", "Correct what you said on the call: ") + $0.said,
                            learnerAnswer: $0.said, correction: $0.better, explanationAr: $0.why,
                            createdAt: now, reviewCount: 0, resolved: false)
        }
    }

    /// Only words with a meaning can be reviewed.
    func vocabulary() -> [VocabularyWord] {
        words.filter { !$0.arabic.isEmpty }.map {
            VocabularyWord(id: "call-" + $0.english.lowercased().replacingOccurrences(of: " ", with: "-"), english: $0.english, arabic: $0.arabic,
                           example: $0.example, exampleArabic: "", partOfSpeech: "", phonetic: nil)
        }
    }
}
