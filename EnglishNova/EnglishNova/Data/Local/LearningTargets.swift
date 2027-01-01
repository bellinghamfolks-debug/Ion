import Foundation

/// A kind of mistake worth working on by itself, and what in the app teaches it.
/// The server names the same topics (basir/englishnova_learner.py), so mistakes from other devices and calls join these.
enum TargetTopic: String, CaseIterable, Codable, Hashable {
    case articles, be, thirdPerson = "third-person", questions, plural, past, continuous, perfect, future
    case prepositions, pronouns, comparison, modals, gerund, conditionals, passive, wordOrder = "word-order", spelling
    case soundTH = "sound-th", soundPB = "sound-p-b", soundVF = "sound-v-f", soundSH = "sound-ch-sh", soundNG = "sound-ng"

    var title: String {
        switch self {
        case .articles: return LE("a وan وthe", "a, an and the")
        case .be: return LE("am وis وare", "am, is and are")
        case .thirdPerson: return LE("حرف s مع المفرد الغائب", "the third-person s")
        case .questions: return LE("السؤال والنفي بـ do وdoes", "questions and negatives with do and does")
        case .plural: return LE("المفرد والجمع", "singular and plural")
        case .past: return LE("صيغة الماضي", "the past tense")
        case .continuous: return LE("المضارع المستمر", "the present continuous")
        case .perfect: return LE("المضارع التام", "the present perfect")
        case .future: return LE("الحديث عن المستقبل", "talking about the future")
        case .prepositions: return LE("حروف الجر", "prepositions")
        case .pronouns: return LE("الضمائر", "pronouns")
        case .comparison: return LE("المقارنة والتفضيل", "comparisons")
        case .modals: return LE("can وmust وshould", "can, must and should")
        case .gerund: return LE("الفعل مع ing أو to", "verbs with -ing or to")
        case .conditionals: return LE("الجمل الشرطية", "conditional sentences")
        case .passive: return LE("المبني للمجهول", "the passive")
        case .wordOrder: return LE("ترتيب الكلمات", "word order")
        case .spelling: return LE("الإملاء", "spelling")
        case .soundTH: return LE("صوت th", "the th sound")
        case .soundPB: return LE("الفرق بين p وb", "p and b")
        case .soundVF: return LE("الفرق بين v وf", "v and f")
        case .soundSH: return LE("الفرق بين ch وsh", "ch and sh")
        case .soundNG: return LE("صوت ng", "the ng sound")
        }
    }

    /// How much a mistake here gets in the way of being understood.
    var impact: Double {
        switch self {
        case .wordOrder, .past, .questions, .pronouns: return 1.4
        case .be, .future, .modals, .conditionals, .soundPB, .soundVF, .soundSH: return 1.2
        case .continuous, .perfect, .passive, .comparison, .prepositions, .soundTH, .soundNG, .plural: return 1
        case .gerund, .thirdPerson, .articles, .spelling: return 0.8
        }
    }

    /// Grammar lessons for it, easiest first.
    var grammar: [String] {
        switch self {
        case .articles: return ["g-a1-02"]
        case .be: return ["g-a1-01", "g-a2-01"]
        case .thirdPerson: return ["g-a1-05"]
        case .questions: return ["g-a1-06", "g-a2-04"]
        case .plural: return ["g-a1-03", "g-a1-04", "g-a2-08"]
        case .past: return ["g-a2-02", "g-a2-03", "g-a2-04", "g-b1-04"]
        case .continuous: return ["g-a1-09"]
        case .perfect: return ["g-b1-01", "g-b1-02", "g-b1-03"]
        case .future: return ["g-a2-05", "g-a2-06"]
        case .prepositions: return ["g-a2-11", "g-a2-12"]
        case .pronouns: return ["g-a1-08", "g-a1-11"]
        case .comparison: return ["g-a2-09", "g-a2-10"]
        case .modals: return ["g-a1-10", "g-a2-14"]
        case .gerund: return ["g-b1-10"]
        case .conditionals: return ["g-b1-06", "g-b1-07", "g-b2-02"]
        case .passive: return ["g-b1-08", "g-b2-05"]
        case .wordOrder: return ["g-a2-13", "g-a1-06"]
        case .spelling, .soundTH, .soundPB, .soundVF, .soundSH, .soundNG: return []
        }
    }

