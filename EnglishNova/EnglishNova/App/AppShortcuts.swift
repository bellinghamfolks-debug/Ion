import AppIntents
import SwiftUI

/// Where Siri, a shortcut or the widget wants to go.
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    enum Route: String, Identifiable { case review, call, audio, word, plan, placement; var id: String { rawValue } }
    @Published var route: Route?
    /// Asked for before the main screen exists. A page can't open over a screen that isn't there yet, so it waits.
    var waiting: Route?

    func openWaiting() async {
        guard let next = waiting else { return }
        waiting = nil
        // The first questions are still leaving the screen.
        try? await Task.sleep(for: .milliseconds(600))
        route = next
    }

    func open(_ url: URL) { if url.scheme == "englishnova", let host = url.host { route = Route(rawValue: host) } }
}

struct RoutedScreen: View {
    let route: AppRouter.Route
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: UserSession

    var body: some View {
        if route == .plan {
            DayFlowView(first: nil, opensAtOnce: true)
        } else {
            NavigationStack {
                Group {
                    switch route {
                    case .review, .word, .plan: ReviewView()
                    case .call: LiveTutorCallView()
                    case .audio: AudioLessonsView()
                    case .placement: PlacementTestView(startingLevel: session.selectedLevel)
                    }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(LE("إغلاق", "Close")) { dismiss() } } }
            }
        }
    }
}

struct StartReviewIntent: AppIntent {
    static var title: LocalizedStringResource = "ابدأ مراجعتي"
    static var description = IntentDescription("يفتح الكلمات والدروس المستحقة للمراجعة.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { AppRouter.shared.route = .review; return .result() }
}

struct CallTeacherIntent: AppIntent {
    static var title: LocalizedStringResource = "اتصل بمدرّسي"
    static var description = IntentDescription("يفتح شاشة الاتصال بمدرّس الإنجليزية.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { AppRouter.shared.route = .call; return .result() }
}

struct AudioLessonIntent: AppIntent {
    static var title: LocalizedStringResource = "شغّل درسًا صوتيًا"
    static var description = IntentDescription("يفتح الدروس الصوتية التي تعمل والهاتف مقفل.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { AppRouter.shared.route = .audio; return .result() }
}

struct DailyPlanIntent: AppIntent {
    static var title: LocalizedStringResource = "ابدأ يومي"
    static var description = IntentDescription("يبدأ يومك من الخطوة التي توقفت عندها.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { AppRouter.shared.route = .plan; return .result() }
}

struct WordOfDayIntent: AppIntent {
    static var title: LocalizedStringResource = "كلمة اليوم"
    static var description = IntentDescription("يقول كلمة اليوم ومعناها دون فتح التطبيق.")
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let word = DailyWord.shared()?.word ?? DailyWord.today(from: DailyWord.all()) else { return .result(dialog: "افتح التطبيق أولًا.") }
        return .result(dialog: "كلمة اليوم: \(word.w)، ومعناها \(word.ar).")
    }
}

struct EnglishNovaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartReviewIntent(), phrases: ["ابدأ مراجعتي في \(.applicationName)", "Start my review in \(.applicationName)"], shortTitle: "ابدأ مراجعتي", systemImageName: "arrow.triangle.2.circlepath")
        AppShortcut(intent: CallTeacherIntent(), phrases: ["اتصل بمدرّسي في \(.applicationName)", "Call my teacher in \(.applicationName)"], shortTitle: "اتصل بمدرّسي", systemImageName: "phone.bubble.fill")
        AppShortcut(intent: AudioLessonIntent(), phrases: ["شغّل درسًا صوتيًا في \(.applicationName)", "Play an audio lesson in \(.applicationName)"], shortTitle: "درس صوتي", systemImageName: "headphones")
        AppShortcut(intent: DailyPlanIntent(), phrases: ["ابدأ يومي في \(.applicationName)", "افتح خطة اليوم في \(.applicationName)", "Start my day in \(.applicationName)"], shortTitle: "ابدأ يومي", systemImageName: "list.bullet.clipboard")
        AppShortcut(intent: WordOfDayIntent(), phrases: ["كلمة اليوم في \(.applicationName)", "Word of the day in \(.applicationName)"], shortTitle: "كلمة اليوم", systemImageName: "textformat")
    }
}
