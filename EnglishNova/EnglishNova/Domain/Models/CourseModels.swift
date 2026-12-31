import Foundation

// The 3.1 courses: grammar, writing, production, reading and speaking. Written in Scripts/library/manuscripts.

/// A sentence the learner writes. Nothing to choose from: the answer comes from memory.
struct ProduceTask: Codable, Hashable, Identifiable {
    enum Kind: String, Codable {
        /// translate, rewrite, correct, fill the gap, answer in a conversation, punctuate
        case tr, re, fix, fill, say, pt
    }
    let kind: Kind
    let ask: String
    let given: String
    let answers: [String]
    let why: String
    var id: String { ask + given + (answers.first ?? "") }
}

struct GrammarLesson: Codable, Hashable, Identifiable {
    struct Form: Codable, Hashable { let form: String; let when: String }
    let id: String
    let level: String
    let title: String
    let titleAr: String
    let explain: [String]
    let forms: [Form]
    let examples: [LibraryWord]
    let mistakes: [ContrastLesson.Mistake]
    let quiz: [LibraryQuiz]
    let produce: [ProduceTask]
    /// New sentences on the same rule, asked days later.
    let later: [ProduceTask]
}

struct WritingLesson: Codable, Hashable, Identifiable {
    struct Check: Codable, Hashable, Identifiable {
        /// Read by `WritingCheck`: "words 40-80", "has because / so", "self"…
        let test: String
        let ar: String
        var id: String { test + ar }
    }
    let id: String
    let level: String
    let title: String
    let titleAr: String
    let goalAr: String
    let plan: [String]
    let phrases: [LibraryWord]
    /// One entry for each paragraph.
    let good: [String]
    let weak: [String]
    let differences: [String]
    let produce: [ProduceTask]
    let checks: [Check]
    let task: String
}

struct ProduceSet: Codable, Hashable, Identifiable {
    let id: String
    let level: String
    let title: String
    let titleAr: String
    let produce: [ProduceTask]
}

struct Article: Codable, Hashable, Identifiable {
    struct Paragraph: Codable, Hashable { let text: String; let ar: String }
    let id: String
    let level: String
    let title: String
    let titleAr: String
    let area: String
    let paragraphs: [Paragraph]
    let quiz: [LibraryQuiz]
    let words: [LibraryWord]

    /// An article is read, heard and questioned on the same screen as every other piece.
    var piece: LibraryPiece {
        LibraryPiece(id: id, level: level, area: area, title: title, titleAr: titleAr,
                     lines: paragraphs.map { LibraryLine(speaker: "", voice: "narrator", text: $0.text, ar: $0.ar) }, quiz: quiz, words: words)
    }
}

struct SpeakingMission: Codable, Hashable, Identifiable {
    let id: String
    let level: String
    let title: String
    let titleAr: String
    let area: String
    let situation: String
    /// Told to the teacher, who plays the other person.
    let role: String
    let opening: LibraryWord
    let goals: [String]
    let phrases: [LibraryWord]
    let model: [LibraryWord]

    /// The same situation three times, each with less time: what was slow and planned becomes quick.
    var rounds: [Int] {
        switch level {
        case "A1": return [45, 35, 25]
        case "A2": return [60, 45, 30]
        case "B1": return [75, 55, 40]
        default: return [90, 70, 50]
        }
    }
}

/// One hard sound inside whole sentences.
struct SoundSentences: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let titleAr: String
    let adviceAr: String
    let sentences: [LibraryWord]
}
