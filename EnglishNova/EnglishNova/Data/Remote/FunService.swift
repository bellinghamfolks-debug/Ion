import Foundation

/// Interactive audio stories and the daily personal episode, written live by the server.
struct FunLine: Decodable, Equatable {
    let speaker: String
    let voice: String
    let style: String
    let text: String

    var narration: NarrationPlayer.Line { .init(speaker: speaker, voice: voice, style: style, text: text) }
}

struct LiveStoryScene: Decodable, Equatable {
    struct Choice: Decodable, Equatable, Identifiable {
        let id: String
        let textEn: String
        let textAr: String
    }

    struct Word: Decodable, Equatable, Hashable {
        let english: String
        let arabic: String
    }

    struct Question: Decodable, Equatable {
        let questionEn: String
        let answer: String
    }

    let title: String
    let lines: [FunLine]
    let choices: [Choice]
    let newWords: [Word]
    let question: Question
    let ended: Bool
}

struct DailyEpisode: Decodable, Equatable {
    struct Quiz: Decodable, Equatable, Identifiable {
        let question: String
        let choices: [String]
        let answer: String
        var id: String { question }
    }

    let title: String
    let lines: [FunLine]
    let quiz: [Quiz]
    let wordsUsed: [String]
}

@MainActor
final class FunService {
    static let shared = FunService()
    private let api = APIClient(configuration: APIConfiguration(baseURL: nil, timeout: 90))
    private let keychain = KeychainStore()
    private var language: String { Localizer.shared.isEnglish ? "en" : "ar" }

    private struct StoryBody: Encodable {
        struct Step: Encodable { let scene: String; let choice: String }
        let theme: String
        let level: String
        let history: [Step]
        let words: [String]
        let language: String
    }

    private struct EpisodeBody: Encodable {
        let words: [String]
        let language: String
        let refresh: Bool
        /// One episode a day for each level, written once and heard by everyone at it.
        let shared = true
        let level: String
    }

    func storyScene(theme: String, level: String, history: [(scene: String, choice: String)],
                    words: [String]) async -> Result<LiveStoryScene, CoachError> {
        guard let token = keychain.string(for: "server.authToken") else { return .failure(.signedOut) }
        let body = StoryBody(theme: theme, level: level, history: history.map { .init(scene: $0.scene, choice: $0.choice) },
                             words: words, language: language)
        do {
            return .success(try await api.send(path: "fun/story", method: "POST", body: body,
                                               response: LiveStoryScene.self, bearerToken: token))
        } catch {
            return .failure(Self.map(error))
        }
    }

    func episode(words: [String], level: String, refresh: Bool = false) async -> Result<DailyEpisode, CoachError> {
        guard let token = keychain.string(for: "server.authToken") else { return .failure(.signedOut) }
        do {
            return .success(try await api.send(path: "fun/episode", method: "POST",
                                               body: EpisodeBody(words: words, language: language, refresh: refresh, level: level),
                                               response: DailyEpisode.self, bearerToken: token))
        } catch {
            return .failure(Self.map(error))
        }
    }

    private static func map(_ error: Error) -> CoachError {
        if case APIError.server(let status, _) = error {
            if status == 401 { return .signedOut }
            if status == 429 { return .limit }
        }
        return .unavailable
    }
}
