import Foundation

/// What counts as evidence about the learner. Every mistake goes through this one door before it is kept, whichever screen it comes from, so the
/// review, the plan, the targets and the coach never work on something that wasn't the learner's.
///
/// - What speech recognition heard is not what the learner said: a name never counts, and a single word counts when it goes wrong again.
/// - A model answer is one good answer. Being different from it is no mistake.
/// - A score that nobody measured is not a score (`PracticeSessionRecord.isMeasured`).
/// The server has the same rules (basir/englishnova_evidence.py).
enum Evidence {
    static let aloud: Set<String> = ["النطق", "Pronunciation"]

    /// The mistake as it should be kept, or nil when it proves nothing. `reports`: the recordings so far, this one included.
    static func checked(_ mistake: LearningMistake, reports: [PronunciationReport]) -> LearningMistake? {
        let said = StringSimilarity.normalized(mistake.learnerAnswer), right = StringSimilarity.normalized(mistake.correction)
        guard !right.isEmpty, mistake.learnerAnswer.trimmingCharacters(in: .whitespacesAndNewlines) != mistake.correction.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        var mistake = mistake
        if aloud.contains(mistake.category) { mistake.basis = .heard }
        guard mistake.basis == .heard else { return mistake }
        // Capitals and full stops are not spoken.
        guard said != right else { return nil }
        // Nothing was heard at all, or only in the letters of another alphabet ("لم تُلتقط").
        guard said.range(of: "[a-z]", options: .regularExpression) != nil else { return nil }
        let names = SpokenNames.of(mistake.correction).union(SpokenNames.people.contains(right) ? [right] : [])
        if !names.isEmpty, names.contains(right) || StringSimilarity.normalized(SpokenNames.corrected(mistake.learnerAnswer, for: mistake.correction)) == right { return nil }
        if !right.contains(" "), !PronunciationAnalyzer.isHabit(right, in: reports) { return nil }
        return mistake
    }

    /// What earlier versions kept by mistake. Put behind the learner instead of erased.
    static func cleaned(_ memory: LearnerMemorySnapshot) -> LearnerMemorySnapshot {
        var memory = memory
        memory.mistakes = memory.mistakes.map { old in
            guard !old.resolved, old.basis != .model, checked(old, reports: memory.pronunciationReports) == nil else { return old }
            var old = old
            old.resolved = true
            return old
        }
        return memory
    }

    /// Mistakes that say something about the learner's English.
    static func ofLanguage(_ mistakes: [LearningMistake]) -> [LearningMistake] { mistakes.filter { $0.basis != .model } }

    /// Words that went wrong in two recordings at least, the most frequent first.
    static func weakWords(in reports: [PronunciationReport]) -> [String] {
        let words = reports.flatMap { Set($0.needsPractice.map(\.expected)) }.filter { !$0.isEmpty && !SpokenNames.people.contains($0) }
        return Dictionary(grouping: words) { $0 }.filter { $0.value.count >= 2 }.sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.key < $1.key }.map(\.key)
    }
}

extension UserProgressSnapshot {
    /// Practice whose result says something. What was only done counts for the day, the time and the streak, not for a level.
    var measuredSessions: [PracticeSessionRecord] { practiceSessions.filter { $0.isMeasured != false } }
}