    var contrast: [String] {
        switch self {
        case .articles: return ["02"]
        case .be: return ["01"]
        case .thirdPerson: return ["03"]
        case .questions: return ["07", "08"]
        case .plural: return ["06", "22"]
        case .past: return ["10"]
        case .continuous: return ["09"]
        case .perfect: return ["11"]
        case .prepositions: return ["12", "13"]
        case .pronouns: return ["16", "17"]
        case .comparison: return ["24"]
        case .modals: return ["19"]
        case .gerund: return ["27"]
        case .conditionals: return ["25"]
        case .passive: return ["26"]
        case .wordOrder: return ["04", "05"]
        default: return []
        }
    }

    /// The drill of the sound inside sentences.
    var drills: [String] {
        switch self {
        case .soundTH: return ["drill-s-04", "drill-s-05"]
        case .soundPB: return ["drill-s-02", "drill-s-01"]
        case .soundVF: return ["drill-s-03"]
        case .soundSH: return ["drill-s-14"]
        case .soundNG: return ["drill-s-10"]
        default: return []
        }
    }

    var sounds: [String] {
        switch self {
        case .soundTH: return ["th-voiceless", "th-voiced"]
        case .soundPB: return ["p-b"]
        case .soundVF: return ["v-f"]
        case .soundSH: return ["ch-sh"]
        case .soundNG: return ["ng"]
        default: return []
        }
    }

    /// The content that teaches it. When the day needs something of the same kind, this comes first.
    var content: Set<String> { Set(grammar + contrast + drills) }
    var isSound: Bool { !sounds.isEmpty }
    /// It has sentences of its own to practise. Spelling is practised with the missed items themselves.
    var hasPractice: Bool { !grammar.isEmpty || !drills.isEmpty }
    var practiceID: String { LibraryBookmarks.knowledgeID("target-" + rawValue) }

    /// Results that show it was right.
    var evidence: Set<String> {
        let ids = (grammar + contrast + drills + sounds).map(LibraryBookmarks.knowledgeID)
        return Set(ids + ids.map(DelayedMastery.laterID) + [practiceID])
    }

    /// Repeating a sound without an assessment is worth 0.7, and must be able to count.
    var passMark: Double { isSound ? 0.7 : 0.8 }
}

/// A mistake made three times becomes a target, and stays one until it goes right on two different days.
struct LearningTarget: Codable, Hashable, Identifiable {
    var topic: TargetTopic
    var count: Int
    var since: Date
    /// Days it went right since then: nought or one, because two end it.
    var successes: Int
    var id: String { topic.rawValue }
}

enum LearningTargets {
    static let threshold = 3
    static let days = 30

    static func active(mistakes: [LearningMistake], sessions: [PracticeSessionRecord], titles: [String: String] = [:], server: [String: Int] = [:],
                       now: Date = .now, limit: Int = 3) -> [LearningTarget] {
        let start = now.addingTimeInterval(-Double(days) * 86_400)
        var byTopic: [TargetTopic: [LearningMistake]] = [:]
        for mistake in mistakes where mistake.createdAt >= start {
            if let topic = Self.topic(of: mistake, titles: titles) { byTopic[topic, default: []].append(mistake) }
        }
        var found: [(target: LearningTarget, last: Date)] = []
        for topic in TargetTopic.allCases {
            let list = (byTopic[topic] ?? []).sorted { $0.createdAt < $1.createdAt }
            // Days it went right, each day once.
            let right = Dictionary(grouping: sessions.filter { topic.evidence.contains($0.sourceID) && $0.score >= topic.passMark }) { $0.createdAt.startOfDay }
                .compactMap { $0.value.map(\.createdAt).min() }.sorted()
            if let target = walk(topic, list, right) { found.append((target, list.last?.createdAt ?? target.since)); continue }
            // Known only from another device or from calls.
            if let count = server[topic.rawValue], count >= threshold, right.filter({ $0 >= now.addingTimeInterval(-7 * 86_400) }).count < 2, list.count < threshold {
                found.append((LearningTarget(topic: topic, count: count, since: now, successes: 0), .distantPast))
            }
        }
        // What stops people from understanding comes before what only sounds wrong.
        func weight(_ target: LearningTarget) -> Double { Double(min(target.count, 9)) * target.topic.impact }
        return found.sorted { weight($0.target) != weight($1.target) ? weight($0.target) > weight($1.target) : $0.last > $1.last }.prefix(limit).map(\.target)
    }

