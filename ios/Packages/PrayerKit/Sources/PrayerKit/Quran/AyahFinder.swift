import Foundation

/// Finds the ayahs a piece of text comes from: a photographed page or a recited passage. The
/// text may hold recognition mistakes; the answer is only a reference, and the ayah shown is
/// always the stored one.
public final class AyahFinder: Sendable {
    public struct Match: Sendable, Equatable {
        /// Positions in the array the finder was made from.
        public let range: ClosedRange<Int>
        /// 0…1: how much of the given text these ayahs explain.
        public let confidence: Double
    }

    private static let gram = 4
    private let index: [UInt64: [Int32]]
    private let totals: [Int32]

    /// - Parameter texts: every ayah in mushaf order.
    public init(texts: [String]) {
        var index: [UInt64: [Int32]] = [:]
        index.reserveCapacity(120_000)
        var totals: [Int32] = []
        totals.reserveCapacity(texts.count)
        for (i, t) in texts.enumerated() {
            let g = Set(Self.grams(TextSimilarity.skeleton(t)))
            totals.append(Int32(g.count))
            for x in g { index[x, default: []].append(Int32(i)) }
        }
        self.index = index
        self.totals = totals
    }

    static func grams(_ s: String) -> [UInt64] {
        let u = s.unicodeScalars.map { UInt64($0.value & 0xFFFF) }
        guard u.count >= gram else {
            guard !u.isEmpty else { return [] }
            return [u.reduce(UInt64(1)) { ($0 << 16) | $1 }] // a very short ayah is one gram
        }
        return (0...(u.count - gram)).map { i in
            var g: UInt64 = 0
            for k in 0..<gram { g = (g << 16) | u[i + k] }
            return g
        }
    }

    public func find(_ text: String) -> Match? {
        let query = Set(Self.grams(TextSimilarity.skeleton(text)))
        guard query.count >= 6 else { return nil }
        var hits = [Int32](repeating: 0, count: totals.count)
        for g in query { for i in index[g] ?? [] { hits[Int(i)] += 1 } }

        // A run of whole ayahs, as on a page: gains what matches, loses what does not.
        var best = (score: 0.0, range: 0...0), run = (score: 0.0, start: 0)
        for i in hits.indices {
            let s = Double(hits[i]) - 0.33 * Double(totals[i])
            if run.score <= 0 { run = (s, i) } else { run.score += s }
            if run.score > best.score { best = (run.score, run.start...i) }
        }
        if best.score > 0 { best.range = trimmed(best.range, query: query) }
        // One part of a long ayah.
        var single = 0
        for i in hits.indices where hits[i] > hits[single] || (hits[i] == hits[single] && totals[i] < totals[single]) { single = i }
        let explainedBySingle = Double(hits[single]) / Double(query.count)
        let explainedByRun = best.score > 0 ? Double(explained(query, by: best.range)) / Double(query.count) : 0

        if explainedByRun >= 0.25, explainedByRun >= explainedBySingle - 0.02 || best.range.contains(single) {
            return Match(range: best.range, confidence: explainedByRun)
        }
        guard explainedBySingle >= 0.42 else { return nil }
        // Short text that several ayahs share equally is not an answer.
        let ties = hits.filter { $0 == hits[single] }.count
        return ties > 3 ? nil : Match(range: single...single, confidence: explainedBySingle)
    }

    /// Drops an ayah at either end that matched only through words its neighbours also have.
    private func trimmed(_ range: ClosedRange<Int>, query: Set<UInt64>) -> ClosedRange<Int> {
        var low = range.lowerBound, high = range.upperBound
        func addsNothing(_ i: Int) -> Bool {
            var own = 0
            for g in query {
                let ids = index[g] ?? []
                if ids.contains(Int32(i)), !ids.contains(where: { Int($0) != i && Int($0) >= low && Int($0) <= high }) { own += 1 }
            }
            return Double(own) < 0.3 * Double(totals[i])
        }
        while low < high, addsNothing(low) { low += 1 }
        while low < high, addsNothing(high) { high -= 1 }
        return low...high
    }

    private func explained(_ query: Set<UInt64>, by range: ClosedRange<Int>) -> Int {
        query.reduce(0) { n, g in
            n + ((index[g] ?? []).contains { range.contains(Int($0)) } ? 1 : 0)
        }
    }
}
