import Foundation

struct SpeechAssessment: Decodable, Equatable {
    struct Sound: Decodable, Equatable, Hashable {
        let sound: String
        let heardAs: String
        let tip: String
    }
    struct Word: Decodable, Equatable, Hashable {
        let word: String
        let score: Int?
        /// good, close, wrong, missing, or unclear when it could not be judged.
        let status: String
        let sounds: [Sound]
    }
    struct Note: Decodable, Equatable { let ok: Bool; let comment: String }

    let usable: Bool
    let heard: String
    let score: Int?
    let words: [Word]
    let stress: Note
    let intonation: Note
    let pace: String
    let focus: String
    let drill: [String]
}

struct FreeTalkReport: Decodable, Equatable {
    struct Numbers: Decodable, Equatable {
        let words: Int
        let seconds: Int
        let wordsPerMinute: Int
        let silencePercent: Int
        let fillers: Int
        let differentWords: Int
    }
    struct Correction: Decodable, Equatable, Hashable { let said: String; let better: String; let why: String }
    struct Tip: Decodable, Equatable, Hashable { let word: String; let tip: String }
    struct Upgrade: Decodable, Equatable, Hashable { let simple: String; let richer: String }

    let transcript: String
    let numbers: Numbers
    let strength: String
    let corrections: [Correction]
    let pronunciation: [Tip]
    let upgrade: [Upgrade]
    let nextStep: String
    let followUp: String
}

/// A news story or a lesson made from the learner's own text.
struct WrittenPiece: Codable, Hashable {
    struct Line: Codable, Hashable { let text: String; let ar: String }
    struct Word: Codable, Hashable { let en: String; let ar: String; let example: String }
    let title: String
    let titleAr: String
    let lines: [Line]
    let words: [Word]
    let quiz: [LibraryQuiz]
    let discuss: String

    func piece(id: String, level: String, voice: String) -> LibraryPiece {
        LibraryPiece(id: id, level: level, area: nil, title: title, titleAr: titleAr,
                     lines: lines.map { LibraryLine(speaker: "", voice: voice, text: $0.text, ar: $0.ar) },
                     quiz: quiz, words: words.map { LibraryWord(en: $0.en, ar: $0.ar, example: $0.example) },
                     goalAr: nil, phrases: nil, roleplay: nil)
    }
}

struct DailyNews: Decodable, Equatable {
    let day: String
    let level: String
    let stories: [WrittenPiece]
    let credit: String
    let creditUrl: String
}

struct StudyGroup: Decodable, Equatable, Identifiable {
    struct Member: Decodable, Equatable, Identifiable {
        /// Only the group's owner receives member ids.
        let memberID: String?
        let name: String
        let weeklyPoints: Int
        let isMe: Bool
        let rank: Int
        var id: Int { rank }

        private enum CodingKeys: String, CodingKey { case memberID = "id", name, weeklyPoints, isMe, rank }
    }
    struct Challenge: Decodable, Equatable {
        let goal: Int
        let points: Int
        let done: Bool
        let endsAt: String
    }
    let code: String
    let name: String
    let isOwner: Bool
    let members: [Member]
    let challenge: Challenge
    var id: String { code }
}

struct LevelCertificate: Decodable, Equatable {
    let code: String
    let level: String
    let name: String
    let lessons: Int
    let average: Int
    let issuedAt: String
}

struct CertificateLevel: Decodable, Equatable, Identifiable {
    let level: String
    let passed: Int
    let needed: Int
    let average: Int
    let ready: Bool
    let certificate: LevelCertificate?
    var id: String { level }
}

enum LearningServiceError: Error, Equatable {
    case signedOut, limit, notFound, full, tooMany, notReady, tooShort, paused, unavailable

    var message: String {
        switch self {
        case .signedOut: return LE("سجّل الدخول من صفحة الحساب لتستخدم هذه الميزة.", "Sign in on the Account page to use this.")
        case .limit: return LE("انتهى رصيدك من هذه الميزة اليوم، ويتجدد غدًا.", "Today's allowance is used up. It renews tomorrow.")
        case .notFound: return LE("لا توجد مجموعة بهذا الرمز. تأكد منه ثم حاول.", "No group has this code. Check it and try again.")
        case .full: return LE("المجموعة مكتملة العدد.", "This group is full.")
        case .tooMany: return LE("أنت في خمس مجموعات، وهو الحد الأعلى.", "You are already in five groups, the maximum.")
        case .notReady: return LE("لم تكتمل دروس هذا المستوى بعد، أو لم تُزامن تقدّمك.", "This level isn't finished yet, or your progress hasn't been synced.")
        case .tooShort: return LE("النص أو التسجيل قصير جدًا.", "The text or recording is too short.")
        case .paused: return LE("هذه الميزة متوقفة مؤقتًا من جهة الخادم، وليست المشكلة من جهازك. بقية التطبيق يعمل كالعادة.", "This feature is paused on the server for now; nothing is wrong with your phone. The rest of the app works as usual.")
        case .unavailable: return LE("تعذر الوصول إلى الخدمة الآن. تحقق من الإنترنت ثم حاول.", "The service can't be reached right now. Check your connection and try again.")
        }
    }
}

