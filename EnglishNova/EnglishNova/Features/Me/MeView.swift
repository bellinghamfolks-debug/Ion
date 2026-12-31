import SwiftUI

/// The "Me" tab: six rows, each with everything of its kind behind it.
struct MeView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var account: AccountService
    @State private var openMistakes = 0
    @State private var dueWords = 0

    var body: some View {
        List {
            Section { header }
            Section {
                NavigationLink { MyReviewView(openMistakes: openMistakes, dueWords: dueWords) } label: {
                    PracticeRow(title: LE("مراجعتي", "My review"),
                                detail: dueWords > 0 ? LfE("%@ حان وقتها", "%@ due", LE(ArabicCount.words(dueWords), "\(dueWords) words")) : LE("الكلمات والدروس والأخطاء", "Words, lessons and mistakes"),
                                icon: "arrow.triangle.2.circlepath", tint: AppTheme.accentTeal)
                }
                .accessibilityIdentifier("me.review")
                NavigationLink { MyProgressView() } label: {
                    PracticeRow(title: LE("تقدّمي", "My progress"), detail: LE("مدرّبك، ومهاراتك وأهدافك وشهاداتك", "Your coach, skills, goals and certificates"), icon: "chart.xyaxis.line", tint: AppTheme.success)
                }
                .accessibilityIdentifier("me.progress")
                NavigationLink { MyWordsView() } label: {
                    PracticeRow(title: LE("كلماتي", "My words"), detail: LE("ما تعلمته، وكلمة اليوم", "What you learned, and the word of the day"), icon: "character.book.closed.fill", tint: AppTheme.brand)
                }
                .accessibilityIdentifier("me.words")
                NavigationLink { MyFriendsView() } label: {
                    PracticeRow(title: LE("الأصدقاء والدوري", "Friends and league"), detail: LE("هدف مشترك، ومنافسة أسبوعية", "A shared goal and a weekly contest"), icon: "person.3.fill", tint: AppTheme.streak)
                }
                .accessibilityIdentifier("me.friends")
                NavigationLink { AccountView() } label: {
                    PracticeRow(title: account.isAuthenticated ? LE("حسابي", "My account") : LE("تسجيل الدخول", "Sign in"),
                                detail: account.isAuthenticated ? LE("المزامنة والملف الشخصي", "Sync and profile") : LE("احفظ تقدّمك على كل أجهزتك", "Keep your progress on all your devices"),
                                icon: "person.crop.circle.fill", tint: AppTheme.brand)
                }
                .accessibilityIdentifier("me.account")
                NavigationLink { SettingsView() } label: {
                    PracticeRow(title: L("الإعدادات"), detail: LE("وقتك وأيامك، والتذكير، والصوت، والخصوصية", "Your time and days, reminders, voice and privacy"), icon: "gearshape.fill", tint: .gray)
                }
                .accessibilityIdentifier("me.settings")
            }
        }
        .diagnosticsScreen("Me")
        .navigationTitle(LE("أنا", "Me"))
        .task { await load() }
        .refreshable { await load() }
    }

    private var displayName: String {
        let local = session.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !local.isEmpty { return local }
        return account.currentUser?.displayName ?? ""
    }

    private var header: some View {
        HStack(spacing: 16) {
            Text(initials)
                .font(.title2.bold())
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(AppTheme.brandGradient, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(displayName.isEmpty ? LE("متعلّم EnglishNova", "EnglishNova learner") : displayName)
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { chips }
                    VStack(alignment: .leading, spacing: 6) { chips }
                }
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var chips: some View {
        StatChip(systemImage: "flame.fill", tint: AppTheme.streak, value: "\(session.streak)", label: LE(ArabicCount.dayUnit(session.streak), session.streak == 1 ? "day" : "days"))
        if session.streakFreezes > 0 {
            StatChip(systemImage: "snowflake", tint: AppTheme.accentTeal, value: "\(session.streakFreezes)", label: LE("حماية للسلسلة", "streak freeze"))
        }
        StatChip(systemImage: "star.fill", tint: AppTheme.warning, value: "\(session.points)", label: LE("نقطة", "pts"))
        StatChip(systemImage: "graduationcap.fill", tint: AppTheme.brand, value: session.selectedLevel.rawValue, label: "")
    }

    private var initials: String {
        let letters = displayName.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "EN" : String(letters).uppercased()
    }

    private func load() async {
        async let memory = container.learningMemoryRepository.snapshot()
        async let due = container.vocabularyRepository.dueCards(on: .now)
        let catalog = try? await container.courseRepository.catalog()
        let loadedMemory = await memory
        let loadedDue = await due
        openMistakes = RemedialPracticeEngine.items(mistakes: loadedMemory.mistakes, catalog: catalog, limit: 99).count
        dueWords = loadedDue.count
    }
}

struct MyReviewView: View {
    let openMistakes: Int
    let dueWords: Int

    var body: some View {
        List {
            NavigationLink { ReviewView() } label: {
                PracticeRow(title: LE("راجع الآن", "Review now"), detail: dueWords > 0 ? LfE("%@ حان وقتها", "%@ due", LE(ArabicCount.words(dueWords), "\(dueWords) words")) : LE("الدروس والكلمات", "Lessons and words"),
                            icon: "arrow.triangle.2.circlepath", tint: AppTheme.accentTeal)
            }
            NavigationLink { RemedialPracticeView() } label: {
                PracticeRow(title: LE("تدرّب على أخطائك", "Practise your mistakes"),
                            detail: openMistakes > 0 ? LfE("%@ أخطاء مفتوحة", "%@ open mistakes", "\(openMistakes)") : LE("لا أخطاء مفتوحة", "No open mistakes"),
                            icon: "arrow.uturn.backward.circle.fill", tint: AppTheme.streak)
            }
            NavigationLink { MistakeNotebookView() } label: {
                PracticeRow(title: L("دفتر الأخطاء"), detail: LE("كل ملاحظاتك في مكان واحد", "All your notes in one place"), icon: "exclamationmark.bubble.fill", tint: AppTheme.streak)
            }
        }
        .diagnosticsScreen("MyReview")
        .navigationTitle(LE("مراجعتي", "My review"))
    }
}

struct MyProgressView: View {
    @ObservedObject private var store = DayPlanStore.shared

    var body: some View {
        List {
            if !store.targets.isEmpty {
                Section {
                    ForEach(store.targets) { target in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(target.topic.title).font(.body.weight(.semibold))
                            Text(target.successes == 0 ? LfE("أخطأت فيه %@ مرات", "Missed %@ times", "\(target.count)") : LE("نجحت مرة، وبقيت مرة في يوم آخر", "Right once; once more on another day"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text(LE("أهدافك الآن", "Your goals now"))
                } footer: {
                    Text(LE("خطأ تكرر ثلاث مرات يصبح هدفًا، ويدخل في أيامك حتى تنجح فيه في يومين مختلفين.", "A mistake made three times becomes a goal, and joins your days until you get it right on two different days."))
                }
            }
            Section {
                NavigationLink { SkillsDashboardView() } label: { PracticeRow(title: LE("مهاراتي ومستواي", "My skills and level"), detail: LE("المهارات الست وتقدير مستواك", "Six skills and your estimated level"), icon: "hexagon.fill", tint: AppTheme.brand) }.accessibilityIdentifier("progress.skills")
                NavigationLink { HonestBoardView() } label: { PracticeRow(title: LE("أين أنا بصدق؟", "Where am I, honestly?"), detail: LE("كلمات متقنة، وأخرى على وشك أن تُنسى، وموعد المستوى التالي", "Words mastered, words slipping, and when the next level comes"), icon: "scope", tint: AppTheme.accentTeal) }.accessibilityIdentifier("progress.board")
                NavigationLink { RoadAheadView() } label: { PracticeRow(title: LE("طريقك القادم", "The road ahead"), detail: LE("أسبوعك وشهرك والأشهر الثلاثة القادمة", "Your week, your month and the next three months"), icon: "signpost.right.fill", tint: AppTheme.brand) }.accessibilityIdentifier("progress.road")
                NavigationLink { WeeklyProgressReportView() } label: { PracticeRow(title: L("التقرير الأسبوعي"), detail: LE("ملخص أسبوعك", "Your week at a glance"), icon: "doc.text.image.fill", tint: AppTheme.success) }
                NavigationLink { LearningInsightsView() } label: { PracticeRow(title: L("تحليل التقدّم"), detail: LE("نقاط قوتك وما يحتاج تدريبًا", "Your strengths and what needs practice"), icon: "chart.xyaxis.line", tint: AppTheme.success) }
                NavigationLink { CoachFileView() } label: { PracticeRow(title: LE("مدرّبك", "Your coach"), detail: LE("سبب أخطائك وعلاجها، ومكان تخبره فيه عن هدفك", "Why your mistakes happen, the cure, and a place to say what you want"), icon: "sparkles", tint: AppTheme.brand) }
                NavigationLink { AchievementsView() } label: { PracticeRow(title: L("الإنجازات"), detail: LE("الأوسمة التي حصلت عليها", "Badges you have earned"), icon: "trophy.fill", tint: AppTheme.warning) }
                NavigationLink { CertificatesView() } label: { PracticeRow(title: LE("شهاداتي", "My certificates"), detail: LE("شهادة لكل مستوى برمز تحقق", "One for each level, with a verification code"), icon: "rosette", tint: AppTheme.gold) }
            }
        }
        .diagnosticsScreen("MyProgress")
        .navigationTitle(LE("تقدّمي", "My progress"))
    }
}

struct MyWordsView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var word: VocabularyWord?

    var body: some View {
        List {
            NavigationLink { WordbookView() } label: {
                PracticeRow(title: L("دفتر المفردات"), detail: LE("الكلمات التي تعلمتها، بملاحظاتك", "Words you have learned, with your notes"), icon: "character.book.closed.fill", tint: AppTheme.brand)
            }
            NavigationLink { ExtraWordsView() } label: {
                PracticeRow(title: LE("الكلمات الأكثر استخدامًا", "Most-used words"), detail: LE("عشر كلمات في كل مجموعة", "Ten words in each set"), icon: "text.book.closed.fill", tint: AppTheme.accentTeal)
            }
            if let word {
                Section(LE("كلمة اليوم", "Word of the day")) {
                    WordRow(english: word.english, arabic: word.arabic)
                    if !word.example.isEmpty { SpokenEnglish(word.example).foregroundStyle(.secondary) }
                    Button(LfE("استمع إلى %@", "Listen to %@", word.english), systemImage: "speaker.wave.2.fill") { container.textToSpeech.speak(word.english) }
                    Button(LE("أضفها إلى مراجعتي", "Add to my review"), systemImage: "plus.circle") {
                        Task { await container.vocabularyRepository.add(words: [word]) }
                        ToastCenter.shared.show(LfE("أُضيفت «%@» إلى مراجعتك", "Added “%@” to your review", word.english))
                    }
                }
            }
        }
        .diagnosticsScreen("MyWords")
        .navigationTitle(LE("كلماتي", "My words"))
        .task { word = DailyContentEngine.wordOfTheDay(catalog: try? await container.courseRepository.catalog(), level: session.selectedLevel) }
    }
}

struct MyFriendsView: View {
    var body: some View {
        List {
            NavigationLink { GroupsView() } label: { PracticeRow(title: LE("مجموعات الأصدقاء", "Friend groups"), detail: LE("هدف أسبوعي مشترك تدخله برمز", "A shared weekly goal, joined with a code"), icon: "person.3.fill", tint: AppTheme.brand) }
            NavigationLink { LeagueView() } label: { PracticeRow(title: LE("الدوري الأسبوعي", "Weekly league"), detail: LE("نافس متعلّمين في مستواك هذا الأسبوع", "Compete with learners in your tier this week"), icon: "trophy.circle.fill", tint: AppTheme.streak) }
            NavigationLink { LeaderboardView() } label: { PracticeRow(title: L("الترتيب"), detail: LE("قارن نقاطك", "Compare your points"), icon: "list.number", tint: AppTheme.warning) }
        }
        .diagnosticsScreen("MyFriends")
        .navigationTitle(LE("الأصدقاء والدوري", "Friends and league"))
    }
}