    /// Every topic that was ever a target, and how many of them are behind the learner.
    static func history(mistakes: [LearningMistake], sessions: [PracticeSessionRecord]) -> (found: Int, solved: Int) {
        var byTopic: [TargetTopic: [LearningMistake]] = [:]
        for mistake in mistakes { if let topic = Self.topic(of: mistake) { byTopic[topic, default: []].append(mistake) } }
        var found = 0, solved = 0
        for (topic, list) in byTopic where list.reduce(0, { $0 + times($1) }) >= threshold {
            let right = Dictionary(grouping: sessions.filter { topic.evidence.contains($0.sourceID) && $0.score >= topic.passMark }) { $0.createdAt.startOfDay }
                .compactMap { $0.value.map(\.createdAt).min() }.sorted()
            found += 1
            if walk(topic, list.sorted { $0.createdAt < $1.createdAt }, right) == nil { solved += 1 }
        }
        return (found, solved)
    }

    private static func walk(_ topic: TargetTopic, _ mistakes: [LearningMistake], _ right: [Date]) -> LearningTarget? {
        var count = 0, since: Date?, cleared = Date.distantPast
        for mistake in mistakes where mistake.createdAt > cleared {
            count += times(mistake)
            guard count >= threshold else { continue }
            let began = since ?? mistake.createdAt
            since = began
            let days = right.filter { $0 > began }
            if days.count >= 2 { cleared = days[1]; count = 0; since = nil }
        }
        guard let since else { return nil }
        return LearningTarget(topic: topic, count: count, since: since, successes: right.filter { $0 > since }.count)
    }

    /// Marking a mistake as solved adds one to its counter; that one is not a mistake.
    private static func times(_ mistake: LearningMistake) -> Int { mistake.resolved ? max(1, mistake.reviewCount) : mistake.reviewCount + 1 }

    // MARK: - Naming a mistake

    static func topic(of mistake: LearningMistake, titles: [String: String] = [:]) -> TargetTopic? {
        if ["النطق", "Pronunciation"].contains(mistake.category) { return sound(expected: mistake.correction, heard: mistake.learnerAnswer) }
        // A sentence that a machine wrote down proves no rule of grammar or spelling, and a model answer proves nothing at all.
        if mistake.basis != nil { return nil }
        if let topic = compare(answer: mistake.learnerAnswer, correction: mistake.correction, prompt: mistake.prompt) { return topic }
        // A sentence missed inside a grammar lesson belongs to that lesson's rule.
        guard let lesson = titles[mistake.source] else { return nil }
        return TargetTopic.allCases.first { $0.grammar.contains(lesson) }
    }

    static func sound(expected: String, heard: String) -> TargetTopic? {
        let word = expected.lowercased(), said = heard.lowercased()
        guard said.range(of: "[a-z]", options: .regularExpression) != nil, word != said else { return nil }
        func count(_ letters: String, _ text: String) -> Int { text.components(separatedBy: letters).count - 1 }
        if count("th", word) > count("th", said) { return .soundTH }
        if count("v", word) > count("v", said), count("f", said) > count("f", word) { return .soundVF }
        if count("p", word) > count("p", said), count("b", said) > count("b", word) { return .soundPB }
        if count("b", word) > count("b", said), count("p", said) > count("p", word) { return .soundPB }
        if (count("ch", word) > count("ch", said) && count("sh", said) > count("sh", word)) || (count("sh", word) > count("sh", said) && count("ch", said) > count("ch", word)) { return .soundSH }
        if count("ng", word) > count("ng", said) { return .soundNG }
        return nil
    }