/// Server features: pronunciation, free talk, news, own-text lessons, groups and certificates.
@MainActor
final class LearningService {
    static let shared = LearningService()
    private let api = APIClient(configuration: APIConfiguration(baseURL: nil, timeout: 90))
    private let keychain = KeychainStore()
    private var language: String { Localizer.shared.isEnglish ? "en" : "ar" }

    private struct AudioBody: Encodable {
        let audio: String
        let format: String
        let text: String?
        let topic: String?
        let level: String?
        let seconds: Double
        let silence: Double
        let language: String
    }
    private struct TextBody: Encodable { let text: String; let level: String; let language: String }
    private struct NameBody: Encodable { let name: String }
    private struct CodeBody: Encodable { let code: String }
    private struct CertificateBody: Encodable { let level: String; let name: String }
    private struct Groups: Decodable { let groups: [StudyGroup] }
    private struct Levels: Decodable { let levels: [CertificateLevel] }
    private struct Removed: Decodable { let removed: Bool }

    func assess(_ recording: VoiceRecording, text: String) async -> Result<SpeechAssessment, LearningServiceError> {
        await send("speech/assess", body: AudioBody(audio: recording.data.base64EncodedString(), format: "m4a", text: text, topic: nil, level: nil,
                                                    seconds: recording.seconds, silence: recording.silence, language: language))
    }

    func freeTalk(_ recording: VoiceRecording, topic: String, level: CEFRLevel) async -> Result<FreeTalkReport, LearningServiceError> {
        await send("speech/free", body: AudioBody(audio: recording.data.base64EncodedString(), format: "m4a", text: nil, topic: topic,
                                                  level: level.rawValue, seconds: recording.seconds, silence: recording.silence, language: language))
    }

    func news(level: CEFRLevel) async -> Result<DailyNews, LearningServiceError> {
        await get("library/news", query: ["level": level.rawValue])
    }

    func lesson(from text: String, level: CEFRLevel) async -> Result<WrittenPiece, LearningServiceError> {
        await send("library/lesson", body: TextBody(text: String(text.prefix(12_000)), level: level.rawValue, language: language))
    }

    func groups() async -> Result<[StudyGroup], LearningServiceError> {
        let result: Result<Groups, LearningServiceError> = await get("groups")
        return result.map(\.groups)
    }

    func createGroup(name: String) async -> Result<StudyGroup, LearningServiceError> { await send("groups", body: NameBody(name: name)) }
    func joinGroup(code: String) async -> Result<StudyGroup, LearningServiceError> { await send("groups/join", body: CodeBody(code: code)) }

    /// Leaves the group, or removes a member when the learner owns it.
    func remove(member: String = "me", from code: String) async -> Result<Bool, LearningServiceError> {
        let result: Result<Removed, LearningServiceError> = await send("groups/\(code)/members/\(member)", method: "DELETE", body: Optional<EmptyBody>.none)
        return result.map(\.removed)
    }

    func certificates() async -> Result<[CertificateLevel], LearningServiceError> {
        let result: Result<Levels, LearningServiceError> = await get("certificates")
        return result.map(\.levels)
    }

    func issueCertificate(level: String, name: String) async -> Result<LevelCertificate, LearningServiceError> {
        await send("certificates", body: CertificateBody(level: level, name: name))
    }

    static func certificateURL(_ code: String) -> URL? { ServerEndpoint.currentURL?.appendingPathComponent("certificate/\(code)") }

    // MARK: - Requests

    private var token: String? { keychain.string(for: "server.authToken").flatMap { $0.isEmpty ? nil : $0 } }

    private func get<R: Decodable>(_ path: String, query: [String: String] = [:]) async -> Result<R, LearningServiceError> {
        guard let token else { return .failure(.signedOut) }
        do { return .success(try await api.get(path: path, query: query, response: R.self, bearerToken: token)) }
        catch { return .failure(Self.map(error)) }
    }

    private func send<R: Decodable, B: Encodable>(_ path: String, method: String = "POST", body: B?) async -> Result<R, LearningServiceError> {
        guard let token else { return .failure(.signedOut) }
        do { return .success(try await api.send(path: path, method: method, body: body, response: R.self, bearerToken: token)) }
        catch { return .failure(Self.map(error)) }
    }

    private static func map(_ error: Error) -> LearningServiceError {
        guard case APIError.server(let status, let message) = error else { return .unavailable }
        switch status {
        case 401: return .signedOut
        case 429: return .limit
        case 404: return .notFound
        case 409:
            if message.contains("group_full") { return .full }
            return message.contains("too_many") ? .tooMany : .notReady
        case 503 where message.contains("ai_paused"): return .paused
        case 400 where message.contains("too_short"): return .tooShort
        default: return .unavailable
        }
    }
}
