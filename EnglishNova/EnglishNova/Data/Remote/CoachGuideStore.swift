import Combine
import Foundation

/// The learner's own coach: reads the day's results on the server once they are worth reading, and gives the next days a direction.
/// Every request here can fail or be refused, and the day goes on by the app's own rules.
@MainActor
final class CoachGuideStore: ObservableObject {
    static let shared = CoachGuideStore()

    @Published private(set) var guide: CoachGuide?
    @Published private(set) var isStudying = false
    @Published private(set) var problem: String?

    private let api = APIClient(configuration: APIConfiguration(baseURL: nil, timeout: 300))
    private let defaults: UserDefaults
    private var lastRead: Date?
    private var busy = false
    private static let key = "coach.guide", triedKey = "coach.tried", toldKey = "coach.told", resultsKey = "coach.results"
    /// Before this much there is nothing to understand yet.
    nonisolated static let leastResults = 5

    private struct Answer: Decodable {
        struct Needs: Decodable { let practice: Bool; let text: Bool }
        let guide: CoachGuide?
        var fresh: Bool?
        var needs: Needs?
    }
    private struct Candidate: Encodable { let key: String; let level: String; let minutes: Int; let title: String }
    private struct StudyBody: Encodable { let day: String; let days: [PlanMemory.Day]; let candidates: [Candidate]; let asked: [String]; let language: String }
    private struct TextBody: Encodable { let text: String }
    private struct ResultBody: Codable, Equatable { let id: String; let score: Double }
    private struct Saved: Decodable { let saved: Bool }
    private struct Empty: Encodable {}

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guide = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(CoachGuide.self, from: $0) }
    }

    /// The advice the planner may follow today.
    var current: CoachGuide? { guide.flatMap { $0.isFresh() ? $0 : nil } }

    func set(_ value: CoachGuide?) {
        guide = value
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.key)
    }

    /// After signing out, or when the learner deletes what the coach knows.
    func forget() {
        set(nil)
        [Self.triedKey, Self.toldKey, Self.resultsKey].forEach { defaults.removeObject(forKey: $0) }
        lastRead = nil
    }

    // MARK: - When a study is worth its price

    /// Once a day: when the day's plan is over, or the next morning if it never was. Once more if the learner went on and did as much again, so that
    /// nobody is told about half of their day. Nil when there is nothing new to read.
    nonisolated static func occasion(guide: CoachGuide?, results: [Date], dayIsOver: Bool, told: Bool, now: Date = .now) -> String? {
        let today = DayPlanStore.dayKey(now)
        if told { return today + "/told/\(results.count)" }
        let since = guide?.date ?? .distantPast
        let new = results.filter { $0 > since }
        guard new.count >= leastResults, let newest = new.max() else { return nil }
        if guide?.day == today { return dayIsOver ? today + "/more" : nil }
        if dayIsOver { return today + "/end" }
        return newest < Calendar.current.startOfDay(for: now) ? today + "/morning" : nil
    }

    // MARK: - Following the learner

    func follow(_ container: AppContainer) async {
        guard !busy, let token = token(container) else { return }
        busy = true
        defer { busy = false }
        await sendResults(token)
        if lastRead.map({ Date().timeIntervalSince($0) > 6 * 3_600 }) ?? true { await read(token) }
        let day = DayPlanStore.shared, told = defaults.bool(forKey: Self.toldKey)
        let results = day.progress.practiceSessions.map(\.createdAt) + day.progress.lessons.values.compactMap(\.completedAt)
        if let occasion = Self.occasion(guide: guide, results: results, dayIsOver: isOver(day), told: told),
           occasion != defaults.string(forKey: Self.triedKey), await container.progressSyncService.push(showFeedback: false) {
            defaults.set(occasion, forKey: Self.triedKey)
            await study(container, token)
        }
        await day.refresh(container)
    }

    /// The steps are done, and the learner isn't still going on with the time they have left.
    private func isOver(_ day: DayPlanStore) -> Bool {
        guard let plan = day.plan, plan.isFinished, !plan.done.isEmpty else { return false }
        let last = day.progress.practiceSessions.first?.createdAt ?? .distantPast
        return day.timeLeft == nil || Date().timeIntervalSince(last) > 600
    }

    private func study(_ container: AppContainer, _ token: String) async {
        isStudying = true
        defer { isStudying = false }
        let day = DayPlanStore.shared
        let candidates = await day.candidates(container).map { Candidate(key: $0.key, level: $0.level, minutes: $0.minutes, title: LE($0.titleAr, $0.title)) }
        let body = StudyBody(day: DayPlanStore.dayKey(.now), days: Array(day.memory.days.suffix(14)), candidates: candidates, asked: AskedAbout.all(), language: Localizer.shared.isEnglish ? "en" : "ar")
        do {
            let answer = try await api.send(path: "guide/study", method: "POST", body: body, response: Answer.self, bearerToken: token)
            if let guide = answer.guide { set(guide) }
            defaults.set(false, forKey: Self.toldKey)
            try await make(answer.needs, token)
        } catch {
            // It may still be written after the phone stopped waiting: look again next time.
            lastRead = nil
            DiagnosticsCenter.shared.log("coach", "لم تكتمل قراءة المدرّب", ["reason": String(describing: error).prefix(80).description])
        }
    }

    /// The server writes only what is missing, and says so itself.
    private func make(_ needs: Answer.Needs?, _ token: String) async throws {
        guard let needs, needs.practice || needs.text else { return }
        let made = try await api.send(path: "guide/make", method: "POST", body: Empty(), response: Answer.self, bearerToken: token)
        if let guide = made.guide { set(guide) }
    }

    private func read(_ token: String) async {
        do {
            let answer = try await api.get(path: "guide", response: Answer.self, bearerToken: token)
            lastRead = .now
            set(answer.guide)
            // The connection was lost after a study: its practice is still to be written.
            try? await make(answer.needs, token)
        } catch APIError.server(let status, _) where status == 403 {
            // The learner turned personalisation off.
            lastRead = .now
            set(nil)
        } catch {}
    }

    private func token(_ container: AppContainer) -> String? {
        guard container.accountService.isAuthenticated, container.networkMonitor.isConnected, !PaidFeatures.areOff else { return nil }
        return container.accountService.token
    }

    // MARK: - What the learner says and does

    func tell(_ text: String, _ container: AppContainer) async -> Bool {
        problem = nil
        guard let token = token(container) else {
            problem = container.accountService.isAuthenticated ? (PaidFeatures.areOff ? PaidFeatures.message : LE("تحتاج الرسالة إلى إنترنت.", "Your message needs the internet.")) : CoachService.message(for: .signedOut)
            return false
        }
        do {
            _ = try await api.send(path: "guide/tell", method: "POST", body: TextBody(text: text), response: Saved.self, bearerToken: token)
            defaults.set(true, forKey: Self.toldKey)
            await read(token)
            return true
        } catch {
            problem = CoachService.message(for: CoachService.map(error))
            return false
        }
    }

    func takeBack(_ text: String, _ container: AppContainer) async {
        guard let token = token(container), let answer = try? await api.send(path: "guide/forget", method: "POST", body: TextBody(text: text), response: Answer.self, bearerToken: token) else { return }
        if let guide = answer.guide { set(guide) }
    }

    /// How a set the coach wrote went. Kept until it is sent.
    func finished(_ id: String, score: Double, _ container: AppContainer) async {
        keep(results + [ResultBody(id: id, score: score)])
        if let token = token(container) { await sendResults(token) }
    }

    private var results: [ResultBody] { defaults.data(forKey: Self.resultsKey).flatMap { try? JSONDecoder().decode([ResultBody].self, from: $0) } ?? [] }
    private func keep(_ values: [ResultBody]) { defaults.set(try? JSONEncoder().encode(Array(values.suffix(20))), forKey: Self.resultsKey) }

    private func sendResults(_ token: String) async {
        for result in results {
            do { _ = try await api.send(path: "guide/result", method: "POST", body: result, response: Saved.self, bearerToken: token) }
            catch APIError.server(let status, _) where status == 404 { /* The set is gone: nothing to tell. */ }
            catch { return }
            keep(Array(results.dropFirst()))
        }
    }
}
