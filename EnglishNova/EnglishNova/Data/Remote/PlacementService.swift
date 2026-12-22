import Foundation

/// The server side of the placement test: rating the spoken and written
/// answers, the coach's report, and recording the outcome. The
/// multiple-choice part runs entirely on the device.
struct PlacementRating: Decodable, Equatable {
    let level: String
    let score: Double
    let feedbackAr: String
    let detail: [String: String]
}

struct PlacementReport: Decodable, Equatable {
    struct Day: Decodable, Equatable, Identifiable {
        let day: String
        let focus: String
        let activity: String
        var id: String { day + focus }
    }

    let summary: String
    let strengths: [String]
    let weaknesses: [String]
    let plan: [Day]
    let skip: String
}

private struct RatingBody: Encodable {
    let mode: String
    let task: String
    let text: String
    let estimatedLevel: String
    let language: String
}

private struct ResultBody: Encodable {
    struct Skill: Encodable { let skill: String; let score: Double; let answered: Int; let level: String? }
    struct Productive: Encodable { let level: String }
    struct Mistake: Encodable { let skill: String; let level: String; let prompt: String; let chosen: String; let correct: String }

    let level: String
    let confidence: Double
    let questions: Int
    let dontKnow: Int
    let minutes: Int
    let startingLevel: String?
    let goal: String
    let skills: [Skill]
    let speaking: Productive?
    let writing: Productive?
    let mistakes: [Mistake]
    let language: String
}

@MainActor
final class PlacementService {
    static let shared = PlacementService()
    private let api = APIClient(configuration: APIConfiguration(baseURL: nil, timeout: 60))
    private let keychain = KeychainStore()
    private var token: String? { keychain.string(for: "server.authToken") }
    private var language: String { Localizer.shared.isEnglish ? "en" : "ar" }

    var isAvailable: Bool { !(token ?? "").isEmpty }

    func rate(_ text: String, task: String, spoken: Bool, estimated: CEFRLevel) async -> Result<PlacementRating, CoachError> {
        guard let token else { return .failure(.signedOut) }
        let body = RatingBody(mode: spoken ? "speaking" : "writing", task: task, text: text,
                              estimatedLevel: estimated.rawValue, language: language)
        do {
            return .success(try await api.send(path: "placement/writing", method: "POST", body: body,
                                               response: PlacementRating.self, bearerToken: token))
        } catch {
            return .failure(Self.map(error))
        }
    }

    func report(for result: PlacementResult, goal: String) async -> Result<PlacementReport, CoachError> {
        guard let token else { return .failure(.signedOut) }
        do {
            return .success(try await api.send(path: "placement/report", method: "POST", body: body(result, goal: goal),
                                               response: PlacementReport.self, bearerToken: token))
        } catch {
            return .failure(Self.map(error))
        }
    }

    /// Records the outcome for the learner's history (no answers or text are sent).
    func record(_ result: PlacementResult) async {
        guard let token else { return }
        struct Recorded: Decodable { let recorded: Bool }
        _ = try? await api.send(path: "placement/result", method: "POST", body: body(result, goal: "", withMistakes: false),
                                response: Recorded.self, bearerToken: token)
    }

    private func body(_ result: PlacementResult, goal: String, withMistakes: Bool = true) -> ResultBody {
        let questions = Dictionary(uniqueKeysWithValues: PlacementQuestionBank.all.map { ($0.id, $0) })
        let mistakes = result.responses.filter { !$0.wasCorrect }.prefix(15).compactMap { response -> ResultBody.Mistake? in
            guard let question = questions[response.questionID] else { return nil }
            return .init(skill: question.skill.rawValue, level: question.level.rawValue, prompt: question.prompt,
                         chosen: response.dontKnow == true ? "I don't know" : response.selectedAnswer, correct: question.answer)
        }
        return ResultBody(
            level: result.recommendedLevel.rawValue, confidence: result.confidence,
            questions: result.responses.count, dontKnow: result.dontKnowCount, minutes: result.durationMinutes ?? 0,
            startingLevel: result.startingLevel?.rawValue, goal: goal,
            skills: result.skills.map { .init(skill: $0.skill.rawValue, score: $0.score, answered: $0.answered, level: $0.level?.rawValue) },
            speaking: result.speaking.map { .init(level: $0.level.rawValue) },
            writing: result.writing.map { .init(level: $0.level.rawValue) },
            mistakes: withMistakes ? Array(mistakes) : [], language: language)
    }

    private static func map(_ error: Error) -> CoachError {
        if case APIError.server(let status, _) = error {
            if status == 401 { return .signedOut }
            if status == 429 { return .limit }
        }
        return .unavailable
    }
}
