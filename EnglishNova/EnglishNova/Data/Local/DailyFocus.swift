import Foundation

/// The part of today's session that follows the learner's own results.
enum DailyFocus: String, CaseIterable {
    case fadingWords, listening, grammar, fluency, reading, vocabulary

    /// The weakest area by evidence from the last three weeks. Two rules keep it from repeating itself: an area
    /// practised yesterday waits, and an area never practised comes before one that is merely average.
    static func pick(progress: UserProgressSnapshot, fading: Int, now: Date = .now, calendar: Calendar = .current) -> DailyFocus {
        if fading >= 8 { return .fadingWords }
        let recent = progress.practiceSessions.filter { now.timeIntervalSince($0.createdAt) < 21 * 86_400 }
        let areas: [(DailyFocus, AdvancedSkillDomain)] = [(.listening, .listening), (.grammar, .grammar), (.fluency, .speaking), (.reading, .reading), (.vocabulary, .vocabulary)]
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let day = calendar.ordinality(of: .day, in: .era, for: now) ?? 0
        let ranked = areas.enumerated().map { index, area -> (focus: DailyFocus, value: Double) in
            let sessions = recent.filter { $0.domain == area.1 }
            var value = sessions.isEmpty ? 0.55 : sessions.map(\.score).reduce(0, +) / Double(sessions.count)
            if sessions.contains(where: { calendar.isDate($0.createdAt, inSameDayAs: yesterday) }) { value += 0.25 }
            // Equal areas take turns.
            return (area.0, value + Double((index + day) % areas.count) * 0.001)
        }
        return ranked.min { $0.value < $1.value }?.focus ?? .listening
    }

    var title: String {
        switch self {
        case .fadingWords: return LE("كلمات على وشك أن تُنسى", "Words about to be forgotten")
        case .listening: return LE("حلقة استماع بمستواك", "A listening episode at your level")
        case .grammar: return LE("درس قواعد تكتب فيه الجمل بنفسك", "A grammar lesson where you write the sentences")
        case .fluency: return LE("دقيقة بلا توقف", "One minute non-stop")
        case .reading: return LE("مقال بمستواك", "An article at your level")
        case .vocabulary: return LE("عشر كلمات من الأكثر استخدامًا", "Ten of the most-used words")
        }
    }

    var reason: String {
        self == .fadingWords ? LE("راجعها قبل أن تنساها", "Review them before you lose them")
            : LE("اختيرت من نتائجك الأخيرة، وتتغير كل يوم", "Chosen from your recent results; it changes daily")
    }
}
