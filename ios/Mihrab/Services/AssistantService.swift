import Foundation
import Observation

/// Optional AI assistant. The backend answers from retrieved, verified sources and labels
/// its own explanation separately. The app re-checks every Quran citation against the local
/// verified text and shows the local text, never text written by the model.
struct AssistantCitation: Codable, Hashable, Identifiable, Sendable {
    var id: String { "\(kind)-\(reference)" }
    let kind: String          // "quran" | "hadith"
    let reference: String     // "2:255" or HadeethEnc id
    let source: String        // e.g. "Tanzil", "HadeethEnc.com"
    let text: String?
    let grade: String?
    let verified: Bool
}

struct AssistantAnswer: Codable, Hashable, Sendable {
    let explanation: String
    let citations: [AssistantCitation]
    let notice: String?
    let refused: Bool?
}

struct AssistantMessage: Identifiable, Hashable {
    enum Role { case user, assistant, error }
    let id = UUID()
    let role: Role
    let text: String
    let answer: AssistantAnswer?
}

@MainActor
@Observable
final class AssistantService {
    private(set) var messages: [AssistantMessage] = []
    private(set) var isLoading = false
    var isAvailable: Bool { APIClient() != nil }

    func ask(_ question: String) async {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let api = APIClient() else { return }
        messages.append(AssistantMessage(role: .user, text: trimmed, answer: nil))
        AnalyticsService.shared.count("assistant_ask")
        isLoading = true
        defer { isLoading = false }
        struct Body: Encodable { let question: String; let language: String }
        do {
            let token = await deviceToken(api: api)
            let answer = try await api.post("v1/assistant/ask", body: Body(question: trimmed, language: L10n.isArabic ? "ar" : "en"),
                                            token: token, as: AssistantAnswer.self)
            messages.append(AssistantMessage(role: .assistant, text: answer.explanation, answer: answer))
        } catch APIError.badStatus(429) {
            messages.append(AssistantMessage(role: .error, text: L10n.t("assistant.rateLimited"), answer: nil))
        } catch {
            messages.append(AssistantMessage(role: .error, text: Connectivity.message(for: error, otherwise: "assistant.error"), answer: nil))
        }
    }

    func clear() { messages = [] }

    /// An anonymous token used only for rate limiting, stored in the Keychain.
    private func deviceToken(api: APIClient) async -> String? {
        if let saved = KeychainStore.get("assistant.token") { return saved }
        struct Empty: Encodable {}
        struct Token: Decodable { let token: String }
        guard let t = try? await api.post("v1/assistant/token", body: Empty(), as: Token.self) else { return nil }
        KeychainStore.set(t.token, for: "assistant.token")
        return t.token
    }
}
