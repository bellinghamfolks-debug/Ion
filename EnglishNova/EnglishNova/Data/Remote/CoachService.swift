import Foundation

/// The learner's personal AI coach: a tip written after every lesson from the learner's real answers.
/// What the coach understands from all of them together is in `CoachGuideStore`.
struct CoachTip: Decodable, Equatable {
    let lessonId: String
    let headline: String
    let tip: String
    let example: String
    let praise: String
    let nextStep: String
    let focusWords: [String]
}

struct CoachLessonMistake: Encodable {
    let type: String
    let prompt: String
    let learnerAnswer: String
    let correct: String
}

private struct CoachLessonBody: Encodable {
    let lessonId: String
    let lessonTitle: String
    let level: String
    let score: Double
    let correctCount: Int
    let total: Int
    let durationSeconds: Int
    let mistakes: [CoachLessonMistake]
    let language: String
}

enum CoachError: Error, Equatable {
    case signedOut, notSynced, limit, unavailable
}

@MainActor
final class CoachService {
    static let shared = CoachService()
    private let api = APIClient(configuration: APIConfiguration(baseURL: nil, timeout: 60))
    private let keychain = KeychainStore()

    private var token: String? { keychain.string(for: "server.authToken") }
    private var language: String { Localizer.shared.isEnglish ? "en" : "ar" }

    func lessonTip(lesson: Lesson, level: String, score: Double, correct: Int, total: Int,
                   seconds: Int, mistakes: [CoachLessonMistake]) async -> Result<CoachTip, CoachError> {
        guard let token else { return .failure(.signedOut) }
        let body = CoachLessonBody(lessonId: lesson.id, lessonTitle: lesson.titleEn, level: level, score: score,
                                   correctCount: correct, total: total, durationSeconds: seconds,
                                   mistakes: Array(mistakes.prefix(25)), language: language)
        do {
            return .success(try await api.send(path: "coach/lesson", method: "POST", body: body,
                                               response: CoachTip.self, bearerToken: token))
        } catch {
            return .failure(Self.map(error))
        }
    }

    static func map(_ error: Error) -> CoachError {
        if case APIError.server(let status, _) = error {
            if status == 401 { return .signedOut }
            if status == 409 { return .notSynced }
            if status == 429 { return .limit }
        }
        return .unavailable
    }

    static func message(for error: CoachError) -> String {
        switch error {
        case .signedOut: return LE("سجّل الدخول ليقرأ مدرّبك نتائجك ويوجّه أيامك.", "Sign in so your coach can read your results and guide your days.")
        case .notSynced: return LE("زامن تقدّمك أولًا من صفحة الحساب، ثم عد هنا.", "Sync your progress on the Account page first, then come back.")
        case .limit: return LE("انتهى رصيدك من الذكاء الاصطناعي لهذا اليوم، ويتجدد غدًا.", "Your AI allowance for today is used up. It renews tomorrow.")
        case .unavailable where PaidFeatures.areOff: return PaidFeatures.message
        case .unavailable: return LE("الخدمة غير متاحة الآن. حاول بعد قليل.", "The service is not available right now. Try again shortly.")
        }
    }
}
