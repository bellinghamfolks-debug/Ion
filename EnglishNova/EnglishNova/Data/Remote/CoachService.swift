import Foundation

/// The learner's personal AI coach: a tip written after every lesson from the
/// learner's real answers, and a written analysis of their progress.
struct CoachTip: Decodable, Equatable {
    let lessonId: String
    let headline: String
    let tip: String
    let example: String
    let praise: String
    let nextStep: String
    let focusWords: [String]
}

struct CoachAnalysis: Decodable, Equatable {
    struct Skill: Decodable, Equatable, Identifiable {
        let skill: String
        let status: String
        let trend: String
        let advice: String
        var id: String { skill }

        /// The server names skills in English; the learner sees them in the app's language.
        var title: String {
            switch skill.lowercased() {
            case "vocabulary": return LE("المفردات", "Vocabulary")
            case "grammar": return LE("القواعد", "Grammar")
            case "reading": return LE("القراءة", "Reading")
            case "listening": return LE("الاستماع", "Listening")
            case "speaking", "practicalcommunication": return LE("المحادثة", "Speaking")
            case "writing": return LE("الكتابة", "Writing")
            case "pronunciation": return LE("النطق", "Pronunciation")
            default: return skill
            }
        }
    }

    struct Day: Decodable, Equatable, Identifiable {
        let day: String
        let focus: String
        let activity: String
        var id: String { day + focus }
    }

    let summary: String
    let level: String
    let skills: [Skill]
    let strengths: [String]
    let stuck: [String]
    let plan: [Day]
    let motivation: String
    let weeklyReport: String
    let generatedAt: String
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

    func analysis(refresh: Bool = false) async -> Result<CoachAnalysis, CoachError> {
        guard let token else { return .failure(.signedOut) }
        do {
            var query = ["language": language]
            if refresh { query["refresh"] = "true" }
            return .success(try await api.get(path: "coach/analysis", query: query,
                                              response: CoachAnalysis.self, bearerToken: token))
        } catch {
            return .failure(Self.map(error))
        }
    }

    private static func map(_ error: Error) -> CoachError {
        if case APIError.server(let status, _) = error {
            if status == 401 { return .signedOut }
            if status == 409 { return .notSynced }
            if status == 429 { return .limit }
        }
        return .unavailable
    }

    static func message(for error: CoachError) -> String {
        switch error {
        case .signedOut: return LE("سجّل الدخول ليكتب لك مدرّبك نصائح وتحليلًا خاصًا بك.", "Sign in so your coach can write tips and an analysis just for you.")
        case .notSynced: return LE("زامن تقدّمك أولًا من صفحة الحساب، ثم عد هنا.", "Sync your progress on the Account page first, then come back.")
        case .limit: return LE("انتهى رصيد المدرّب لهذا اليوم، ويتجدد غدًا.", "Your coach's allowance for today is used up. It renews tomorrow.")
        case .unavailable where PaidFeatures.areOff: return PaidFeatures.message
        case .unavailable: return LE("المدرّب غير متاح الآن. حاول بعد قليل.", "Your coach is not available right now. Try again shortly.")
        }
    }
}
