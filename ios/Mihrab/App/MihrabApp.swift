import SwiftUI
import SwiftData
import BackgroundTasks

@main
struct MihrabApp: App {
    @UIApplicationDelegateAdaptor(MihrabAppDelegate.self) private var appDelegate
    @State private var model = AppModel()
    @State private var router = AppRouter.shared
    @Environment(\.scenePhase) private var scenePhase
    private let container = WorshipSchema.shared

    @State private var showLaunch = !ProcessInfo.processInfo.arguments.contains("-uitest.skipLaunch")

    init() {
        FontRegistry.registerBundledFonts()
        Self.configureAppearance()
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

    /// Kufi titles, white over the tiled frieze that every screen has behind its navigation bar.
    private static func configureAppearance() {
        let ink = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.96, green: 0.97, blue: 0.95, alpha: 1) : UIColor(red: 0.07, green: 0.13, blue: 0.18, alpha: 1) }
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.largeTitleTextAttributes = [.font: FontRegistry.kufi(.largeTitle, size: 38, weight: .bold), .foregroundColor: ink]
        nav.titleTextAttributes = [.font: FontRegistry.kufi(.headline, size: 20, weight: .semibold), .foregroundColor: ink]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        tab.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.05, green: 0.11, blue: 0.14, alpha: 1) : UIColor(red: 0.976, green: 0.98, blue: 0.965, alpha: 1) }
        tab.shadowColor = UIColor(red: 0.79, green: 0.64, blue: 0.36, alpha: 0.35)
        // The system's grey for the other tabs is under 3:1; this is the app's secondary ink.
        let quiet = UIColor(MihrabPalette.textSecondary)
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = quiet
            item.normal.titleTextAttributes = [.foregroundColor: quiet]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .overlay(alignment: .top) { AdhanNowPlayingBanner() }
                .overlay {
                    if showLaunch { LaunchSequence { showLaunch = false }.transition(.identity) }
                }
                .environment(model)
                .environment(router)
                .environment(\.layoutDirection, model.layoutDirection)
                .preferredColorScheme(model.colorScheme)
                .modelContainer(container)
                .task {
                    await model.start()
                    #if DEBUG
                    router.openForTesting()
                    await router.followTour()
                    #endif
                }
                .onOpenURL { router.open(url: $0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await model.becameActive() } }
                    if phase == .background { model.scheduleBackgroundRefresh() }
                }
        }
    }
}

/// The simplified app: one stack over the large-button home.
private struct SimpleRootView: View {
    @Environment(AppRouter.self) private var router
    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.homePath) { SimpleHomeView().routeDestinations() }
            .tint(router.homePath.barTint(.home))
    }
}

