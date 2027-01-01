import SwiftUI

struct RootView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSplash = true

    var body: some View {
        ZStack {
            if showSplash {
                SplashView()
                    .transition(reduceMotion ? .identity : .opacity)
            } else {
                Group {
                    if session.hasCompletedOnboarding {
                        MainTabView()
                    } else {
                        OnboardingView()
                    }
                }
                .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .toastLayer()
        .task {
            #if DEBUG
            await GuideShots.fill(container)
            #endif
            await session.load()
        }
        .task { await Localizer.shared.refreshFromServer() }
        .task {
            let delay: UInt64 = reduceMotion ? 120_000_000 : 700_000_000
            try? await Task.sleep(nanoseconds: delay)
            if reduceMotion {
                showSplash = false
            } else {
                withAnimation(.easeOut(duration: 0.22)) { showSplash = false }
            }
        }
    }
}

struct MainTabView: View {
    enum Tab: Hashable { case today, lessons, practice, me }
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: Tab = .today
    @ObservedObject private var router = AppRouter.shared
    @ObservedObject private var store = DayPlanStore.shared

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { TodayView() }
                .tabItem { Label(LE("اليوم", "Today"), systemImage: "sun.max.fill") }
                .tag(Tab.today)
            NavigationStack { PathView() }
                .tabItem { Label(LE("الدروس", "Lessons"), systemImage: "map.fill") }
                .tag(Tab.lessons)
            NavigationStack { PracticeView() }
                .tabItem { Label(LE("تدرّب", "Practice"), systemImage: "waveform.badge.mic") }
                .tag(Tab.practice)
            NavigationStack { MeView() }
                .tabItem { Label(LE("أنا", "Me"), systemImage: "person.crop.circle.fill") }
                .tag(Tab.me)
        }
        .tint(AppTheme.brand)
        .fullScreenCover(item: $router.route) { RoutedScreen(route: $0) }
        .onOpenURL { router.open($0) }
        // Whatever is finished anywhere in the app is finished in the day too.
        .onReceive(NotificationCenter.default.publisher(for: .learningDidChange).debounce(for: .milliseconds(300), scheduler: RunLoop.main)) { _ in
            Task { await store.refresh(container) }
        }
        .onChange(of: choices) { _, _ in Task { await store.refresh(container) } }
        .task { await router.openWaiting() }
        .task { await DayService.shared.start(container) }
        .onChange(of: scenePhase) { _, phase in
            // Nobody is listened to while the app is away from the screen.
            if phase == .background { SpeechService.closeMicrophone() }
            // An episode that goes on in the earphones is still study.
            if phase == .background, AudioCenter.shared.mode == nil { StudyClock.leave() }
            if phase == .active { StudyClock.comeBack() }
            switch phase {
            case .active: Task { await DayService.shared.start(container) }
            // Re-plan reminders with fresh numbers whenever the app leaves the screen.
            case .background: Task { await DayService.shared.share(container); await refreshSmartReminders() }
            default: break
            }
        }
    }

    /// Everything in the settings that changes the day.
    private var choices: String {
        let week = settings.week
        return "\(settings.dailyGoalMinutes) \(settings.reduceLearningPressure) \(week.days.sorted()) \(week.review ?? 0) \(settings.selectedLearningPathway.rawValue) \(session.selectedLevel.rawValue)"
    }

    private func refreshSmartReminders() async {
        let settings = container.settings
        guard settings.reminderEnabled else { return }
        await container.reminderService.refreshAuthorization()
        let session = container.session
        async let due = container.vocabularyRepository.dueCards(on: .now)
        async let memory = container.learningMemoryRepository.snapshot()
        async let progress = container.progressRepository.snapshot()
        let catalog = try? await container.courseRepository.catalog()
        let loadedProgress = await progress
        let dueCount = (await due).count
        let loadedMemory = await memory
        let lessons = catalog?.levels.first { $0.level == session.selectedLevel }?.units.flatMap(\.lessons) ?? []
        let next = lessons.first { !Journey.isOver($0, loadedProgress) }
        let plan = DayPlanStore.shared.plan.flatMap { $0.day == DayPlanStore.dayKey(.now) ? $0 : nil }
        let left = plan.flatMap { $0.started && !$0.isFinished && $0.minutesLeft > 0 ? $0.minutesLeft : nil }
        let studiedToday = left == nil && (session.lastStudyDate.map(Calendar.current.isDateInToday) ?? false)
        let context = ReminderPlanner.Context(
            hour: settings.reminderHour,
            minute: settings.reminderMinute,
            studiedToday: studiedToday,
            streak: session.streak,
            dueReviews: dueCount,
            openMistakes: RemedialPracticeEngine.items(mistakes: loadedMemory.mistakes, catalog: catalog).count,
            nextLessonTitle: next.map { LE($0.titleAr, $0.titleEn) },
            measureDue: ProgressMeasure.isDue(loadedProgress) && (ProgressMeasure.daysSinceLast(loadedProgress) ?? 0) % 7 == 0,
            freeDays: Set((1...7).filter { day in !settings.week.days.contains(day) && settings.week.review != day }),
            minutesLeft: left
        )
        await container.reminderService.scheduleSmart(context)
    }
}
