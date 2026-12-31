import Foundation

/// Questions made from real example sentences: the word is taken out and its meaning is given, so near-synonyms can't both fit.
enum ClozeQuiz {
    static func make(_ words: [VocabularyWord], limit: Int = 10, seed: String? = nil) -> [LibraryQuiz] {
        guard words.count >= 3, let first = words.first else { return [] }
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed(seed ?? first.id))
        var used = Set<String>()
        let items: [LibraryQuiz] = words.compactMap { word in
            guard used.insert(word.example).inserted,
                  let range = word.example.range(of: #"(?<![A-Za-z])"# + NSRegularExpression.escapedPattern(for: word.english) + #"(?![A-Za-z])"#,
                                                 options: [.regularExpression, .caseInsensitive]) else { return nil }
            // Wrong choices are the same part of speech when there are enough of them.
            let others = words.filter { $0.english.lowercased() != word.english.lowercased() && $0.arabic != word.arabic }.shuffled(using: &generator)
            let near = others.filter { $0.partOfSpeech == word.partOfSpeech } + others.filter { $0.partOfSpeech != word.partOfSpeech }
            let wrong = near.prefix(2).map(\.english)
            guard wrong.count == 2 else { return nil }
            return LibraryQuiz(q: "\(word.example.replacingCharacters(in: range, with: "____")) (\(word.arabic))",
                               choices: ([word.english] + wrong).shuffled(using: &generator), answer: word.english, why: word.exampleArabic)
        }
        return Array(items.prefix(limit))
    }
}

/// A unit's mastery test: which words the learner still doesn't own, and which lessons teach them.
enum UnitMastery {
    static let passMark = 0.8
    static func knowledgeID(_ unit: CourseUnit) -> String { "unit-test:" + unit.id }

    struct Paper {
        let choice: [LibraryQuiz]
        /// Arabic to English, typed.
        let typed: [VocabularyWord]
    }

    static func paper(for unit: CourseUnit, attempt: Int) -> Paper {
        var seen = Set<String>()
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed("\(unit.id)-\(attempt)"))
        let words = unit.lessons.flatMap(\.vocabulary).filter { seen.insert($0.english.lowercased()).inserted }.shuffled(using: &generator)
        let typed = Array(words.prefix(6))
        let rest = words.count >= 12 ? Array(words.dropFirst(6)) : words
        return Paper(choice: ClozeQuiz.make(rest, limit: 10, seed: "\(unit.id)-\(attempt)"), typed: typed)
    }

    static func lessons(teaching words: Set<String>, in unit: CourseUnit) -> [Lesson] {
        unit.lessons.filter { $0.vocabulary.contains { words.contains($0.english) } || $0.exercises.contains { [.translation, .arrangeWords].contains($0.type) && words.contains($0.answer) } }
    }

    /// Whole sentences to write, one from each lesson in turn. Words alone don't show that a unit's grammar is known,
    /// so nobody skips a unit without them.
    static func sentences(for unit: CourseUnit, attempt: Int, limit: Int = 6) -> [Exercise] {
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed("\(unit.id)-sentences-\(attempt)"))
        var lists = unit.lessons.map { lesson in
            // From B2 the lessons have no translation, so their sentences are built from their words.
            let whole = lesson.exercises.filter { $0.type == .translation }
            return (whole.isEmpty ? lesson.exercises.filter { $0.type == .arrangeWords } : whole).shuffled(using: &generator)
        }, result: [Exercise] = [], seen = Set<String>()
        while result.count < limit, lists.contains(where: { !$0.isEmpty }) {
            for index in lists.indices where !lists[index].isEmpty && result.count < limit {
                let next = lists[index].removeFirst()
                if seen.insert(next.answer.lowercased()).inserted { result.append(next) }
            }
        }
        return result
    }
}

/// What the learner is about to forget, and an honest estimate of when they reach the next level.
enum ProgressForecast {
    /// Not due yet, but likely to be forgotten within `days` (retention falling under the target).
    static func fading(_ cards: [ReviewCard], within days: Double = 3, now: Date = .now) -> [ReviewCard] {
        cards.filter { card in
            card.lastReviewedAt != nil && card.dueDate > now
                && AdaptiveReviewEngine.retrievability(for: card, at: now.addingTimeInterval(days * 86_400)) < AdaptiveReviewEngine.targetRetention - 0.02
        }
        .sorted { AdaptiveReviewEngine.retrievability(for: $0, at: now) < AdaptiveReviewEngine.retrievability(for: $1, at: now) }
    }

    /// A word is mastered once it is remembered for three weeks or more; seen once is not learned.
    static func isMastered(_ card: ReviewCard) -> Bool { card.stabilityDays >= 21 && card.repetitions >= 3 }

    struct Board: Equatable {
        let mastered: Int
        let learning: Int
        let shaky: Int
        let lessonsLeft: Int
        /// Lessons finished a week over the last four weeks.
        let lessonsPerWeek: Double
        /// Nil when there isn't enough recent study to predict honestly.
        let nextLevelDate: Date?
    }

    static func board(cards: [ReviewCard], course: CourseLevel?, progress: UserProgressSnapshot, now: Date = .now) -> Board {
        let mastered = cards.filter(isMastered).count
        let shaky = cards.filter { !isMastered($0) && $0.lapses >= 2 }.count
        let left = (course?.units.flatMap(\.lessons) ?? []).filter { !Journey.isOver($0, progress) }.count
        let start = now.addingTimeInterval(-28 * 86_400)
        let recent = progress.lessons.values.filter { ($0.completedAt ?? .distantPast) >= start }.count
        let pace = Double(recent) / 4
        // Under three lessons in four weeks, any date would be a guess.
        let date = left > 0 && recent >= 3 ? now.addingTimeInterval(Double(left) / pace * 7 * 86_400) : nil
        return Board(mastered: mastered, learning: cards.count - mastered - shaky, shaky: shaky, lessonsLeft: left, lessonsPerWeek: pace, nextLevelDate: date)
    }
}
