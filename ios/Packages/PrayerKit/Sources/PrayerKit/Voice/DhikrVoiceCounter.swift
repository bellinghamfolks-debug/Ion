import Foundation

/// Counts how often a phrase was said, from the running text of a speech recogniser. The text
/// grows and is corrected as the person speaks, so the count only ever moves forward.
public struct DhikrVoiceCounter: Sendable {
    private let phrase: String
    private let wordCount: Int
    /// Counted in recognition segments that have ended.
    private var closed = 0
    private var open = 0

    public init(phrase: String) {
        let words = RecitationMatcher.words(phrase)
        self.phrase = words.joined()
        wordCount = max(1, words.count)
    }

    public var count: Int { closed + open }

    /// Takes the text of the current segment; returns how many new repetitions it holds.
    public mutating func update(transcript: String) -> Int {
        let before = count
        open = max(open, Self.occurrences(of: phrase, wordCount: wordCount, in: RecitationMatcher.words(transcript)))
        return count - before
    }

    /// The recogniser started a new segment.
    public mutating func closeSegment() {
        closed += open
        open = 0
    }

    static func occurrences(of phrase: String, wordCount: Int, in words: [String]) -> Int {
        guard !phrase.isEmpty else { return 0 }
        var n = 0, i = 0
        while i < words.count {
            var matched = 0
            // Recognisers join and split words, so the phrase may take one more or fewer.
            for length in [wordCount, wordCount - 1, wordCount + 1] where length >= 1 && i + length <= words.count {
                let joined = words[i..<(i + length)].joined()
                if joined == phrase || TextSimilarity.ratio(joined, phrase) >= (phrase.count >= 8 ? 0.78 : 0.85) {
                    matched = length
                    break
                }
            }
            if matched > 0 { n += 1; i += matched } else { i += 1 }
        }
        return n
    }
}
