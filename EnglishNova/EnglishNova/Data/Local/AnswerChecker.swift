import Foundation

/// Marks a sentence the learner wrote. "I'm" and "I am" are the same answer, and so are "color" and "colour";
/// a wrong word never is. A near miss says which words to look at, without giving the answer away.
enum AnswerChecker {
    enum Verdict: Equatable {
        case right
        /// The words of the closest answer that are missing or different, and the learner's words that don't belong.
        case close(missing: [String], extra: [String])
        case wrong
    }

    static func check(_ answer: String, for task: ProduceTask) -> Verdict {
        if task.kind == .pt { return checkExactly(answer, task.answers) }
        let written = plain(answer)
        guard !written.isEmpty else { return .wrong }
        func bare(_ text: String) -> String { text.lowercased().filter { !$0.isWhitespace } }
        // Handing the given text back is no answer, even when it reads the same ("7:15" for "seven fifteen").
        if !task.given.isEmpty, task.kind != .fill, bare(task.given) == bare(answer) { return .wrong }
        // "Make it short: I am late → I'm late": there the short form itself is what is asked for.
        let shortFormAsked = task.given.contains(where: \.isLetter) && task.answers.contains { !variants($0).isDisjoint(with: variants(task.given)) }
        let matches: (String) -> Bool = shortFormAsked
            ? { plain($0) == written }
            : { !variants($0).isDisjoint(with: variants(answer)) }
        if task.answers.contains(where: matches) { return .right }
        return closest(answer, among: task.answers)
    }

    /// Punctuation exercises: capitals and marks count, the style of quotes and spacing doesn't.
    private static func checkExactly(_ answer: String, _ answers: [String]) -> Verdict {
        func clean(_ text: String) -> String {
            straight(text).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let written = clean(answer)
        if answers.contains(where: { clean($0) == written }) { return .right }
        guard let near = answers.first(where: { plain($0) == plain(written) }) else { return closest(written, among: answers) }
        let expected = clean(near).split(separator: " ").map(String.init), got = written.split(separator: " ").map(String.init)
        return .close(missing: zip(expected, got).filter { $0 != $1 }.map { $0.1 }, extra: [])
    }

    /// The nearest answer, comparing full forms: "she doesn't goes" is one word away from "she does not go".
    private static func closest(_ written: String, among answers: [String]) -> Verdict {
        let mine = Array(forms(written).prefix(8))
        var best: (answer: [String], written: [String], distance: Int)?
        for answer in answers.flatMap({ forms($0).prefix(12) }) {
            for own in mine {
                let steps = distance(answer, own)
                if steps < best?.distance ?? .max { best = (answer, own, steps) }
            }
        }
        guard let best, !best.answer.isEmpty else { return .wrong }
        let allowed = best.answer.count <= 2 ? 0 : max(1, best.answer.count / 4)
        let spelling = best.answer.count == best.written.count
            && zip(best.answer, best.written).allSatisfy { $0 == $1 || ($0.count >= 4 && StringSimilarity.score($0, $1) >= 0.7) }
        guard best.distance <= allowed || spelling else { return .wrong }
        return .close(missing: difference(best.answer, best.written), extra: difference(best.written, best.answer))
    }

    private static func difference(_ a: [String], _ b: [String]) -> [String] {
        var rest = b
        return a.filter { word in
            if let index = rest.firstIndex(of: word) { rest.remove(at: index); return false }
            return true
        }
    }

    private static func distance(_ a: [String], _ b: [String]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var next = [i + 1]
            for (j, y) in b.enumerated() { next.append(min(next[j] + 1, row[j + 1] + 1, row[j] + (x == y ? 0 : 1))) }
            row = next
        }
        return row[b.count]
    }

    // MARK: - The same sentence written another way

    private static func straight(_ text: String) -> String {
        text.replacingOccurrences(of: "[’‘ʼ`´]", with: "'", options: .regularExpression)
            .replacingOccurrences(of: "[“”«»]", with: "\"", options: .regularExpression)
    }

