import Foundation

/// The IELTS examiner on the server: Writing and Speaking marked on the four
/// public band descriptors. A practice estimate, never an official score.
struct IELTSExaminerReport: Decodable, Equatable {
    struct Criterion: Decodable, Equatable, Identifiable {
        let key: String
        let name: String
        let band: Double
        let comment: String
        var id: String { key }
    }

    struct Correction: Decodable, Equatable, Identifiable {
        let original: String
        let corrected: String
        let why: String
        var id: String { original + corrected }
    }

    let criteria: [Criterion]
    let band: Double
    let strengths: [String]
    let priorities: [String]
    let corrections: [Correction]
    /// Writing: one paragraph rewritten about a band higher.
    let improvedParagraph: String?
    /// Speaking: the answer improved by about a band, and the examiner's next question.
    let betterAnswer: String?
    let followUp: String?
    let wordCount: Int?
}

private struct WritingBody: Encodable {
    let taskType: String
    let prompt: String
    let sourceDescription: String?
    let text: String
    let language: String
}

private struct SpeakingBody: Encodable {
    let part: Int
    let question: String
    let transcript: String
    let durationSeconds: Int
    let language: String
}

@MainActor
final class IELTSExaminerService {
    static let shared = IELTSExaminerService()
    private let api = APIClient(configuration: APIConfiguration(baseURL: nil, timeout: 90))
    private let keychain = KeychainStore()
    private var token: String? { keychain.string(for: "server.authToken") }
    private var language: String { Localizer.shared.isEnglish ? "en" : "ar" }

    var isAvailable: Bool { !(token ?? "").isEmpty }

    func markWriting(_ text: String, task: IELTSWritingTask) async -> Result<IELTSExaminerReport, CoachError> {
        guard let token else { return .failure(.signedOut) }
        let body = WritingBody(taskType: task.type == .academicTask1 ? "task1" : "task2", prompt: task.prompt,
                               sourceDescription: task.accessibleSourceDescription, text: text, language: language)
        return await send("ielts/writing", body, token: token)
    }

    func markSpeaking(_ transcript: String, part: Int, question: String, seconds: Int) async -> Result<IELTSExaminerReport, CoachError> {
        guard let token else { return .failure(.signedOut) }
        let body = SpeakingBody(part: part, question: question, transcript: transcript, durationSeconds: seconds, language: language)
        return await send("ielts/speaking", body, token: token)
    }

    private func send<Body: Encodable>(_ path: String, _ body: Body, token: String) async -> Result<IELTSExaminerReport, CoachError> {
        let started = Date()
        do {
            let report = try await api.send(path: path, method: "POST", body: body, response: IELTSExaminerReport.self, bearerToken: token)
            DiagnosticsCenter.shared.measure("ielts", "تقييم مصحح IELTS", started: started, ["path": path, "band": String(report.band)])
            return .success(report)
        } catch {
            DiagnosticsCenter.shared.measure("ielts", "تعذر تقييم مصحح IELTS", started: started, ["path": path])
            if case APIError.server(let status, _) = error {
                if status == 401 { return .failure(.signedOut) }
                if status == 429 { return .failure(.limit) }
            }
            return .failure(.unavailable)
        }
    }
}
