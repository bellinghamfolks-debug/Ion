import Foundation

/// Builds extra practice items from a lesson's own vocabulary so every lesson
/// gets matching, listening, dictation, true/false, speaking and guided translation without
/// changing the bundled curriculum file (whose checksum is part of the
/// release fingerprint).
///
/// Output is deterministic for a given lesson: the same learner sees the same
/// items on every attempt, and tests can assert exact results.
enum ExerciseSynthesizer {
    static let maximumPerLesson = 11

    static func exercises(for lesson: Lesson) -> [Exercise] {
        var seenEnglish = Set<String>()
        var seenArabic = Set<String>()
        let words = lesson.vocabulary.filter { word in
            guard isUsable(word) else { return false }
            let english = word.english.lowercased()
            guard !seenEnglish.contains(english), !seenArabic.contains(word.arabic) else { return false }
            seenEnglish.insert(english)
            seenArabic.insert(word.arabic)
            return true
        }
        guard words.count >= 2 else { return [] }
        var generator = SeededGenerator(seed: stableSeed(lesson.id))
        var output: [Exercise] = []

        if words.count >= 3 {
            output.append(matchPairs(lesson: lesson, words: Array(words.prefix(4)), generator: &generator))
        }

        let tfWord = words[Int(generator.next() % UInt64(words.count))]
        output.append(trueFalse(lesson: lesson, word: tfWord, words: words, generator: &generator))

        let listenWord = words[Int(generator.next() % UInt64(words.count))]
        output.append(listenType(lesson: lesson, word: listenWord))

        if let sentence = dictationSentence(for: lesson, words: words) {
            output.append(dictation(lesson: lesson, sentence: sentence))
        }

        output += speaking(lesson: lesson, words: words)
        if let item = sentenceListening(lesson: lesson, words: words, generator: &generator) { output.append(item) }
        output += guidedTranslation(lesson: lesson, words: words)

        return interleaved(Array(output.prefix(maximumPerLesson)))
    }

    /// Speaking items are spread between the others, so no two of the same kind sit side by side.
    private static func interleaved(_ items: [Exercise]) -> [Exercise] {
        var spoken = items.filter { $0.type == .speak }
        let others = items.filter { $0.type != .speak }
        var output: [Exercise] = []
        for item in others {
            output.append(item)
            if !spoken.isEmpty { output.append(spoken.removeFirst()) }
        }
        return output + spoken
    }

    /// Lesson exercises with the synthesized ones woven into the second half,
    /// after the learner has met the words in flashcards and recognition items.
    static func sequence(for lesson: Lesson) -> [Exercise] {
        let base = lesson.exercises
        let extra = exercises(for: lesson)
        guard !extra.isEmpty else { return base }

        // Keep a closing explanation (lesson summary) at the very end.
        var head = base
        var tail: [Exercise] = []
        if let last = head.last, last.type == .explanation, head.count > 1 {
            tail = [head.removeLast()]
        }

        let start = max(1, head.count / 2)
        let span = max(1, head.count - start)
        var result = head
        for (offset, item) in extra.enumerated().reversed() {
            let position = start + (span * (offset + 1)) / (extra.count + 1)
            // Inserting from the last position backwards keeps earlier indices valid.
            result.insert(item, at: min(result.count, position))
        }
        return result + tail
    }

    // MARK: - Builders

    private static func matchPairs(lesson: Lesson, words: [VocabularyWord], generator: inout SeededGenerator) -> Exercise {
        let english = words.map { $0.english }
        let arabic = words.map { $0.arabic }.shuffled(using: &generator)
        let answer = Exercise.encodePairs(words.map { ($0.english, $0.arabic) })
        return Exercise(
            id: "syn-\(lesson.id)-match",
            type: .matchPairs,
            promptAr: LE("صِل كل كلمة بمعناها", "Match each word to its meaning"),
            promptEn: nil,
            answer: answer,
            choices: arabic,
            tokens: english,
            explanationAr: words.map { "\($0.english) = \($0.arabic)" }.joined(separator: "\n"),
            accessibilityHint: LE("اختر معنى كل كلمة من القائمة بجانبها، ثم اضغط تحقق.", "Pick a meaning for each word from its menu, then tap Check."),
            speechText: nil,
            acceptableAnswers: nil
        )
    }

