import Foundation
import Observation
import PrayerKit

/// Optional AI assistant. The backend answers from retrieved, verified sources and labels
/// its own explanation separately. The app re-checks every Quran citation against the local
/// verified text and shows the local text, never text written by the model.
struct AssistantCitation: Codable, Hashable, Sendable {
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
    let followUps: [String]?
}

/// A citation checked once when the answer arrives (not on every redraw): a Quran reference
/// is shown only when the verse in the device's mushaf starts with the words the answer gave.
struct PreparedCitation: Codable, Hashable, Identifiable, Sendable {
    var id: String { "\(kind)-\(reference)" }
    let kind: String
    let reference: String
    let source: String
    let grade: String?
    let verified: Bool
    let text: String?
    let surah: Int?
    let ayah: Int?
}

struct AssistantMessage: Codable, Hashable, Identifiable {
    enum Role: String, Codable { case user, assistant, error }
    var id = UUID()
    let role: Role
    let text: String
    var citations: [PreparedCitation] = []
    var notice: String?
    var refused = false
    var followUps: [String] = []
    /// For an error: the question to ask again.
    var retry: String?
}

@MainActor
@Observable
final class AssistantService {
    private(set) var messages: [AssistantMessage] = []
    private(set) var isLoading = false
    var isAvailable: Bool { APIClient() != nil }

    private var task: Task<Void, Never>?
    private static let maxQuestion = 800
    private static let keep = 60

    init() { messages = Self.isStubbed ? [] : Self.load() }

