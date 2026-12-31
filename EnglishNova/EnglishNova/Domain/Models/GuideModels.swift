import Foundation

/// What the learner's coach worked out from their results, and what it wants the next days to do. Written on the server;
/// the day itself is still made on the phone, so nothing here is needed for studying.
struct CoachGuide: Codable, Equatable {
    /// Why some mistakes keep coming back.
    struct Cause: Codable, Equatable, Identifiable {
        let id: String
        let title: String
        let cause: String
        let evidence: [String]
        let skill: String
        let status: String
        let how: String
    }
    struct Pick: Codable, Equatable { let key: String; let reason: String }
    struct Call: Codable, Equatable { let goal: String; let goalAr: String; let scenario: String; let words: [String] }
    struct Week: Codable, Equatable { let at: String; let report: String; let next: String; let wins: [String] }
    /// Practice written for one cause.
    struct MadeSet: Codable, Equatable, Identifiable, Hashable {
        let id: String
        let cause: String
        let skill: String
        let title: String
        let titleAr: String
        let explain: String
        let level: String
        let tasks: [ProduceTask]
        var finished: Bool?
    }
    /// A text about something the learner cares about.
    struct MadeText: Codable, Equatable, Identifiable {
        let id: String
        let level: String
        let why: String
        let piece: WrittenPiece

        var library: LibraryPiece { piece.piece(id: id, level: level, voice: "us-female") }
    }

    let studiedAt: String
    let day: String
    let message: String
    var causes: [Cause] = []
    var weights: [String: Double]?
    var newWords: Double?
    var picks: [Pick]?
    var call: Call?
    var ready: Bool?
    var readyWhy: String?
    var week: Week?
    var sets: [MadeSet]?
    var texts: [MadeText]?
    var said: [String]?
    /// Causes that ended and causes still open, over all the months.
    struct Record: Codable, Equatable { let closed: Int; let open: Int }
    var record: Record?

    /// Changes whenever a day made from it would change.
    var stamp: String { ([studiedAt] + (sets ?? []).map(\.id) + (texts ?? []).map(\.id)).joined(separator: "/") }

    var date: Date? { Self.date(studiedAt) }

    static func date(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    /// Old advice is about someone the learner no longer is.
    func isFresh(_ now: Date = .now) -> Bool { date.map { now.timeIntervalSince($0) < 10 * 86_400 } ?? false }

    var skillWeights: [AdvancedSkillDomain: Double] {
        Dictionary(uniqueKeysWithValues: (weights ?? [:]).compactMap { name, value in
            AdvancedSkillDomain(rawValue: name).map { ($0, min(1.6, max(0.6, value))) }
        })
    }

    /// Practice and texts that are still to be done. The same practice comes back after two days, until it was right twice.
    func items(_ progress: UserProgressSnapshot, now: Date = .now) -> [StudyItem] {
        func state(_ item: StudyItem) -> KnowledgeState? { progress.knowledgeStates[item.resultID] }
        let sets = (self.sets ?? []).filter { $0.finished != true }.map { set in
            StudyItem(id: set.id, kind: .made, skill: set.skill == "writing" ? .writing : .grammar, level: set.level,
                      title: set.title, titleAr: set.titleAr, minutes: max(6, set.tasks.count))
        }.filter { item in
            guard let state = state(item), let last = state.lastReviewedAt else { return true }
            return state.successes < 2 && now.timeIntervalSince(last) > 36 * 3_600
        }
        let texts = (self.texts ?? []).map { text in
            StudyItem(id: text.id, kind: .mytext, skill: .reading, level: text.level, title: text.piece.title, titleAr: text.piece.titleAr, minutes: text.library.minutes + 6)
        }.filter { state($0) == nil }
        return sets + texts
    }

    /// The order the coach wants and the reason for each, by the item's key.
    var wishes: [String: (rank: Int, reason: String)] {
        var result: [String: (rank: Int, reason: String)] = [:]
        for (index, pick) in (picks ?? []).enumerated() { result[pick.key] = (index + 1, pick.reason) }
        for set in sets ?? [] { result["made:" + set.id] = (0, LfE("كتبها مدرّبك لك: %@.", "Your coach wrote it for you: %@.", set.title)) }
        for text in texts ?? [] where !text.why.isEmpty { result["mytext:" + text.id] = (0, text.why) }
        return result
    }
}
