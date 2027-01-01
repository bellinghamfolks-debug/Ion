import SwiftUI
import WidgetKit

/// The card that tells returning learners about a large update.
enum WhatsNew {
    static let key = "whatsNew.seen", version = "3.5"
    static func markSeen(_ defaults: UserDefaults = .standard) { defaults.set(version, forKey: key) }
}

/// The "Today" tab: one plan, one large button.
struct TodayView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var store = DayPlanStore.shared
    @State private var flow: DayFlow?
    @State private var busy = false
    @AppStorage(WhatsNew.key) private var seenVersion = ""
    @AppStorage(JourneyNews.key) private var news = ""
    @AppStorage("today.advice") private var adviceSeen = false
    @AppStorage(FirstWeek.seenKey) private var seenDoor = ""
    @AppStorage(ItemStats.askedKey) private var qualityAsked = false
    @AppStorage(ItemStats.agreedKey) private var qualityAgreed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.cardSpacing) {
                welcome
                if let plan = store.plan {
                    day(plan)
                    CoachCard()
                    extraCard
                } else if store.failed {
                    InfoCard(title: LE("تعذر تجهيز يومك", "Your day could not be prepared"), systemImage: "exclamationmark.triangle.fill", tint: AppTheme.streak) {
                        Button(LE("حاول مرة أخرى", "Try again")) { Task { await store.refresh(container) } }.frame(minHeight: 44)
                    }
                } else {
                    ProgressView(LE("نجهّز يومك", "Preparing your day")).frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Today")
        .navigationTitle(LE("اليوم", "Today"))
        .toolbar {
            NavigationLink { CourseSearchView() } label: { Image(systemName: "magnifyingglass") }
                .accessibilityLabel(LE("البحث في كل المحتوى", "Search everything"))
        }
        .refreshable { await store.refresh(container) }
        .onAppear { Task { await refresh() } }
        .fullScreenCover(item: $flow) { DayFlowView(first: $0.step) }
    }

    private func refresh() async {
        await store.refresh(container)
        // The widget shows the same word and the same number of reviews.
        guard let catalog = try? await container.courseRepository.catalog() else { return }
        let word = DailyContentEngine.wordOfTheDay(catalog: catalog, level: session.selectedLevel)
        DailyWord.share(word.map { DailyWord(w: $0.english, ar: $0.arabic, ex: $0.example, exAr: $0.exampleArabic) },
                        due: await container.vocabularyRepository.dueCards(on: .now).count, left: store.plan.flatMap { $0.steps.isEmpty ? nil : $0.minutesLeft })
        WidgetCenter.shared.reloadAllTimelines()
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name.isEmpty ? L("مرحبًا") : Lf("مرحبًا، %@", name))
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            if session.streak > 0 {
                StatChip(systemImage: "flame.fill", tint: AppTheme.streak, value: "\(session.streak)", label: LE(ArabicCount.streakUnit(session.streak), "day streak"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var name: String {
        let local = session.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return local.isEmpty ? container.accountService.currentUser?.displayName.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" : local
    }

    // MARK: - The day

    @ViewBuilder
    private func day(_ plan: DayPlan) -> some View {
        if plan.steps.isEmpty {
            RestDayCard()
        } else if plan.isFinished {
            DayEndCard(plan: plan) { flow = DayFlow(step: $0) }
        } else {
            hero(plan)
            steps(plan)
            if plan.kind != .short, plan.minutesLeft > 10 {
                Button { run { await store.shorten(container); announce(LE("اختصرنا يومك إلى عشر دقائق.", "Your day is now ten minutes.")) } } label: {
                    Label(LE("يوم صعب؟ اجعله عشر دقائق", "A hard day? Make it ten minutes"), systemImage: "leaf.fill").frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)
                .disabled(busy)
                .accessibilityIdentifier("today.hard")
            }
        }
    }

    private func hero(_ plan: DayPlan) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(DayText.title(plan)).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(DayText.summary(plan)).font(.subheadline).opacity(0.92)
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
            Button { start(plan) } label: {
                Label(plan.started ? LE("أكمل يومي", "Go on with my day") : LE("ابدأ يومي", "Start my day"), systemImage: "play.fill")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .foregroundStyle(AppTheme.brand)
                    .background(.white, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier("today.start")
        }
        .padding(20)
        .background(AppTheme.heroGradient, in: RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
    }

    private func start(_ plan: DayPlan) {
        if case .step(let step) = plan.place { flow = DayFlow(step: step) } else { flow = DayFlow(step: nil) }
    }

    private func steps(_ plan: DayPlan) -> some View {
        DisclosureGroup {
            VStack(spacing: 10) {
                ForEach(plan.steps) { step in
                    Button { flow = DayFlow(step: step) } label: { DayStepRow(step: step, number: plan.number(of: step), done: plan.done.contains(step.id), skipped: plan.skipped.contains(step.id)) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
        } label: {
            Text(LE("خطوات اليوم", "Today's steps")).font(.headline).frame(minHeight: 44)
        }
        .accessibilityIdentifier("today.steps")
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        guard !busy else { return }
        busy = true
        Task { await work(); busy = false }
    }

    private func announce(_ text: String) { AccessibilityNotification.Announcement(text).post() }

    // MARK: - One card at most, below the day

    @ViewBuilder
    private var extraCard: some View {
        if !news.isEmpty {
            journeyNews
        } else if seenVersion != WhatsNew.version, !store.progress.lessons.isEmpty {
            whatsNew
        } else if let id = FirstWeek.newDoor(), seenDoor != id.rawValue {
            let door = PracticeCatalog.door(id)
            InfoCard(title: LfE("جديد اليوم: %@", "New today: %@", door.title), systemImage: door.icon, tint: door.tint) {
                Text(door.detail)
                NavigationLink(LE("ألقِ نظرة", "Have a look")) { DoorView(door: door) }.frame(minHeight: 44)
                Button(LE("ليس الآن", "Not now")) { seenDoor = door.id.rawValue }.frame(minHeight: 44)
            }
        } else if !qualityAsked, store.progress.lessons.values.filter({ $0.completedAt != nil }).count >= 5 {
            InfoCard(title: LE("ساعدنا نكتشف الأسئلة الخطأ", "Help us find questions with mistakes"), systemImage: "flag.fill") {
                Text(LE("نرسل عدد الإجابات الصحيحة والخاطئة لكل سؤال فقط، دون اسمك ودون إجابتك. السؤال الذي يخطئ فيه الجميع غالبًا فيه عيب.",
                        "We send only how many times each question was right or wrong, without your name or your answer. A question everyone misses usually has a fault."))
                Button(LE("أوافق", "I agree")) { qualityAgreed = true; qualityAsked = true }.frame(minHeight: 44)
                Button(LE("لا، شكرًا", "No, thanks")) { qualityAsked = true }.frame(minHeight: 44)
            }
        } else if !adviceSeen, settings.dailyGoalMinutes >= 240, settings.week.days.count == 7, settings.week.review == nil {
            InfoCard(title: LE("نصيحة", "A word of advice"), systemImage: "lightbulb.fill", tint: AppTheme.warning) {
                Text(LE("أربع ساعات كل يوم دون يوم أخف متعبة، وما تتعلمه يثبت أكثر مع يوم مراجعة في الأسبوع.",
                        "Four hours every day without a lighter one is tiring, and what you learn stays better with one review day a week."))
                Button(LE("أضف يوم مراجعة", "Add a review day")) { settings.weeklyReview = true; adviceSeen = true }.frame(minHeight: 44)
                Button(LE("أبقِه كما هو", "Keep it as it is")) { adviceSeen = true }.frame(minHeight: 44)
            }
        }
    }

    /// The learner moved up, or finished the course.
    @ViewBuilder
    private var journeyNews: some View {
        if news == JourneyNews.finished {
            InfoCard(title: LE("أنهيت المنهج كله", "You finished the whole course"), systemImage: "trophy.fill", tint: AppTheme.gold) {
                Text(LE("من أول درس إلى آخر مستوى. أيامك تستمر لتبقى لغتك حيّة: مراجعة، واستماع، وكتابة، وكلام مع مدرّسك.",
                        "From the first lesson to the last level. Your days go on so that your English stays alive: review, listening, writing, and talks with your tutor."))
                newsButtons
            }
        } else {
            let level = news.replacingOccurrences(of: JourneyNews.notYet, with: "")
            if news.hasSuffix(JourneyNews.notYet) {
                InfoCard(title: LfE("نكمل إلى دروس %@", "On to the lessons of %@", level), systemImage: "arrow.forward.circle.fill", tint: AppTheme.accentTeal) {
                    Text(LE("لم يثبت مستواك السابق في الاختبار بعد، فلا نحسبه متقنًا. تبدأ الدروس الجديدة، وأيامك تعود إلى ما نقص منه، ثم نقيسه من جديد.",
                            "The test hasn't confirmed your last level yet, so we don't call it mastered. The new lessons begin, your days go back to what was missing, and then we measure again."))
                    NavigationLink(LE("مهاراتي ومستواي", "My skills and level")) { SkillsDashboardView() }.frame(minHeight: 44)
                    Button(LE("فهمت، أخفِ هذه البطاقة", "Got it, hide this card")) { news = "" }.frame(minHeight: 44)
                }
            } else {
                InfoCard(title: LfE("انتقلت إلى المستوى %@", "You moved up to level %@", level), systemImage: "flag.checkered", tint: AppTheme.gold) {
                    Text(LE("أحسنت. دروسك وأيامك صارت من مستواك الجديد، ونُبقي مراجعة ما سبق.", "Well done. Your lessons and days are at your new level, and we keep reviewing what came before."))
                    newsButtons
                }
            }
        }
    }

    @ViewBuilder
    private var newsButtons: some View {
        NavigationLink(LE("شهاداتي", "My certificates")) { CertificatesView() }.frame(minHeight: 44)
        Button(LE("رائع، أخفِ هذه البطاقة", "Great, hide this card")) { news = "" }.frame(minHeight: 44)
    }

    private var whatsNew: some View {
        InfoCard(title: LE("أيامك تعرفك أكثر الآن", "Your days know you better now"), systemImage: "sparkles", tint: AppTheme.gold) {
            Text(LE("نبحث عن السبب تحت الخطأ قبل علاجه، ونسألك عما أتقنته بعد أسابيع لنعرف ما ثبت، ونخفف يومك إذا تعبت. ومدرّبك يقرأ نتائجك، ويغيّر طريقته إذا لم تنجح، ويختار من التطبيق كله. لا تحتاج إلى متابعة شيء.",
                    "We look for the cause under a mistake before treating it, ask about what you mastered weeks later to see what stayed, and lighten a day when you are tired. Your coach reads your results, changes its way when it doesn't work, and chooses from the whole app. There is nothing for you to manage."))
            NavigationLink(LE("طريقك القادم", "The road ahead")) { RoadAheadView() }.frame(minHeight: 44)
            NavigationLink(LE("أخبر مدرّبك عن هدفك", "Tell your coach about your goal")) { CoachFileView() }.frame(minHeight: 44)
            NavigationLink(LE("اقرأ دليل الاستخدام", "Read the guide")) { UsageGuideView() }.frame(minHeight: 44)
            Button(LE("فهمت، أخفِ هذه البطاقة", "Got it, hide this card")) { seenVersion = WhatsNew.version }.frame(minHeight: 44)
        }
    }
}

/// How a day is said, on the Today tab and inside the flow.
enum DayText {
    static func title(_ plan: DayPlan) -> String {
        switch plan.kind {
        case .study, .rest: return plan.started ? LE("نكمل يومك", "On with your day") : LE("يومك جاهز", "Your day is ready")
        case .review: return LE("يوم مراجعة", "Review day")
        case .comeback: return LE("أهلًا بعودتك", "Welcome back")
        case .short: return LE("يوم قصير", "A short day")
        }
    }

    static func summary(_ plan: DayPlan) -> String {
        let left = plan.steps.filter { !plan.isOver($0) }.count
        let time = plan.started
            ? LfE("بقي %@، %@.", "%@ left, %@.", LE(ArabicCount.minutes(plan.minutesLeft), "\(plan.minutesLeft) min"), LE(ArabicCount.steps(left), "\(left) steps"))
            : LfE("%@، %@.", "%@, %@.", LE(ArabicCount.minutes(plan.minutes), "\(plan.minutes) minutes"), LE(ArabicCount.steps(left), "\(left) steps"))
        switch plan.kind {
        case .review where !plan.started: return time + " " + LE("لا جديد اليوم: نثبّت ما تعلمته، ونسمع شيئًا ممتعًا.", "Nothing new today: we fix what you learned and hear something enjoyable.")
        case .comeback where !plan.started: return time + " " + LE("نبدأ بخفة، ولا شيء متراكم عليك.", "We start gently, and nothing has piled up.")
        default: return time
        }
    }

    static func next(_ tomorrow: DayPlanStore.Tomorrow) -> String {
        let day = tomorrow.days == 1 ? LE("غدًا", "Tomorrow") : LfE("يوم %@", "On %@", StudyWeek.name(tomorrow.weekday))
        if tomorrow.kind == .review { return LfE("%@: يوم مراجعة خفيف.", "%@: a light review day.", day) }
        guard let lesson = tomorrow.lesson else { return LfE("%@: يوم جديد بحسب نتائجك.", "%@: a new day built on your results.", day) }
        return tomorrow.secondHalf ? LfE("%@: النصف الثاني من «%@».", "%@: the second half of “%@”.", day, lesson) : LfE("%@: درس «%@».", "%@: the lesson “%@”.", day, lesson)
    }
}

struct DayStepRow: View {
    let step: DayStep
    let number: Int
    let done: Bool
    let skipped: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : step.item.kind.icon).foregroundStyle(done ? AppTheme.success : AppTheme.brand).frame(width: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(number). \(step.item.kind.title)").font(.caption.bold()).foregroundStyle(.secondary)
                Text(LE(step.item.titleAr, step.item.title)).font(.headline)
                Text(LE(ArabicCount.minutes(step.item.minutes), "\(step.item.minutes) minutes")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? LE("مكتملة", "Done") : (skipped ? LE("تخطيتها", "Skipped") : ""))
        .accessibilityAddTraits(.isButton)
    }
}

/// The end of the day: what was learned, what comes next, and one question that can be ignored.
struct DayEndCard: View {
    let plan: DayPlan
    let open: (DayStep) -> Void
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var store = DayPlanStore.shared
    @State private var busy = false
    @State private var nothingLeft = false

    private var done: [DayStep] { plan.steps.filter { plan.done.contains($0.id) } }
    @ObservedObject private var coach = CoachGuideStore.shared

    var body: some View {
        InfoCard(title: store.timeLeft == nil ? LE("انتهى يومك", "Your day is done") : LE("أنهيت خطوات يومك", "You finished today's steps"), systemImage: "trophy.fill", tint: AppTheme.success) {
            if !done.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(LfE("تدربت اليوم %@، وأنهيت:", "You practised for %@ today, and finished:", LE(ArabicCount.minutes(max(1, Int(store.studied.rounded()))), "\(max(1, Int(store.studied.rounded()))) minutes")))
                    ForEach(done) { step in Label(LE(step.item.titleAr, step.item.title), systemImage: "checkmark") }
                }
                .accessibilityElement(children: .combine)
            }
            if let tomorrow = store.tomorrow { Text(DayText.next(tomorrow)).fontWeight(.semibold) }
            if coach.isStudying { Text(LE("مدرّبك يقرأ نتائج يومك الآن ليجهّز ما بعده. لا تحتاج إلى الانتظار.", "Your coach is reading today's results to prepare what comes next. You don't need to wait.")) }
        }
        .task { await coach.follow(container) }
        if store.timeLeft != nil || store.onward != nil { goOn(store.timeLeft, store.onward) }
        if let minutes = store.longerDay(settings) { longer(minutes) }
        if !done.isEmpty {
            InfoCard(title: LE("كيف كان يومك؟", "How was your day?"), systemImage: "slider.horizontal.3") {
                if let feedback = plan.feedback {
                    Text(thanks(feedback))
                } else {
                    ForEach(DayFeedback.allCases) { option in
                        Button { store.rate(option); AccessibilityNotification.Announcement(thanks(option)).post() } label: {
                            Text(option.title).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("today.feel.\(option.rawValue)")
                    }
                }
            }
        }
        Button {
            guard !busy else { return }
            busy = true
            Task {
                if let step = await store.addStep(container) { open(step) } else { nothingLeft = true }
                busy = false
            }
        } label: {
            Label(LE("عندي وقت أكثر", "I have more time"), systemImage: "plus.circle.fill").frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
        }
        .buttonStyle(.bordered)
        .disabled(busy)
        .accessibilityIdentifier("today.more")
        if nothingLeft { Text(LE("لا خطوة أخرى تناسبك الآن. تجد كل شيء في «تدرّب».", "No other step suits you now. Everything is in Practice.")) }
    }

    /// What is left of the learner's own time comes first. Without any, the lesson is only offered.
    private func goOn(_ left: Int?, _ lesson: DayStep?) -> some View {
        let lesson = lesson.flatMap { step in left.map { step.item.minutes <= $0 + 4 } ?? true ? step : nil }
        let isRest = lesson?.item.part == 2, name = lesson.map { LE($0.item.titleAr, $0.item.title) } ?? ""
        let title = left.map { LfE("بقي من وقتك نحو %@", "About %@ of your time is left", time($0)) }
            ?? (isRest ? LE("عندك وقت؟ أكمل درسك", "Have time? Finish your lesson") : LE("عندك وقت؟ ابدأ درسك القادم", "Have time? Start your next lesson"))
        return InfoCard(title: title, systemImage: left == nil ? "book.fill" : "clock.fill", tint: AppTheme.accentTeal) {
            if left != nil {
                Text(LfE("درست فعليًا %@ من %@.", "You really studied for %@ of %@.", time(max(1, Int(store.studied.rounded()))), time(plan.target)))
            }
            if lesson != nil {
                Text(isRest ? LfE("بقي النصف الثاني من «%@».", "The second half of “%@” is left.", name) : LfE("درسك القادم: «%@».", "Your next lesson: “%@”.", name))
            }
            Button { carryOn(lesson) } label: { Text(lesson.map(lessonTitle) ?? LE("أكمل وقتي", "Use my time")).frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.borderedProminent)
                .disabled(busy)
                .accessibilityIdentifier(lesson == nil ? "today.time" : "today.lesson")
            Text(LE("ويمكنك أن تكتفي: يومك مكتمل وسلسلتك محفوظة.", "You can also stop here: your day is complete and your streak is safe.")).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func time(_ value: Int) -> String { LE(ArabicCount.minutes(value), "\(value) min") }

    private func lessonTitle(_ step: DayStep) -> String {
        switch step.item.part {
        case 2: return LfE("أكمل الدرس، %@", "Finish the lesson, %@", time(step.item.minutes))
        case 1: return LfE("ابدأ نصف الدرس، %@", "Start half of it, %@", time(step.item.minutes))
        default: return LfE("ابدأ الدرس، %@", "Start the lesson, %@", time(step.item.minutes))
        }
    }

    private func carryOn(_ lesson: DayStep?) {
        if let lesson {
            store.add(lesson)
            open(lesson)
            return
        }
        guard !busy else { return }
        busy = true
        Task {
            if let step = await store.useTimeLeft(container) { open(step) } else { nothingLeft = true }
            busy = false
        }
    }

    private func longer(_ minutes: Int) -> some View {
        let now = settings.effectiveDailyGoalMinutes
        func text(_ value: Int) -> String { LE(ArabicCount.minutes(value), "\(value) minutes") }
        return InfoCard(title: LE("هل نزيد وقتك قليلًا؟", "A little more time each day?"), systemImage: "clock.badge.questionmark", tint: AppTheme.accentTeal) {
            Text(LfE("درست أكثر من وقتك في آخر ثلاثة أيام دراسة. يمكننا أن نجعل يومك %@ من يومك القادم.", "You studied beyond your time on your last three study days. We can make your day %@ from the next one.", text(minutes)))
            Button(LfE("نعم، %@", "Yes, %@", text(minutes))) { store.answerLongerDay(minutes, settings) }.frame(minHeight: 44).accessibilityIdentifier("today.longer")
            Button(LfE("لا، يكفيني %@", "No, %@ is enough", text(now))) { store.answerLongerDay(nil, settings) }.frame(minHeight: 44)
        }
    }

    private func thanks(_ feedback: DayFeedback) -> String {
        switch feedback {
        case .easy: return LE("سنزيد الجديد قليلًا في أيامك القادمة.", "We'll add a little more that is new to your next days.")
        case .right: return LE("ممتاز، نستمر بهذا القدر.", "Good, we'll keep to this much.")
        case .hard: return LE("سنخفف أيامك القادمة قليلًا.", "We'll make your next days a little lighter.")
        }
    }
}

/// A day the learner keeps free. Study is still one tap away.
struct RestDayCard: View {
    @EnvironmentObject private var container: AppContainer
    @ObservedObject private var store = DayPlanStore.shared
    @State private var busy = false

    var body: some View {
        InfoCard(title: LE("اليوم راحة", "Today is a day off"), systemImage: "moon.zzz.fill", tint: AppTheme.accentTeal) {
            Text(LE("الراحة جزء من التعلّم، وسلسلتك محفوظة.", "Rest is part of learning, and your streak is safe."))
            if let tomorrow = store.tomorrow { Text(DayText.next(tomorrow)) }
            Button(LE("أريد مراجعة خفيفة", "I'd like a light review")) { study(light: true) }.frame(minHeight: 44).accessibilityIdentifier("today.light")
            Button(LE("أريد يومًا كاملًا", "I'd like a full day")) { study(light: false) }.frame(minHeight: 44).accessibilityIdentifier("today.full")
        }
        .disabled(busy)
    }

    private func study(light: Bool) {
        busy = true
        Task { await store.study(container, light: light); busy = false }
    }
}