    /// UI tests answer from a local stub (a long answer with a verse), never from the server.
    static var isStubbed: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uitest.assistantStub")
        #else
        false
        #endif
    }

    /// Asks in the background; the screen never waits on the network.
    func send(_ question: String, quran: QuranStore?) {
        let trimmed = String(question.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxQuestion))
        guard !trimmed.isEmpty, !isLoading, let api = APIClient() else { return }
        let history = recentTurns()
        messages.append(AssistantMessage(role: .user, text: trimmed))
        AnalyticsService.shared.count("assistant_ask")
        isLoading = true
        task = Task { [weak self] in
            let result = await Self.fetch(api: api, question: trimmed, history: history)
            guard let self, !Task.isCancelled else { return }
            switch result {
            case .success(let answer):
                messages.append(AssistantMessage(
                    role: .assistant, text: answer.explanation,
                    citations: Self.prepare(answer.citations, quran: quran),
                    notice: answer.notice, refused: answer.refused ?? false,
                    followUps: answer.followUps ?? []))
            case .failure(let error):
                messages.append(AssistantMessage(role: .error, text: Self.message(for: error), retry: trimmed))
            }
            isLoading = false
            task = nil
            save()
        }
        save()
    }

    /// Stops waiting for the answer.
    func stop() {
        guard isLoading else { return }
        task?.cancel()
        task = nil
        isLoading = false
        let question = messages.last(where: { $0.role == .user })?.text
        messages.append(AssistantMessage(role: .error, text: L10n.t("assistant.stopped"), retry: question))
        save()
    }

    func clear() {
        task?.cancel()
        task = nil
        isLoading = false
        messages = []
        save()
    }

    // MARK: Network

    private struct Turn: Encodable { let q: String; let a: String }
    private struct Body: Encodable { let question: String; let language: String; let history: [Turn] }
    private struct TimedOut: Error {}

    /// The last few question-and-answer pairs, so "and its evidence?" is understood.
    private func recentTurns() -> [Turn] {
        var turns: [Turn] = []
        var pendingQuestion: String?
        for m in messages {
            switch m.role {
            case .user: pendingQuestion = m.text
            case .assistant:
                if let q = pendingQuestion { turns.append(Turn(q: q, a: String(m.text.prefix(600)))) }
                pendingQuestion = nil
            case .error: pendingQuestion = nil
            }
        }
        return Array(turns.suffix(4))
    }

    private static func fetch(api: APIClient, question: String, history: [Turn]) async -> Result<AssistantAnswer, Error> {
        if isStubbed {
            try? await Task.sleep(for: .milliseconds(600))
            let long = Array(repeating: "شرح تجريبي طويل يمتد على عدة أسطر ليختبر التمرير والتخطيط.", count: 30).joined(separator: " ")
            return .success(AssistantAnswer(
                explanation: "\(long) (\(history.count))",
                citations: [AssistantCitation(kind: "quran", reference: "2:255", source: "Tanzil", text: "الله لا إله إلا هو",
                                              grade: nil, verified: false),
                            AssistantCitation(kind: "quran", reference: "2:255", source: "Tanzil", text: "الله لا إله إلا هو",
                                              grade: nil, verified: false)],
                notice: "notice", refused: false, followUps: ["سؤال متابعة أول", "سؤال متابعة ثان"]))
        }
        do {
            let token = await deviceToken(api: api)
            let body = Body(question: question, language: L10n.languageCode, history: history)
            // Never wait for ever: after 75 seconds the question can be asked again.
            let answer = try await withThrowingTaskGroup(of: AssistantAnswer.self) { group in
                group.addTask { try await api.post("v1/assistant/ask", body: body, token: token, as: AssistantAnswer.self) }
                group.addTask { try await Task.sleep(for: .seconds(75)); throw TimedOut() }
                defer { group.cancelAll() }
                guard let first = try await group.next() else { throw TimedOut() }
                return first
            }
            return .success(answer)
        } catch {
            return .failure(error)
        }
    }

    private static func message(for error: Error) -> String {
        if error is TimedOut { return L10n.t("assistant.timeout") }
        if let api = error as? APIError, case .badStatus(let code) = api {
            if code == 429 { return L10n.t("assistant.rateLimited") }
            if code == 401 { KeychainStore.remove("assistant.token") } // a fresh token next time
        }
        return Connectivity.message(for: error, otherwise: "assistant.error")
    }

    /// An anonymous token used only for rate limiting, stored in the Keychain.
    nonisolated static func deviceToken(api: APIClient) async -> String? {
        if let saved = KeychainStore.get("assistant.token") { return saved }
        struct Empty: Encodable {}
        struct Token: Decodable { let token: String }
        guard let t = try? await api.post("v1/assistant/token", body: Empty(), as: Token.self) else { return nil }
        KeychainStore.set(t.token, for: "assistant.token")
        return t.token
    }

    // MARK: Citations

    static func prepare(_ citations: [AssistantCitation], quran: QuranStore?) -> [PreparedCitation] {
        var seen = Set<String>()
        return citations.compactMap { c in
            guard seen.insert("\(c.kind)-\(c.reference)").inserted else { return nil }
            guard c.kind == "quran" else {
                return PreparedCitation(kind: c.kind, reference: c.reference, source: c.source, grade: c.grade,
                                        verified: c.verified, text: c.verified ? c.text : nil, surah: nil, ayah: nil)
            }
            let ref = parse(c.reference)
            var local: String?
            if let ref, let quran, openingMatches(c.text, ref: ref, quran: quran) {
                local = localText(ref, quran: quran)
            }
            return PreparedCitation(kind: c.kind, reference: c.reference, source: c.source, grade: c.grade,
                                    verified: local != nil, text: local, surah: ref?.surah, ayah: ref?.from)
        }
    }

    /// "2:255" or "2:255-257".
    nonisolated static func parse(_ reference: String) -> (surah: Int, from: Int, to: Int)? {
        let parts = reference.split(separator: ":")
        guard parts.count == 2, let s = Int(parts[0]), (1...114).contains(s) else { return nil }
        let range = parts[1].split(separator: "-").compactMap { Int($0) }
        guard let a = range.first, a >= 1 else { return nil }
        return (s, a, range.count > 1 ? range[1] : a)
    }

    /// A reference whose verse does not hold the words the answer gave is a wrong number. They are
    /// usually its first words; words from inside it count when three in a row match.
    nonisolated static func openingMatches(_ opening: String?, ref: (surah: Int, from: Int, to: Int), quran: QuranStore) -> Bool {
        guard let opening, !opening.isEmpty else { return true }
        guard let ayah = quran.ayah(surah: ref.surah, number: ref.from, style: .simple) else { return false }
        let words = ArabicNormalizer.normalize(opening).split(separator: " ").prefix(3)
        guard !words.isEmpty else { return true }
        let verse = ArabicNormalizer.normalize(ayah.text).split(separator: " ")
        // Uthmani spelling differs slightly from common spelling, so most (not all) words must match in order.
        let matched = zip(words, verse).filter { close(String($0), String($1)) }.count
        if matched >= max(1, words.count - 1) { return true }
        guard words.count == 3, ref.to >= ref.from, ref.to - ref.from < 40 else { return false }
        return (ref.from...ref.to).contains { n in
            guard let text = quran.ayah(surah: ref.surah, number: n, style: .simple)?.text else { return false }
            let verse = ArabicNormalizer.normalize(text).split(separator: " ")
            guard verse.count >= 3 else { return false }
            return (0...(verse.count - 3)).contains { i in zip(words, verse[i...]).allSatisfy { close(String($0), String($1)) } }
        }
    }

    private nonisolated static func close(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let x = a.replacingOccurrences(of: "ا", with: ""), y = b.replacingOccurrences(of: "ا", with: "")
        return x == y || x.hasPrefix(y) || y.hasPrefix(x)
    }

    /// The Quran text comes from the local verified database, not from the server.
    private static func localText(_ ref: (surah: Int, from: Int, to: Int), quran: QuranStore) -> String? {
        guard ref.to >= ref.from, ref.to - ref.from < 40 else { return nil }
        let ayahs = (ref.from...ref.to).compactMap { quran.ayah(surah: ref.surah, number: $0) }
        guard ayahs.count == ref.to - ref.from + 1 else { return nil }
        return ayahs.map { "\($0.text) \(AyahRow.marker($0.number))" }.joined(separator: " ")
    }

    // MARK: Kept on the device

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Assistant", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("conversation.json")
    }

    private static func load() -> [AssistantMessage] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([AssistantMessage].self, from: data)) ?? []
    }

    private func save() {
        let kept = Array(messages.suffix(Self.keep))
        if kept.isEmpty { try? FileManager.default.removeItem(at: Self.fileURL); return }
        if let data = try? JSONEncoder().encode(kept) {
            try? data.write(to: Self.fileURL, options: [.atomic, .completeFileProtection])
        }
    }
}