private extension View {
    /// On iPad the tabs become a sidebar when there is room.
    @ViewBuilder
    func adaptiveTabs() -> some View {
        if #available(iOS 18.0, *) { tabViewStyle(.sidebarAdaptable) } else { self }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(SimpleHomeView.storageKey) private var simple = false

    var body: some View {
        if model.hasCompletedOnboarding {
            if simple { SimpleRootView() } else { RootTabView() }
        } else {
            OnboardingView()
        }
    }
}

private extension Array where Element == Route {
    /// Back and the bar's buttons: white on the tiles and the night screens, the section's own
    /// colour on the paper of the mushaf. The screens set their own tint for what they hold.
    func barTint(_ section: MihrabPalette.Section) -> Color {
        switch last {
        case .surah?, .page?: return section.tint
        default: return .white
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
            .tint(router.homePath.barTint(.home))
            .tabItem { Label { Text("tab.home") } icon: { Image(uiImage: TabIcons.shared.home) } }
            .tag(AppTab.home)

            NavigationStack(path: $router.prayerPath) {
                PrayerTimesView().routeDestinations()
            }
            .tint(router.prayerPath.barTint(.prayer))
            .tabItem { Label { Text("tab.prayer") } icon: { Image(uiImage: TabIcons.shared.prayer) } }
            .tag(AppTab.prayer)

            NavigationStack(path: $router.quranPath) {
                QuranHomeView().routeDestinations()
            }
            .tint(router.quranPath.barTint(.quran))
            .tabItem { Label { Text("tab.quran") } icon: { Image(uiImage: TabIcons.shared.quran) } }
            .tag(AppTab.quran)

            NavigationStack(path: $router.worshipPath) {
                WorshipView().routeDestinations()
            }
            .tint(router.worshipPath.barTint(.worship))
            .tabItem { Label { Text("tab.worship") } icon: { Image(uiImage: TabIcons.shared.worship) } }
            .tag(AppTab.worship)

            NavigationStack(path: $router.morePath) {
                MoreView().routeDestinations()
            }
            .tint(router.morePath.barTint(.more))
            .tabItem { Label { Text("tab.more") } icon: { Image(uiImage: TabIcons.shared.more) } }
            .tag(AppTab.more)
        }
        .adaptiveTabs()
        .tint(router.tab.section.tint)
        .sensoryFeedback(.selection, trigger: router.tab)
        .onChange(of: router.pendingPrayerLog != nil) { _, has in
            guard has, let pending = router.pendingPrayerLog else { return }
            PrayerTracker(context: context, zone: model.timeZone).set(pending.0, on: pending.1, status: .onTime)
            router.pendingPrayerLog = nil
        }
    }
}

/// Tab icons from Mihrab's glyph set, rendered once.
@MainActor
final class TabIcons {
    static let shared = TabIcons()
    let home = MihrabGlyph.home.templateImage()
    let prayer = MihrabGlyph.prayer.templateImage()
    let quran = MihrabGlyph.quran.templateImage()
    let worship = MihrabGlyph.worship.templateImage()
    let more = MihrabGlyph.more.templateImage()
}

extension AppTab {
    var section: MihrabPalette.Section {
        switch self {
        case .home: return .home
        case .prayer: return .prayer
        case .quran: return .quran
        case .worship: return .worship
        case .more: return .more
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
            case .tasbeeh: MisbahaView()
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
            case .privacy: LegalDocumentView(document: .privacy)
            case .terms: LegalDocumentView(document: .terms)
            case .diagnostics: DiagnosticsView()
            case .help: HelpView()
            case .about: AboutView()
            case .zakatFitr: ZakatAlFitrView()
            case .laylatAlQadr: LaylatAlQadrView()
            case .translations: TranslationsView()
            case .reciterDownloads: ReciterDownloadsView()
            case .quranSettings: QuranSettingsView()
            case .prayerAlert(let p): PrayerAlertDetail(prayer: p)
            case .guide(let id): GuideView(guideID: id)
            case .hajj: HajjHubView()
            case .ritualCounter(let kind): RitualCounterView(kind: kind)
            case .travel: TravelView()
            case .recite(let s, let from, let to): RecitationCheckView(surah: s, from: from, to: to)
            case .hifz: HifzView()
            case .meaningSearch(let q): MeaningSearchView(initial: q)
            case .askAyah(let s, let a): AskAyahView(surah: s, ayah: a)
            case .mushafCamera: MushafCameraView()
            case .voiceCommands: VoiceCommandView()
            case .hadithCheck: HadithCheckView()
            case .groups: GroupsView()
            case .group(let code): GroupView(code: code)
            case .kids: KidsCornerView()
            }
        }
    }
}


/// While the full adhan plays: the prayer's name, moving sound bars and a stop button.
struct AdhanNowPlayingBanner: View {
    @State private var player = FullAdhanPlayer.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if player.isPlaying {
            HStack(spacing: 12) {
                ZStack {
                    StarPolygon(points: 8, innerRatio: 0.84).fill(MihrabPalette.goldLeaf)
                    GlyphView(.adhan, size: 20, weight: 1.2).foregroundStyle(MihrabPalette.ink)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("adhan.nowPlaying").font(.caption.weight(.semibold)).foregroundStyle(MihrabPalette.goldLight)
                    Text(player.prayerName.map { L10n.t("adhan.forPrayer", $0) } ?? L10n.t("adhan.title"))
                        .font(Theme.headline).foregroundStyle(.white)
                }
                Spacer(minLength: 8)
                SoundBars(animating: !reduceMotion).frame(width: 26, height: 18).accessibilityHidden(true)
                Button { player.stop() } label: {
                    Image(systemName: "stop.fill").font(.headline).foregroundStyle(MihrabPalette.ink)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(MihrabPalette.goldLeaf))
                }
                .accessibilityLabel(Text("adhan.stop"))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(TileShape(notch: 14).fill(MihrabPalette.night.opacity(0.92)))
            .overlay(TileShape(notch: 14).strokeBorder(MihrabPalette.gold.opacity(0.6), lineWidth: 0.8))
            .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .contain)
        }
    }
}

private struct SoundBars: View {
    let animating: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !animating)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<4, id: \.self) { i in
                    LintelShape().fill(MihrabPalette.goldLight)
                        .frame(width: 3.5, height: 5 + 13 * abs(sin(t * (2.2 + Double(i) * 0.7) + Double(i))))
                }
            }
        }
    }
}
