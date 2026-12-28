import Foundation

/// How one word of the mushaf was recited, as far as speech recognition can tell.
public enum RecitedWord: Sendable, Equatable {
    case correct
    /// Another word was heard in its place.
    case different(heard: String)
    /// The word was passed over.
    case missing
    /// The reciter has not come to it yet.
    case notReached

    public var needsReview: Bool {
        switch self {
        case .different, .missing: return true
        case .correct, .notReached: return false
        }
    }
}

public struct RecitationResult: Sendable, Equatable {
    /// One entry for each expected word, in order.
    public let words: [RecitedWord]
    /// Words that were heard and are not in the passage.
    public let extra: [String]

    public init(words: [RecitedWord], extra: [String]) {
        self.words = words
        self.extra = extra
    }

    /// Words the reciter has come to.
    public var reached: Int { (words.lastIndex { $0 != .notReached } ?? -1) + 1 }
    public var correct: Int { words.filter { $0 == .correct }.count }
    public var isFinished: Bool { !words.isEmpty && words.last != .notReached }
    /// 0…1 over the words reached.
    public var accuracy: Double { reached == 0 ? 0 : Double(correct) / Double(reached) }
    public var reviewIndices: [Int] { words.indices.filter { words[$0].needsReview } }
}

/// Lines up what was heard with the words of the mushaf.
///
/// The words come from the stored text and never from the recogniser. Speech recognition does
/// not report vowel marks, so this finds words left out, swapped or added, not harakat or tajwid.
public enum RecitationMatcher {
    /// The letters that open some surahs are heard as their names.
    static let openingLetters: [String: [String]] = {
        let names: [Character: [String]] = [
            "ا": ["الف"], "ل": ["لام"], "م": ["ميم"], "ص": ["صاد"], "ر": ["را"], "ك": ["كاف"], "ه": ["ها"],
            "ي": ["يا"], "ع": ["عين"], "ط": ["طا"], "س": ["سين"], "ح": ["حا"], "ق": ["قاف"], "ن": ["نون"],
        ]
        var out: [String: [String]] = [:]
        for w in ["الم", "المص", "الر", "المر", "كهيعص", "طه", "طسم", "طس", "يس", "ص", "حم", "عسق", "ق", "ن"] {
            out[w] = w.flatMap { names[$0] ?? [] }
        }
        return out
    }()

    public static func words(_ text: String) -> [String] {
        ArabicNormalizer.normalize(text)
            .split { !$0.isLetter }
            .map(String.init)
    }

    /// - Parameters:
    ///   - expected: the words of the passage, with or without diacritics.
    ///   - heard: everything recognised so far.
    public static func match(expected: [String], heard: [String]) -> RecitationResult {
        let e = expected.map { words($0).joined() }
        let h = heard.flatMap { words($0) }
        guard !e.isEmpty else { return RecitationResult(words: [], extra: h) }
        guard !h.isEmpty else { return RecitationResult(words: e.map { _ in .notReached }, extra: []) }

        // cost[i][j]: the least cost of explaining the first j heard words with the first i expected.
        let n = e.count, m = h.count
        let skip = 1.0, wrong = 1.3, added = 0.9
        enum Step { case none, pair(Int, Int, Bool), skip, added }
        var cost = [[Double]](repeating: [Double](repeating: .infinity, count: m + 1), count: n + 1)
        var step = [[Step]](repeating: [Step](repeating: .none, count: m + 1), count: n + 1)
        cost[0][0] = 0
        for i in 0...n {
            for j in 0...m {
                let c = cost[i][j]
                guard c < .infinity else { continue }
                func relax(_ di: Int, _ dj: Int, _ add: Double, _ s: Step) {
                    guard i + di <= n, j + dj <= m, c + add < cost[i + di][j + dj] else { return }
                    cost[i + di][j + dj] = c + add
                    step[i + di][j + dj] = s
                }
                if i < n, j < m {
                    if same(e[i], h[j]) { relax(1, 1, e[i] == h[j] ? 0 : 0.05, .pair(1, 1, true)) }
                    else { relax(1, 1, wrong, .pair(1, 1, false)) }
                    if j + 1 < m, same(e[i], h[j] + h[j + 1]) { relax(1, 2, 0.1, .pair(1, 2, true)) }
                    if i + 1 < n, same(e[i] + e[i + 1], h[j]) { relax(2, 1, 0.1, .pair(2, 1, true)) }
                    if let spelled = openingLetters[e[i]] {
                        for k in 1...max(1, spelled.count) where j + k <= m {
                            if TextSimilarity.ratio(spelled.joined(), h[j..<(j + k)].joined()) >= 0.7 {
                                relax(1, k, 0.05, .pair(1, k, true))
                            }
                        }
                    }
                }
                if i < n { relax(1, 0, skip, .skip) }
                if j < m { relax(0, 1, added, .added) }
            }
        }
        // Everything heard must be explained; expected words after the last one heard are not reached.
        var i = (0...n).min { cost[$0][m] < cost[$1][m] || (cost[$0][m] == cost[$1][m] && $0 < $1) } ?? 0
        var j = m
        var result = [RecitedWord](repeating: .notReached, count: n)
        var extra: [String] = []
        while i > 0 || j > 0 {
            switch step[i][j] {
            case .pair(let di, let dj, let ok):
                for k in (i - di)..<i { result[k] = ok ? .correct : .different(heard: h[(j - dj)..<j].joined(separator: " ")) }
                i -= di; j -= dj
            case .skip:
                result[i - 1] = .missing
                i -= 1
            case .added:
                extra.append(h[j - 1])
                j -= 1
            case .none:
                i = 0; j = 0
            }
        }
        // A skipped word right at the end is one the reciter has not come to.
        var k = n - 1
        while k >= 0, result[k] == .notReached || result[k] == .missing {
            result[k] = .notReached
            k -= 1
        }
        return RecitationResult(words: result, extra: extra.reversed())
    }

    /// Recognisers write the same word in slightly different ways; short words must be equal.
    static func same(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let la = a.unicodeScalars.count, lb = b.unicodeScalars.count
        let longest = max(la, lb)
        // The spelling of long vowels differs between the mushaf and everyday writing.
        if longest >= 4, abs(la - lb) <= 1, TextSimilarity.skeleton(a) == TextSimilarity.skeleton(b),
           TextSimilarity.skeleton(a).unicodeScalars.count >= 3 { return true }
        guard longest >= 5 else { return false }
        return TextSimilarity.distance(Array(a.unicodeScalars), Array(b.unicodeScalars), limit: 2) <= (longest >= 8 ? 2 : 1)
    }
}
