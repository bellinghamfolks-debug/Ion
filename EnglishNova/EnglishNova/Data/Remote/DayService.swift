import Foundation

/// What the server adds to the day, all of it free and none of it needed: newer plan rules, the same day on every device,
/// repeated mistakes from calls and other devices, and tomorrow's voices ready before tomorrow.
@MainActor
final class DayService {
    static let shared = DayService()

    private let api = APIClient(configuration: APIConfiguration(baseURL: nil, timeout: 20))
    private let store = DayPlanStore.shared
    private var last: Date?
    private var sent: DayPlanStore.Shared?
    private static let voicesKey = "day.voices"

    private struct RulesAnswer: Decodable { let rules: PlanRules?; let paid: String? }
    private struct DayAnswer: Decodable { let day: String? }
    private struct DayBody: Encodable { let day: String }
    private struct Saved: Decodable { let saved: Bool }
    private struct JournalBody: Encodable {
        struct Entry: Encodable { let day: String; let record: String }
        let entries: [Entry]
    }
    private struct TargetsAnswer: Decodable { let counts: [String: Int] }
    private struct QualityBody: Encodable {
        struct Item: Encodable { let id: String; let right: Int; let wrong: Int; let reported: Int }
        let items: [Item]
    }

    /// When the app opens or comes back.
    func start(_ container: AppContainer) async {
        await store.refresh(container)
        guard last.map({ Date().timeIntervalSince($0) > 120 }) ?? true, container.networkMonitor.isConnected else { return }
        last = .now
        await rules()
        if let token = container.accountService.token, container.accountService.isAuthenticated {
            await targets(token)
            await meet(token)
        }
        await store.refresh(container)
        await share(container)
        await quality()
        await CoachGuideStore.shared.follow(container)
        await tomorrow(container)
    }

    /// The learner may go on from another device.
    func share(_ container: AppContainer) async {
        await journal(container)
        guard let token = container.accountService.token, container.accountService.isAuthenticated, store.plan != nil else { return }
        let value = store.shared
        guard value != sent, let data = try? JSONEncoder().encode(value) else { return }
        let answer = try? await api.send(path: "learner/day", method: "PUT", body: DayBody(day: String(decoding: data, as: UTF8.self)), response: Saved.self, bearerToken: token)
        if answer?.saved == true { sent = value }
    }

    /// What the plan decided and what came of it, for repairing and improving it.
    private func journal(_ container: AppContainer) async {
        guard let token = container.accountService.token, container.accountService.isAuthenticated, container.networkMonitor.isConnected else { return }
        let days = DayJournal.waiting()
        guard !days.isEmpty else { return }
        do {
            let entries = days.sorted { $0.key < $1.key }.map { JournalBody.Entry(day: $0.key, record: $0.value) }
            let answer = try await api.send(path: "learner/journal", method: "PUT", body: JournalBody(entries: entries), response: Saved.self, bearerToken: token)
            if answer.saved { DayJournal.sent(days) }
        } catch APIError.server(let status, _) where status == 403 {
            // The learner turned personalisation off: nothing is kept for later either.
            DayJournal.forget()
        } catch {}
    }

    private func rules() async {
        guard let answer = try? await api.get(path: "plan/rules", response: RulesAnswer.self) else { return }
        UserDefaults.standard.set(answer.paid == "off", forKey: PaidFeatures.key)
        if let rules = answer.rules, let data = try? JSONEncoder().encode(rules) { PlanRulesStore.save(data) }
    }

    private func meet(_ token: String) async {
        guard let answer = try? await api.get(path: "learner/day", response: DayAnswer.self, bearerToken: token), let text = answer.day,
              let theirs = try? JSONDecoder().decode(DayPlanStore.Shared.self, from: Data(text.utf8)) else { return }
        store.join(theirs)
    }

    private func targets(_ token: String) async {
        guard let answer = try? await api.get(path: "learner/targets", response: TargetsAnswer.self, bearerToken: token) else { return }
        UserDefaults.standard.set(answer.counts, forKey: LearnerFile.key)
    }

    private func quality() async {
        let items = ItemStats.all()
        guard !items.isEmpty else { return }
        let body = QualityBody(items: items.map { .init(id: $0.key, right: $0.value.right, wrong: $0.value.wrong, reported: $0.value.reported) })
        if let answer = try? await api.send(path: "quality/items", method: "POST", body: body, response: Saved.self), answer.saved { ItemStats.clear(items) }
    }

    /// Once a day, on Wi-Fi: the voices of the next study day that the server already has.
    private func tomorrow(_ container: AppContainer) async {
        let today = DayPlanStore.dayKey(.now)
        guard NaturalVoicePreferences.isEnabled, !container.networkMonitor.isExpensive, UserDefaults.standard.string(forKey: Self.voicesKey) != today else { return }
        UserDefaults.standard.set(today, forKey: Self.voicesKey)
        let voice = NaturalVoicePreferences.voice(for: container.settings.accentVariant.localeIdentifier)
        var clips: [(text: String, voice: String, style: String)] = []
        func add(_ text: String, _ voice: String, _ style: String? = nil) {
            guard !text.isEmpty, text.count <= 600, !SpokenEnglish.hasArabic(text) else { return }
            clips.append((text, voice, style ?? NaturalVoicePreferences.style(for: text, rate: 0.45)))
        }
        for item in await store.forecast(container) {
            if let lesson = store.lessons[item.id] {
                for word in lesson.vocabulary { add(word.english, voice); add(word.example, voice) }
                for exercise in ExerciseSynthesizer.sequence(for: lesson) { if let text = exercise.speechText { add(text, voice) } }
            } else if item.kind != .mytext, let piece = await LibraryStore.shared.piece(for: item) {
                for line in piece.lines { add(line.text, line.voice, line.voice == "narrator" ? "story" : "dialogue") }
            }
        }
        for clip in clips.prefix(400) {
            guard container.networkMonitor.isConnected, !container.networkMonitor.isExpensive else { return }
            await NaturalVoiceStore.shared.savePrepared(text: clip.text, voice: clip.voice, style: clip.style)
        }
    }
}

extension LibraryStore {
    /// The text to hear or read behind a plan item.
    func piece(for item: StudyItem) -> LibraryPiece? {
        switch item.kind {
        case .episode: return podcasts().first { $0.id == item.id }
        case .situation: return situations().first { $0.id == item.id }
        case .career: return careers().first { $0.id == item.id }
        case .article: return articles().first { $0.id == item.id }?.piece
        case .part: return (seasons() + books()).flatMap(\.parts).first { $0.id == item.id }
        default: return nil
        }
    }
}