    private static func trueFalse(lesson: Lesson, word: VocabularyWord, words: [VocabularyWord], generator: inout SeededGenerator) -> Exercise {
        let others = words.filter { $0.id != word.id && $0.arabic != word.arabic }
        let useTruth = others.isEmpty || generator.next() % 2 == 0
        let meaning = useTruth ? word.arabic : others[Int(generator.next() % UInt64(others.count))].arabic
        let correct = "\(word.english) = \(word.arabic)"
        return Exercise(
            id: "syn-\(lesson.id)-tf",
            type: .trueFalse,
            promptAr: LfE("هل تعني كلمة «%@»: %@؟", "Does “%@” mean “%@”?", word.english, meaning),
            promptEn: nil,
            answer: useTruth ? "true" : "false",
            choices: ["true", "false"],
            tokens: nil,
            explanationAr: correct,
            accessibilityHint: LE("اختر صح أو خطأ، ثم اضغط تحقق.", "Choose true or false, then tap Check."),
            speechText: word.english,
            acceptableAnswers: nil
        )
    }

    private static func listenType(lesson: Lesson, word: VocabularyWord) -> Exercise {
        Exercise(
            id: "syn-\(lesson.id)-listen",
            type: .listenType,
            promptAr: LE("استمع، ثم اكتب الكلمة التي سمعتها", "Listen, then type the word you hear"),
            promptEn: nil,
            answer: word.english,
            choices: nil,
            tokens: nil,
            explanationAr: "\(word.english) = \(word.arabic)",
            accessibilityHint: LE("شغّل الصوت، ثم اكتب الكلمة بالإنجليزية.", "Play the audio, then type the word in English."),
            speechText: word.english,
            acceptableAnswers: nil
        )
    }

    private static func dictation(lesson: Lesson, sentence: String) -> Exercise {
        Exercise(
            id: "syn-\(lesson.id)-dictation",
            type: .dictation,
            promptAr: LE("إملاء: استمع إلى الجملة واكتبها كاملة", "Dictation: listen and type the whole sentence"),
            promptEn: nil,
            answer: sentence,
            choices: nil,
            tokens: nil,
            explanationAr: sentence,
            accessibilityHint: LE("شغّل الجملة مرة أو أكثر، ثم اكتبها بالإنجليزية.", "Play the sentence as often as you need, then type it in English."),
            speechText: sentence,
            acceptableAnswers: nil
        )
    }

    /// Four spoken items of three kinds: read aloud, repeat by ear, and recall a word from its meaning. With the
    /// lesson's own speaking item that makes five. Every sentence is a different one from the lesson.
    private static func speaking(lesson: Lesson, words: [VocabularyWord]) -> [Exercise] {
        let used = Set(lesson.exercises.filter { $0.type == .speak }.map { StringSimilarity.normalized($0.answer) })
        let sentences = words.filter { isSpeakable($0.example) && !used.contains(StringSimilarity.normalized($0.example)) }
        func item(_ kind: String, _ promptAr: String, _ promptEn: String?, _ answer: String, _ explanation: String, _ hint: String) -> Exercise {
            Exercise(id: "syn-\(lesson.id)-speak-\(kind)", type: .speak, promptAr: promptAr, promptEn: promptEn, answer: answer, choices: nil, tokens: nil,
                     explanationAr: explanation, accessibilityHint: hint, speechText: answer, acceptableAnswers: nil)
        }
        let hint = LE("اسمع النموذج إن احتجت، ثم سجّل صوتك.", "Hear the model if you need it, then record yourself.")
        var output: [Exercise] = []
        if let word = sentences.first {
            output.append(item("read", LE("اقرأ الجملة بصوت مسموع", "Read the sentence aloud"), word.example, word.example, word.exampleArabic, hint))
        }
        if let word = words.last {
            output.append(item("recall", LfE("قل بالإنجليزية كلمة أو عبارة من هذا الدرس معناها: %@", "Say in English the word or phrase from this lesson that means: %@", word.arabic),
                               nil, word.english, "\(word.english) = \(word.arabic)", hint))
        }
        if sentences.count > 1 {
            let word = sentences[1]
            output.append(item("echo", LE("استمع إلى الجملة دون نصها، ثم كررها", "Listen to the sentence without its text, then repeat it"), nil, word.example,
                               "\(word.example)\n\(word.exampleArabic)", LE("شغّل النموذج أولًا، ثم سجّل صوتك.", "Play the model first, then record yourself.")))
        }
        if sentences.count > 2 {
            let word = sentences[sentences.count - 1]
            output.append(item("fluent", LE("قل الجملة دفعة واحدة دون توقف بين الكلمات", "Say the sentence in one go, without stopping between words"), word.example,
                               word.example, word.exampleArabic, hint))
        }
        return output
    }

