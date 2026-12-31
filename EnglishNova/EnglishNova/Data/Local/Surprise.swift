import Foundation

/// A few questions on old things, on a day nobody expects. A test one prepares for shows what was prepared;
/// this one shows what is still there.
enum Surprise {
    static let resultID = LibraryBookmarks.knowledgeID("surprise")
    static let every = 9.0, latest = 16.0, minutes = 4

    struct Ask: Equatable {
        let task: ProduceTask
        /// The word's card, or the rule's id.
        var card: String?
        var rule: String?
    }

    private static func words(_ cards: [ReviewCard], _ now: Date) -> [ReviewCard] {
        cards.filter { card in
            card.stabilityDays >= 14 && card.repetitions >= 3 && WordCheck.isTypable(card.word.english) && (card.lastReviewedAt.map { now.timeIntervalSince($0) >= 6 * 86_400 } ?? false)
        }
    }

    private static func rules(_ lessons: [GrammarLesson], _ states: [String: KnowledgeState], _ now: Date) -> [GrammarLesson] {
        lessons.filter { lesson in
            let id = LibraryBookmarks.knowledgeID(lesson.id)
            guard DelayedMastery.stage(id, in: states, now: now).isMastered, let last = states[DelayedMastery.laterID(id)]?.lastReviewedAt else { return false }
            return now.timeIntervalSince(last) >= 10 * 86_400 && !lesson.later.isEmpty
        }
    }

    static func isDue(cards: [ReviewCard], lessons: [GrammarLesson], states: [String: KnowledgeState], now: Date = .now) -> Bool {
        guard words(cards, now).count + rules(lessons, states, now).count * 2 >= 8 else { return false }
        guard let last = states[resultID]?.lastReviewedAt else { return true }
        let days = now.timeIntervalSince(last) / 86_400
        // Not on a fixed day: otherwise it would stop being a surprise.
        return days >= latest || (days >= every && ExerciseSynthesizer.stableSeed("surprise" + DayPlanStore.dayKey(now)) % 3 == 0)
    }

    /// Four words and three sentences at most, another choice every time.
    static func asks(cards: [ReviewCard], lessons: [GrammarLesson], states: [String: KnowledgeState], now: Date = .now) -> [Ask] {
        var generator = SeededGenerator(seed: ExerciseSynthesizer.stableSeed("asks" + DayPlanStore.dayKey(now)))
        let sentences = rules(lessons, states, now).shuffled(using: &generator).prefix(3).compactMap { lesson -> Ask? in
            lesson.later.filter { $0.kind != .say }.shuffled(using: &generator).first.map { Ask(task: $0, rule: lesson.id) }
        }
        let old = words(cards, now).shuffled(using: &generator).prefix(7 - sentences.count).map { card -> Ask in
            let word = card.word.english
            return Ask(task: ProduceTask(kind: .tr, ask: LE("اكتبها بالإنجليزية.", "Write it in English."), given: card.word.arabic + LE("، ", ", ") + WordCheck.hint(word),
                                         answers: [word, "to " + word, "a " + word, "the " + word], why: card.word.example.isEmpty ? word : card.word.example), card: card.id)
        }
        return Array(old.prefix(4)) + sentences + Array(old.dropFirst(4))
    }
}
