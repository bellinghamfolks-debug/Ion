import Foundation

// The bundled library: podcasts, audiobooks, the drama series, career lessons and the language tracks.
// Written and edited by Scripts/library (see Docs/CONTENT_QUALITY_RULES.md), read-only in the app.

struct LibraryLine: Codable, Hashable {
    let speaker: String
    let voice: String
    let text: String
    let ar: String
}

struct LibraryQuiz: Codable, Hashable, Identifiable {
    let q: String
    let choices: [String]
    let answer: String
    let why: String
    /// What a reading question asks for: infer, purpose, word, detail, main or tone.
    var kind: String?
    var id: String { q + answer }
}

struct LibraryWord: Codable, Hashable, Identifiable {
    let en: String
    let ar: String
    var example: String?
    var id: String { en }
}

/// One thing to listen to: an episode, a chapter, a news story, a career dialogue or an imported text.
struct LibraryPiece: Codable, Hashable, Identifiable {
    let id: String
    let level: String
    var area: String?
    let title: String
    let titleAr: String
    let lines: [LibraryLine]
    let quiz: [LibraryQuiz]
    let words: [LibraryWord]
    // Career lessons only.
    var goalAr: String?
    var phrases: [LibraryWord]?
    var roleplay: String?

    var minutes: Int {
        let count = lines.reduce(0) { $0 + $1.text.split(separator: " ").count }
        return max(1, Int((Double(count) / 125 + Double(lines.count) * 0.012).rounded(.up)))
    }
}

/// A book with chapters, or a season with episodes.
struct LibrarySeries: Codable, Hashable, Identifiable {
    let id: String
    let level: String
    let title: String
    let titleAr: String
    let blurbAr: String
    let parts: [LibraryPiece]
}

struct FoundationLesson: Codable, Hashable, Identifiable {
    struct Item: Codable, Hashable, Identifiable {
        let en: String
        let spell: String
        let ar: String
        let tipAr: String
        var id: String { en + ar }
    }
    let id: String
    let title: String
    let titleAr: String
    let introAr: String
    let items: [Item]
    let quiz: [LibraryQuiz]
    let say: [String]
}

struct PhraseSet: Codable, Hashable, Identifiable {
    struct Item: Codable, Hashable, Identifiable {
        let en: String
        let ar: String
        let level: String
        let ex: String
        let exAr: String
        let noteAr: String
        var id: String { en }
    }
    let id: String
    /// phrasal, idiom or chunk
    let kind: String
    let title: String
    let titleAr: String
    let items: [Item]
}

struct ContrastLesson: Codable, Hashable, Identifiable {
    struct Mistake: Codable, Hashable, Identifiable {
        let wrong: String
        let right: String
        let whyAr: String
        var id: String { wrong }
    }
    let id: String
    let title: String
    let titleAr: String
    let level: String
    let arabicWay: String
    let englishWay: String
    let mistakes: [Mistake]
    let examples: [LibraryWord]
    let quiz: [LibraryQuiz]
}

struct SoundLesson: Codable, Hashable, Identifiable {
    struct Pair: Codable, Hashable, Identifiable {
        let a: String
        let b: String
        let aAr: String
        let bAr: String
        var id: String { a + "/" + b }
    }
    let id: String
    let title: String
    let titleAr: String
    let howAr: [String]
    let testAr: String
    let pairs: [Pair]
    let words: [String]
    let sentences: [String]
    let twister: String
}

struct StressLesson: Codable, Hashable, Identifiable {
    struct Item: Codable, Hashable, Identifiable {
        let text: String
        /// The same words with the strongest syllable in capitals.
        let stress: String
        let tune: String
        let ar: String
        let tipAr: String
        var id: String { text + tune }
    }
    let id: String
    let title: String
    let titleAr: String
    let introAr: String
    let items: [Item]
}

struct FastSpeechLesson: Codable, Hashable, Identifiable {
    struct Item: Codable, Hashable, Identifiable {
        let full: String
        let fast: String
        let ar: String
        let tipAr: String
        var id: String { full }
    }
    let id: String
    let title: String
    let titleAr: String
    let introAr: String
    let items: [Item]
}

struct STEPForm: Codable, Hashable, Identifiable {
    struct Passage: Codable, Hashable {
        let title: String
        let passage: String
        let quiz: [LibraryQuiz]
    }
    struct Recording: Codable, Hashable {
        let title: String
        let lines: [LibraryLine]
        let quiz: [LibraryQuiz]
    }
    let id: String
    let reading: [Passage]
    let structure: [LibraryQuiz]
    let listening: [Recording]
    let analysis: [LibraryQuiz]
}

/// An extended-vocabulary word: learned inside a phrase people really use.
struct ExtraWord: Codable, Hashable, Identifiable {
    let w: String
    let l: String
    let pos: String
    let ipa: String
    let ar: String
    let chunk: String
    let chunkAr: String
    let ex: String
    let exAr: String
    var id: String { "extra-" + w.replacingOccurrences(of: " ", with: "-") }

    var vocabulary: VocabularyWord {
        VocabularyWord(id: id, english: w, arabic: ar, example: ex, exampleArabic: exAr, partOfSpeech: pos, phonetic: ipa.isEmpty ? nil : ipa)
    }
}
