import SwiftUI
import SwiftData
import BackgroundTasks

@main
struct MihrabApp: App {
    @State private var model = AppModel()
    @State private var router = AppRouter.shared
    @Environment(\.scenePhase) private var scenePhase
    private let container = WorshipSchema.makeContainer()

    init() {
        FontRegistry.registerBundledFonts()
        WatchSync.shared.activate()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: AppModel.refreshTaskID, using: nil) { task in
            Task { @MainActor in
                let model = AppModel()
                task.expirationHandler = { task.setTaskCompleted(success: false) }
                await model.handleBackgroundRefresh()
                task.setTaskCompleted(success: true)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(router)
                .environment(\.layoutDirection, model.layoutDirection)
                .preferredColorScheme(model.colorScheme)
                .modelContainer(container)
                .task { await model.start() }
                .onOpenURL { router.open(url: $0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await model.becameActive() } }
                    if phase == .background { model.scheduleBackgroundRefresh() }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.hasCompletedOnboarding {
            RootTabView()
        } else {
            OnboardingView()
        }
    }
}

struct RootTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            NavigationStack(path: $router.homePath) {
                HomeView().routeDestinations()
            }
            .tabItem { Label("tab.home", systemImage: "house") }
            .tag(AppTab.home)

            NavigationStack(path: $router.prayerPath) {
                PrayerTimesView().routeDestinations()
            }
            .tabItem { Label("tab.prayer", systemImage: "clock") }
            .tag(AppTab.prayer)

            NavigationStack(path: $router.quranPath) {
                QuranHomeView().routeDestinations()
            }
            .tabItem { Label("tab.quran", systemImage: "book") }
            .tag(AppTab.quran)

            NavigationStack(path: $router.worshipPath) {
                WorshipView().routeDestinations()
            }
            .tabItem { Label("tab.worship", systemImage: "hands.sparkles") }
            .tag(AppTab.worship)

            NavigationStack(path: $router.morePath) {
                MoreView().routeDestinations()
            }
            .tabItem { Label("tab.more", systemImage: "ellipsis.circle") }
            .tag(AppTab.more)
        }
        .tint(Theme.accent)
        .onChange(of: router.pendingPrayerLog != nil) { _, has in
            guard has, let pending = router.pendingPrayerLog else { return }
            PrayerTracker(context: context, zone: model.timeZone).set(pending.0, on: pending.1, status: .onTime)
            router.pendingPrayerLog = nil
        }
    }
}

extension View {
    /// Every screen reachable through `Route`, available from any tab.
    func routeDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .surah(let s, let a): QuranReaderView(start: .surah(s, ayah: a))
            case .page(let p): QuranReaderView(start: .page(p))
            case .adhkar(let id): DhikrListView(categoryID: id)
            case .duas(let id): DhikrListView(categoryID: id)
            case .tasbeeh: TasbeehView()
            case .qibla: QiblaView()
            case .hijriCalendar: HijriCalendarView()
            case .monthlyTimes: MonthlyTimesView()
            case .ramadan: RamadanHubView()
            case .zakat: ZakatCalculatorView()
            case .assistant: AssistantView()
            case .settings: SettingsView()
            case .notificationSettings: NotificationSettingsView()
            case .prayerSettings: PrayerSettingsView()
            case .sources: SourcesView()
            case .announcements: AnnouncementsView()
            case .khatma: KhatmaView()
            case .trackers: TrackersView()
            case .stats: StatsView()
            }
        }
    }
}