    /// Hear a whole sentence and choose what it means.
    private static func sentenceListening(lesson: Lesson, words: [VocabularyWord], generator: inout SeededGenerator) -> Exercise? {
        var seen = Set<String>()
        let usable = words.filter { isSpeakable($0.example) && !$0.exampleArabic.isEmpty && seen.insert($0.exampleArabic).inserted }
        guard usable.count >= 3 else { return nil }
        let chosen = Array(usable.shuffled(using: &generator).prefix(3))
        return Exercise(id: "syn-\(lesson.id)-sentence", type: .listenAndChoose, promptAr: LE("استمع إلى الجملة واختر معناها", "Listen to the sentence and choose its meaning"),
                        promptEn: nil, answer: chosen[0].exampleArabic, choices: chosen.map(\.exampleArabic).shuffled(using: &generator), tokens: nil,
                        explanationAr: "\(chosen[0].example)\n\(chosen[0].exampleArabic)",
                        accessibilityHint: LE("شغّل الجملة، ثم اختر معناها.", "Play the sentence, then choose its meaning."), speechText: chosen[0].example, acceptableAnswers: nil)
    }

    static func guidedTranslations(forLessonID id: String) -> Int {
        switch id.prefix(2) {
        case "b2", "c1": return 2
        case "a2", "b1": return 1
        default: return 0  // A0 and A1 lessons already have four translation items of their own
        }
    }

    /// From Arabic into English, one key phrase at a time: the rest of the sentence is given, so there is one right answer.
    private static func guidedTranslation(lesson: Lesson, words: [VocabularyWord]) -> [Exercise] {
        words.reversed().compactMap { word -> Exercise? in
            guard isSpeakable(word.example), !word.exampleArabic.isEmpty,
                  let range = word.example.range(of: #"(?<![A-Za-z])"# + NSRegularExpression.escapedPattern(for: word.english) + #"(?![A-Za-z])"#,
                                                 options: [.regularExpression, .caseInsensitive]) else { return nil }
            return Exercise(id: "syn-\(lesson.id)-translate-\(word.id)", type: .fillBlank,
                            promptAr: LfE("أكمل ترجمة الجملة: %@", "Complete the translation of: %@", word.exampleArabic),
                            promptEn: word.example.replacingCharacters(in: range, with: "____"), answer: String(word.example[range]), choices: nil, tokens: nil,
                            explanationAr: "\(word.example)\n\(word.exampleArabic)",
                            accessibilityHint: LE("اكتب الكلمة أو العبارة الناقصة بالإنجليزية.", "Type the missing English word or phrase."),
                            speechText: word.example, acceptableAnswers: nil)
        }
        .prefix(guidedTranslations(forLessonID: lesson.id)).map { $0 }
    }

    // MARK: - Helpers

    private static func isSpeakable(_ sentence: String) -> Bool {
        (4...14).contains(sentence.split(separator: " ").count) && sentence.range(of: #"[؀-ۿ]"#, options: .regularExpression) == nil
            && !sentence.lowercased().contains("key word")
    }

    private static func isUsable(_ word: VocabularyWord) -> Bool {
        let english = word.english.trimmingCharacters(in: .whitespacesAndNewlines)
        let arabic = word.arabic.trimmingCharacters(in: .whitespacesAndNewlines)
        // `|` and `=` are the matchPairs encoding separators.
        return !english.isEmpty && !arabic.isEmpty
            && !english.contains("|") && !english.contains("=")
            && !arabic.contains("|") && !arabic.contains("=")
    }

    /// A real sentence from the lesson: prefer the arrange-words answer, then
    /// a vocabulary example that is not one of the generic "key word" fillers.
    static func dictationSentence(for lesson: Lesson, words: [VocabularyWord]) -> String? {
        let candidates = lesson.exercises.filter { $0.type == .arrangeWords }.map(\.answer)
            + words.map(\.example)
            + lesson.exercises.filter { $0.type == .translation }.map(\.answer)
        return candidates
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { sentence in
                let count = sentence.split(separator: " ").count
                let lower = sentence.lowercased()
                return (3...12).contains(count)
                    && !lower.contains("key word")
                    && !lower.contains("today’s")
                    && !lower.contains("today's")
                    && sentence.range(of: #"[؀-ۿ]"#, options: .regularExpression) == nil
            }
    }

    /// FNV-1a; `String.hashValue` is randomized per launch and unusable here.
    static func stableSeed(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }
}

/// SplitMix64 — tiny, deterministic and good enough for shuffling choices.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