    /// Lower-case words. Punctuation, hyphens, spelling by country and digits under 21 don't matter.
    static func plain(_ text: String) -> [String] {
        straight(text).lowercased()
            .replacingOccurrences(of: #"(?<![a-z])'|'(?![a-z])"#, with: " ", options: .regularExpression)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" })
            .map { word in american[String(word)] ?? numbers[String(word)] ?? String(word) }
    }

    /// Every full form a sentence may stand for: "she's" is "she is" or "she has".
    static func variants(_ text: String) -> Set<[String]> { Set(forms(text)) }

    /// The same, the most likely reading of each word first.
    private static func forms(_ text: String) -> [[String]] {
        var all: [[String]] = [[]]
        for word in plain(text) {
            let forms = expanded(word)
            guard all.count * forms.count <= 64 else { all = all.map { $0 + forms[0] }; continue }
            all = forms.flatMap { form in all.map { $0 + form } }
        }
        return all
    }

    private static func expanded(_ word: String) -> [[String]] {
        if let whole = wholeWords[word] { return [whole] }
        for (ending, full) in [("n't", "not"), ("'re", "are"), ("'ll", "will"), ("'ve", "have"), ("'m", "am")] where word.hasSuffix(ending) {
            return [[String(word.dropLast(ending.count)), full]]
        }
        if word.hasSuffix("'s") {
            let stem = String(word.dropLast(2))
            return [[word], [stem, "is"], [stem, "has"]]
        }
        if word.hasSuffix("'d") {
            let stem = String(word.dropLast(2))
            return [[stem, "would"], [stem, "had"]]
        }
        return [[word]]
    }

    private static let wholeWords: [String: [String]] = [
        "can't": ["can", "not"], "cannot": ["can", "not"], "won't": ["will", "not"], "shan't": ["shall", "not"], "let's": ["let", "us"],
        "ok": ["okay"], "mum": ["mom"], "tv": ["television"]
    ]
    private static let numbers: [String: String] = Dictionary(uniqueKeysWithValues: [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen",
        "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"
    ].enumerated().map { ("\($0.offset)", $0.element) })
    private static let american: [String: String] = [
        "colour": "color", "colours": "colors", "favourite": "favorite", "neighbour": "neighbor", "neighbours": "neighbors", "behaviour": "behavior",
        "honour": "honor", "labour": "labor", "flavour": "flavor", "humour": "humor", "rumour": "rumor", "harbour": "harbor", "centre": "center",
        "theatre": "theater", "metre": "meter", "metres": "meters", "kilometre": "kilometer", "kilometres": "kilometers", "litre": "liter", "litres": "liters",
        "grey": "gray", "travelled": "traveled", "travelling": "traveling", "traveller": "traveler", "cancelled": "canceled", "cancelling": "canceling",
        "organise": "organize", "organised": "organized", "realise": "realize", "realised": "realized", "recognise": "recognize", "recognised": "recognized",
        "apologise": "apologize", "apologised": "apologized", "practise": "practice", "practised": "practiced", "practising": "practicing",
        "programme": "program", "cheque": "check", "licence": "license", "defence": "defense", "learnt": "learned", "dreamt": "dreamed", "burnt": "burned",
        "spelt": "spelled", "jewellery": "jewelry", "pyjamas": "pajamas", "storey": "story", "kerb": "curb", "tyre": "tire", "tyres": "tires", "alright": "okay"
    ]
}

/// The checklist of a writing lesson. Scripts/library/manuscripts/make31.py runs the same tests on every model text.
enum WritingCheck {
    /// Nil for a point only the writer can judge.
    static func passes(_ test: String, in text: String) -> Bool? {
        let name = test.prefix { $0 != " " }, argument = String(test.dropFirst(name.count)).trimmingCharacters(in: .whitespaces)
        switch name {
        case "words":
            let limits = argument.split(separator: "-").compactMap { Int($0) }
            guard limits.count == 2, limits[0] <= limits[1] else { return nil }
            return (limits[0]...limits[1]).contains(wordCount(text))
        case "paragraphs":
            return text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count >= Int(argument) ?? 1
        case "sentences":
            return matches(#"[.!?]+(?=\s|$|["”])"#, text) >= Int(argument) ?? 1
        case "has": return argument.components(separatedBy: " / ").contains { contains($0, text) }
        case "none": return !argument.components(separatedBy: " / ").contains { contains($0, text) }
        case "capitals":
            let marked = text.replacingOccurrences(of: #"(?<=[.!?])\s+"#, with: "\u{1}", options: .regularExpression)
            return marked.components(separatedBy: "\u{1}").allSatisfy { sentence in
                sentence.trimmingCharacters(in: .whitespacesAndNewlines).first.map { !$0.isLetter || $0.isUppercase } ?? true
            }
        default: return nil
        }
    }

    static func wordCount(_ text: String) -> Int { text.split(whereSeparator: \.isWhitespace).count }

    private static func contains(_ phrase: String, _ text: String) -> Bool { bare(text).contains(bare(phrase)) }

    private static func bare(_ text: String) -> String {
        " " + text.lowercased().replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "[^a-z0-9']+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) + " "
    }

    private static func matches(_ pattern: String, _ text: String) -> Int {
        (try? NSRegularExpression(pattern: pattern))?.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) ?? 0
    }
}

/// Nothing is mastered on the day it is learned: it must be right again, days later, on other questions.
enum DelayedMastery {
    static let wait: TimeInterval = 3 * 86_400
    static let passMark = 0.7
    /// After the second check the same thing is asked again after two weeks, six weeks, four months, then twice a year: sooner for a learner
    /// whose own results show that they forget faster, later for one who forgets more slowly.
    static let repeats: [Double] = [14, 45, 120, 180]