    private static let articles: Set<String> = ["a", "an", "the"]
    private static let prepositions: Set<String> = ["in", "on", "at", "to", "for", "from", "of", "with", "by", "into", "about", "since", "during", "until"]
    private static let pronouns: Set<String> = ["i", "me", "my", "mine", "he", "him", "his", "she", "her", "hers", "they", "them", "their", "theirs",
                                                "we", "us", "our", "ours", "you", "your", "yours", "it", "its", "myself", "himself", "herself"]
    private static let modals: Set<String> = ["can", "could", "must", "should", "may", "might"]
    private static let comparing: Set<String> = ["more", "most", "than", "better", "best", "worse", "worst", "less", "least"]
    private static let singular: Set<String> = ["he", "she", "it", "who", "everyone", "nobody", "somebody", "someone", "everybody", "this", "that"]
    /// Past forms whose base is another word.
    private static let irregular: [String: String] = [
        "went": "go", "saw": "see", "took": "take", "came": "come", "got": "get", "made": "make", "said": "say", "told": "tell", "gave": "give",
        "found": "find", "thought": "think", "knew": "know", "ate": "eat", "drank": "drink", "drove": "drive", "wrote": "write", "bought": "buy",
        "brought": "bring", "left": "leave", "felt": "feel", "met": "meet", "paid": "pay", "sent": "send", "slept": "sleep", "spoke": "speak",
        "spent": "spend", "stood": "stand", "sat": "sit", "ran": "run", "began": "begin", "broke": "break", "chose": "choose", "fell": "fall",
        "flew": "fly", "forgot": "forget", "had": "have", "heard": "hear", "kept": "keep", "lost": "lose", "sold": "sell", "swam": "swim",
        "taught": "teach", "understood": "understand", "woke": "wake", "won": "win", "wore": "wear", "did": "do", "built": "build", "caught": "catch"
    ]

