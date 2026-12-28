import Foundation

/// Small string measures shared by the recitation check, voice commands and the finders.
public enum TextSimilarity {
    /// Edit distance between two sequences, stopping early once it passes `limit`.
    public static func distance<T: Equatable>(_ a: [T], _ b: [T], limit: Int = .max) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        if limit != .max, abs(a.count - b.count) > limit { return limit + 1 }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var diagonal = row[0]
            row[0] = i
            var best = row[0]
            for j in 1...b.count {
                let above = row[j]
                row[j] = min(above + 1, row[j - 1] + 1, diagonal + (a[i - 1] == b[j - 1] ? 0 : 1))
                diagonal = above
                best = min(best, row[j])
            }
            if limit != .max, best > limit { return limit + 1 }
        }
        return row[b.count]
    }

    /// 1 for equal strings, 0 for nothing in common.
    public static func ratio(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let x = Array(a.unicodeScalars), y = Array(b.unicodeScalars)
        let longest = max(x.count, y.count)
        guard longest > 0 else { return 1 }
        return 1 - Double(distance(x, y)) / Double(longest)
    }

    /// The letters that every spelling of a word shares: the mushaf's spelling leaves out many
    /// long vowels that everyday spelling writes (العلمين / العالمين، الصلوة / الصلاة).
    public static func skeleton(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for s in ArabicNormalizer.normalize(text).unicodeScalars {
            switch s.value {
            case 0x0627, 0x0648, 0x064A: continue // ا و ي
            case 0x0628...0x064A: out.append(s)
            default: continue // spaces, digits, brackets
            }
        }
        return String(out)
    }
}