    enum Stage: Equatable {
        case new, learning, waiting(Date), due, mastered
        /// Mastered some time ago: time to see whether it is still there.
        case recheck

        var isMastered: Bool { self == .mastered || self == .recheck }
        /// A result now is a check, not a first lesson.
        var isAsked: Bool { self == .due || self == .recheck }
    }

    static func laterID(_ id: String) -> String { "later:" + id }
    /// A surprise question about it went wrong.
    static func slipID(_ id: String) -> String { "slip:" + id }

    static func stage(_ id: String, in states: [String: KnowledgeState], now: Date = .now, factor: Double = Forgetting.current()) -> Stage {
        let later = states[laterID(id)]
        if let later, later.kept > 0, let last = later.lastReviewedAt {
            if let slip = states[slipID(id)]?.lastReviewedAt, slip > last { return .recheck }
            return now.timeIntervalSince(last) >= repeats[min(later.kept, repeats.count) - 1] * factor * 86_400 ? .recheck : .mastered
        }
        guard let first = states[id] else { return .new }
        guard first.successes > 0, let studied = first.lastReviewedAt else { return .learning }
        // Forgotten twice in a row since it was studied: a third check would only say the same. It is taught again.
        if let later, (later.failures ?? 0) >= 2, let last = later.lastReviewedAt, last > studied { return .learning }
        // After a failed check: another try tomorrow.
        let ready = max(studied.addingTimeInterval(wait), later?.lastReviewedAt?.addingTimeInterval(86_400) ?? .distantPast)
        return now >= ready ? .due : .waiting(ready)
    }

    static func label(_ stage: Stage, now: Date = .now) -> String? {
        switch stage {
        case .new: return nil
        case .learning: return LE("بدأته ولم تتقنه بعد", "Started, not learned yet")
        case .waiting(let date):
            let days = max(1, Int((date.timeIntervalSince(now) / 86_400).rounded(.up)))
            return days == 1 ? LE("اختبار التثبيت غدًا", "Check again tomorrow") : LfE("اختبار التثبيت بعد %@ أيام", "Check again in %@ days", "\(days)")
        case .due: return LE("حان اختبار التثبيت", "Ready for its second check")
        case .mastered: return LE("متقَن", "Mastered")
        case .recheck: return LE("متقَن، وحان التأكد من بقائه", "Mastered, and time to see that it stayed")
        }
    }
}

extension String {
    /// "____" is read by VoiceOver as nothing, so a gap is said. When there are several, each one has its number.
    var spokenGaps: String {
        let parts = components(separatedBy: "____")
        guard parts.count > 2 else { return parts.joined(separator: LE(" (فراغ) ", " (blank) ")) }
        return parts.enumerated().map { $0 == 0 ? $1 : LfE(" (فراغ %@) ", " (blank %@) ", "\($0)") + $1 }.joined()
    }
}