    /// Names a mistake from the words that differ. Says nothing when it isn't sure.
    static func compare(answer: String, correction: String, prompt: String = "") -> TargetTopic? {
        var right = words(correction), wrong = words(answer), before = ""
        guard !right.isEmpty, !wrong.isEmpty else { return nil }
        // Only the gap was written, and the correction is the whole sentence.
        if prompt.contains("____"), right.count > wrong.count {
            let line = prompt.components(separatedBy: "\n").last { $0.contains("____") } ?? ""
            let parts = line.components(separatedBy: "____")
            if parts.count == 2 {
                let start = words(parts[0]), end = words(parts[1])
                if right.count >= start.count + end.count, Array(right.prefix(start.count)) == start, Array(right.suffix(end.count)) == end {
                    before = start.last ?? ""
                    right = Array(right.dropFirst(start.count).dropLast(end.count))
                }
            }
        }
        var missing = right, extra: [String] = []
        for word in wrong { if let index = missing.firstIndex(of: word) { missing.remove(at: index) } else { extra.append(word) } }
        if missing.isEmpty, extra.isEmpty { return right == wrong ? nil : .wordOrder }
        guard missing.count + extra.count <= 4 else { return nil }
        let changed = Set(missing + extra)
        func only(_ set: Set<String>) -> Bool { changed.isSubset(of: set) }

        if only(articles) { return .articles }
        if only(["am", "is", "are"]) { return .be }
        if only(["was", "were"]) || (changed.isSubset(of: ["am", "is", "are", "was", "were"]) && !changed.isDisjoint(with: ["was", "were"])) { return .past }
        if only(prepositions) { return .prepositions }
        if only(pronouns) { return .pronouns }
        if right.contains("if"), !changed.isDisjoint(with: ["would", "will", "had"]) { return .conditionals }
        if !changed.isDisjoint(with: ["will", "going"]) { return .future }
        if !changed.isDisjoint(with: comparing) { return .comparison }
        if only(modals.union(["have", "to", "has"])), !changed.isDisjoint(with: modals) || changed == ["to"] { return .modals }
        if !changed.isDisjoint(with: ["do", "does"]) { return .questions }
        if only(["have", "has", "had"]) { return .perfect }

        guard let good = missing.first(where: { !articles.contains($0) }), let bad = extra.first(where: { !articles.contains($0) }) else {
            if missing.contains(where: { $0.hasSuffix("ing") }) || !changed.isDisjoint(with: ["am", "is", "are"]) { return .continuous }
            return nil
        }
        if let place = right.firstIndex(of: good), place > 0 { before = right[place - 1] }
        if good.hasSuffix("ing") != bad.hasSuffix("ing"), good.count > 4 || bad.count > 4 {
            return ["am", "is", "are"].contains(before) || !changed.isDisjoint(with: ["am", "is", "are"]) ? .continuous : .gerund
        }
        // "goed" and "go" are both a missed "went".
        if let base = irregular[good], bad.hasPrefix(base) { return .past }
        if isRegularPast(good, of: bad) || isRegularPast(bad, of: good) { return .past }
        if good == plural(bad) || bad == plural(good) {
            // "she work" and "they works" are the verb; "two car" is the noun.
            if singular.contains(before) || ["i", "you", "we", "they"].contains(before) { return .thirdPerson }
            return .plural
        }
        if (good.hasSuffix("er") || good.hasSuffix("est")) && good.hasPrefix(String(bad.prefix(3))) { return .comparison }
        return min(good.count, bad.count) >= 4 && distance(good, bad) <= 2 ? .spelling : nil
    }

    private static func words(_ text: String) -> [String] {
        var value = " " + text.lowercased().replacingOccurrences(of: "’", with: "'") + " "
        for (short, long) in [("won't", "will not"), ("can't", "can not"), ("n't", " not"), ("i'm", "i am"), ("'re", " are"), ("'ve", " have"), ("'ll", " will"),
                              ("it's", "it is"), ("he's", "he is"), ("that's", "that is"), ("there's", "there is"), ("what's", "what is"), ("where's", "where is")] {
            value = value.replacingOccurrences(of: short, with: long)
        }
        return value.components(separatedBy: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz'").inverted).filter { !$0.isEmpty && $0 != "'" }
    }

    private static func plural(_ word: String) -> String {
        if word.hasSuffix("y"), let before = word.dropLast().last, !"aeiou".contains(before) { return String(word.dropLast()) + "ies" }
        let hissing = ["s", "x", "z", "o", "ch", "sh"].contains { word.hasSuffix($0) }
        return word + (hissing ? "es" : "s")
    }

    private static func isRegularPast(_ past: String, of base: String) -> Bool {
        // "need" and "needs" are not a past and its base.
        guard past.hasSuffix("ed"), !base.hasSuffix("ed"), past.count > base.count else { return false }
        return past.prefix(3) == base.prefix(3)
    }

    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        guard !x.isEmpty, !y.isEmpty else { return max(x.count, y.count) }
        var row = Array(0...y.count)
        for i in 1...x.count {
            var last = row[0]
            row[0] = i
            for j in 1...y.count {
                let old = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, last + (x[i - 1] == y[j - 1] ? 0 : 1))
                last = old
            }
        }
        return row[y.count]
    }

    /// Six sentences on the topic, different every day.
    static func practice(_ topic: TargetTopic, from lessons: [GrammarLesson], date: Date = .now) -> [ProduceTask] {
        let own = topic.grammar.compactMap { id in lessons.first { $0.id == id } }.flatMap { $0.produce + $0.later }
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed("target" + topic.rawValue + DayPlanStore.dayKey(date)))
        return Array(own.shuffled(using: &generator).prefix(6))
    }
}
