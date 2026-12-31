import SwiftUI

@MainActor
final class DailyPlanViewModel: ObservableObject {
    /// The IELTS pathway keeps its own plan; every other learner gets `items`.
    @Published var plan: DailyLearningPlan?
    @Published var items: [StudyItem] = []
    @Published var done: Set<String> = []
    @Published var minutes = 0
    @Published var loggedMinutes = 0
    @Published var weights: [AdvancedSkillDomain: Double] = [:]
    @Published var lessonByID: [String: Lesson] = [:]
    @Published var isLoading = true
    @Published var errorMessage: String?

    func load(container: AppContainer, rebuilding: Bool = false) async {
        // Coming back from an activity refreshes what is done without emptying the screen.
        isLoading = items.isEmpty && plan == nil
        defer { isLoading = false }
        let settings = container.settings, level = container.session.selectedLevel
        do {
            let catalog = try await container.courseRepository.catalog()
            let progress = await container.progressRepository.snapshot()
            let due = await container.vocabularyRepository.dueCards(on: .now)
            lessonByID = Dictionary(uniqueKeysWithValues: catalog.levels.flatMap(\.units).flatMap(\.lessons).map { ($0.id, $0) })
            if settings.selectedLearningPathway == .academicIELTS {
                plan = LearningPlanner.makePlan(catalog: catalog, progress: progress, dueCards: due, level: level, targetMinutes: settings.dailyGoalMinutes,
                                                reducePressure: settings.reduceLearningPressure, studyMode: settings.studyMode, pathway: settings.selectedLearningPathway)
                items = []
                return
            }
            plan = nil
            let cards = await container.vocabularyRepository.allCards()
            minutes = settings.reduceLearningPressure ? min(settings.dailyGoalMinutes, 10) : settings.dailyGoalMinutes
            loggedMinutes = progress.activity.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + max(0, $1.minutes) }
            if rebuilding { StudyPlanStore.clear() }
            var input = StudyPlanEngine.Input(minutes: minutes, level: level, mode: settings.studyMode, progress: progress, dueWords: due.count)
            weights = StudyPlanEngine.weights(input)
            if let saved = StudyPlanStore.today(minutes: minutes, level: level) {
                items = saved
            } else {
                input.checks = await StudyPlanEngine.checks(progress: progress, catalog: catalog)
                input.library = await StudyPlanEngine.library(progress: progress, cards: cards, level: level)
                input.lessons = (catalog.levels.first { $0.level == level }?.units.flatMap(\.lessons) ?? []).filter { progress.lessons[$0.id]?.completedAt == nil }.prefix(2).map {
                    StudyItem(id: $0.id, kind: .lesson, skill: .grammar, level: level.rawValue, title: $0.titleEn, titleAr: $0.titleAr, minutes: LessonDuration.minutes(for: $0))
                }
                items = StudyPlanEngine.plan(input)
                StudyPlanStore.save(items, minutes: minutes, level: level)
            }
            let reviewed = cards.filter { $0.lastReviewedAt.map(Calendar.current.isDateInToday) ?? false }.count
            done = Set(items.filter { StudyPlanEngine.isDone($0, progress: progress, dueWords: due.count, reviewedToday: reviewed) }.map(\.key))
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct DailyPlanView: View {
    @EnvironmentObject private var container: AppContainer
    @StateObject private var model = DailyPlanViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if model.isLoading {
                    ProgressView(L("جارٍ إعداد خطة اليوم"))
                } else if let plan = model.plan {
                    header(minutes: plan.targetMinutes, progress: plan.progress, logged: plan.completedMinutes)
                    ForEach(Array(plan.items.enumerated()), id: \.element.id) { index, item in planItem(item, number: index + 1) }
                    InfoCard(title: L("لماذا هذه الخطة؟"), systemImage: "info.circle.fill") {
                        Text(L("مسار IELTS يوزع 180 دقيقة على الأقل بين التأسيس والمهارات الأربع وتصحيح الأخطاء، ويزيد وقت أضعف مهارة دون إلغاء أي قسم."))
                    }
                } else if !model.items.isEmpty {
                    studyPlan
                } else if let error = model.errorMessage {
                    ContentUnavailableView(L("تعذر إعداد الخطة"), systemImage: "exclamationmark.triangle", description: Text(error))
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("DailyPlan")
        .navigationTitle(L("خطة اليوم"))
        .refreshable { await model.load(container: container) }
        .onAppear { Task { await model.load(container: container) } }
    }

    /// `left`: minutes of the steps not done yet. Practice outside the plan never counts as part of it.
    @ViewBuilder
    private func header(minutes: Int, progress: Double, logged: Int, left: Int? = nil) -> some View {
        Text(Lf("خطة اليوم • %@ دقيقة", "\(minutes)")).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
        AccessibleProgressView(title: L("ما أنجزته من الخطة"), value: progress)
        Group {
            if let left {
                Text(LfE("بقي من الخطة %@ دقيقة.", "%@ minutes of the plan are left.", "\(left)") + " " + LfE("مجموع تدريبك اليوم %@ دقيقة.", "You have practiced %@ minutes today.", "\(logged)"))
            } else {
                Text(Lf("سُجلت %@ دقيقة، والمتبقي %@ دقيقة.", "\(logged)", "\(max(0, minutes - logged))"))
            }
        }
        .font(.subheadline).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var studyPlan: some View {
        header(minutes: model.minutes, progress: Double(model.done.count) / Double(max(1, model.items.count)), logged: model.loggedMinutes,
               left: model.items.filter { !model.done.contains($0.key) }.reduce(0) { $0 + $1.minutes })
        if let next = model.items.first(where: { !model.done.contains($0.key) }) {
            NavigationLink { StudyItemScreen(item: next, lesson: model.lessonByID[next.id]) } label: {
                Label(LfE("تابع: %@", "Go on: %@", LE(next.titleAr, next.title)), systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("plan.next")
        } else {
            Label(LE("أنهيت خطة اليوم كلها.", "You finished the whole plan for today."), systemImage: "trophy.fill").font(.headline)
        }
        ForEach(Array(model.items.enumerated()), id: \.element.key) { index, item in
            NavigationLink { StudyItemScreen(item: item, lesson: model.lessonByID[item.id]) } label: { row(item, number: index + 1) }.buttonStyle(.plain)
        }
        InfoCard(title: L("لماذا هذه الخطة؟"), systemImage: "info.circle.fill") {
            Text(LE("يأخذ كل جانب من وقتك بقدر حاجتك إليه في نتائج آخر ثلاثة أسابيع، وما تدربت عليه أمس يأخذ أقل. وتُختار النصوص التي تعيد إليك كلماتك.", "Each skill gets time by how much your last three weeks show you need it, and what you did yesterday gets less. Texts that bring back your own words come first."))
            ForEach(StudyPlanEngine.skills.sorted { (model.weights[$0] ?? 0) > (model.weights[$1] ?? 0) }) { skill in
                let minutes = model.items.filter { $0.skill == skill }.reduce(0) { $0 + $1.minutes }
                if minutes > 0 { Text(LfE("%@: %@ دقيقة", "%@: %@ minutes", skill.titleAr, "\(minutes)")) }
            }
            Button(LE("ابنِ الخطة من جديد", "Build the plan again")) { Task { await model.load(container: container, rebuilding: true) } }.buttonStyle(.bordered)
            if container.settings.reduceLearningPressure {
                Text(L("أنت تستخدم الخطة المختصرة، لذلك يقل عدد الأنشطة المقترحة.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ item: StudyItem, number: Int) -> some View {
        let done = model.done.contains(item.key)
        return HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : item.kind.icon).foregroundStyle(done ? AppTheme.success : AppTheme.brand).frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(number). \(item.kind.title)").font(.caption.bold()).foregroundStyle(.secondary)
                Text(LE(item.titleAr, item.title)).font(.headline)
                Text(LfE("%@ دقيقة", "%@ minutes", "\(item.minutes)")).font(.caption).foregroundStyle(.secondary)
                if item.returning > 0 { Text(LfE("تلقى فيه %@ من كلمات مراجعتك", "Meets %@ of your review words", "\(item.returning)")).font(.caption) }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? LE("مكتملة", "Done") : LE("لم تكتمل", "Not done"))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func planItem(_ item: LearningPlanItem, number: Int) -> some View {
        let card = InfoCard(title: "\(number). \(item.kind.titleAr)", systemImage: item.kind.systemImage) {
            Text(L(item.titleAr)).font(.title3.bold())
            Text(L(item.subtitleAr)).foregroundStyle(.secondary)
            Label(Lf("%@ دقائق", "\(item.estimatedMinutes)"), systemImage: "clock")
        }

        switch item.kind {
        case .lesson:
            if let id = item.referenceID, let lesson = model.lessonByID[id] {
                NavigationLink { LessonPlayerView(lesson: lesson) } label: { card }
                    .buttonStyle(.plain)
            } else {
                card
            }
        case .review:
            if item.referenceID == "ielts:correction" {
                NavigationLink { MistakeNotebookView() } label: { card }.buttonStyle(.plain)
            } else {
                NavigationLink { ReviewView() } label: { card }.buttonStyle(.plain)
            }
        case .listening:
            if item.referenceID == "ielts:listening" {
                NavigationLink { IELTSObjectivePracticeView(section: .listening) } label: { card }.buttonStyle(.plain)
            } else {
                NavigationLink { ListeningLabView() } label: { card }.buttonStyle(.plain)
            }
        case .pronunciation:
            NavigationLink { PronunciationLabView() } label: { card }.buttonStyle(.plain)
        case .story:
            NavigationLink { StoryLibraryView() } label: { card }.buttonStyle(.plain)
        case .conversation:
            NavigationLink { ConversationStudioView() } label: { card }.buttonStyle(.plain)
        case .reading:
            if item.referenceID == "ielts:reading" {
                NavigationLink { IELTSObjectivePracticeView(section: .reading) } label: { card }.buttonStyle(.plain)
            } else {
                NavigationLink { ReadingComprehensionLabView() } label: { card }.buttonStyle(.plain)
            }
        case .writing:
            if item.referenceID == "ielts:writing" {
                NavigationLink { IELTSWritingPracticeView() } label: { card }.buttonStyle(.plain)
            } else {
                NavigationLink { WritingStudioView() } label: { card }.buttonStyle(.plain)
            }
        case .exam:
            if item.referenceID == "ielts:mock" {
                NavigationLink { MockExamHubView() } label: { card }.buttonStyle(.plain)
            } else if item.referenceID == "ielts:speaking" {
                NavigationLink { IELTSSpeakingSimulatorView() } label: { card }.buttonStyle(.plain)
            } else if item.referenceID?.hasPrefix("ielts:") == true {
                NavigationLink { IELTSBandSixView() } label: { card }.buttonStyle(.plain)
            } else {
                NavigationLink { AdvancedPreparationHubView() } label: { card }.buttonStyle(.plain)
            }
        }
    }
}

/// Opens the content a plan item points to.
struct StudyItemScreen: View {
    let item: StudyItem
    var lesson: Lesson?
    @EnvironmentObject private var container: AppContainer
    @State private var screen: AnyView?

    var body: some View {
        Group {
            if let screen { screen } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .task { if screen == nil { screen = await open() } }
    }

    private func open() async -> AnyView {
        let store = LibraryStore.shared
        switch item.kind {
        case .review: return AnyView(ReviewView())
        case .lesson: if let lesson { return AnyView(LessonPlayerView(lesson: lesson)) }
        case .check:
            if let rule = await store.grammar().first(where: { $0.id == item.id }) {
                return AnyView(LaterCheckView(id: rule.id, title: rule.title, titleAr: rule.titleAr, level: rule.level, domain: .grammar, tasks: rule.later))
            }
            if let set = await store.produceSets().first(where: { $0.id == item.id }) {
                return AnyView(LaterCheckView(id: set.id, title: set.title, titleAr: set.titleAr, level: set.level, domain: .writing, tasks: LaterCheckView.sample(set.produce, id: set.id)))
            }
        case .unitTest, .unitCheck:
            for level in (try? await container.courseRepository.catalog())?.levels ?? [] {
                if let unit = level.units.first(where: { $0.id == item.id }) { return AnyView(UnitTestView(unit: unit, level: level.level)) }
            }
        case .foundation: if let x = await store.foundation().first(where: { $0.id == item.id }) { return AnyView(FoundationLessonView(lesson: x)) }
        case .grammar: if let x = await store.grammar().first(where: { $0.id == item.id }) { return AnyView(GrammarLessonView(lesson: x)) }
        case .contrast: if let x = await store.contrast().first(where: { $0.id == item.id }) { return AnyView(ContrastLessonView(lesson: x)) }
        case .produce: if let x = await store.produceSets().first(where: { $0.id == item.id }) { return AnyView(ProduceSetView(set: x)) }
        case .writing: if let x = await store.writing().first(where: { $0.id == item.id }) { return AnyView(WritingLessonView(lesson: x)) }
        case .article: if let x = await store.articles().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x.piece, domain: .reading)) }
        case .situation: if let x = await store.situations().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x, hearFirst: true)) }
        case .episode: if let x = await store.podcasts().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x)) }
        case .part:
            for series in await store.seasons() + store.books() {
                if let index = series.parts.firstIndex(where: { $0.id == item.id }) {
                    return AnyView(PieceView(piece: series.parts[index], following: Array(series.parts.dropFirst(index + 1))))
                }
            }
        case .career: if let x = await store.careers().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x, domain: .speaking)) }
        case .mission: if let x = await store.missions().first(where: { $0.id == item.id }) { return AnyView(MissionView(mission: x)) }
        case .drill: if let x = await store.drills().first(where: { $0.id == item.id }) { return AnyView(SoundDrillView(drill: x)) }
        case .talk: return AnyView(OneMinuteTalkView())
        case .words: if let x = await store.wordSets().first(where: { $0.id == item.id }) { return AnyView(ExtraWordSetView(words: x.words)) }
        case .phrases: if let x = await store.phrases().first(where: { $0.id == item.id }) { return AnyView(PhraseSetView(phrases: x)) }
        }
        return AnyView(ContentUnavailableView(LE("لم نجد هذا النشاط", "This activity wasn't found"), systemImage: "questionmark.circle",
                                              description: Text(LE("ارجع وابنِ الخطة من جديد.", "Go back and build the plan again."))))
    }
}

extension StudyItem.Kind {
    var title: String {
        switch self {
        case .review: return LE("مراجعة الكلمات", "Word review")
        case .check, .unitCheck: return LE("اختبار التثبيت", "Second check")
        case .unitTest: return LE("اختبار إتقان الوحدة", "Unit mastery test")
        case .lesson: return LE("درس جديد", "New lesson")
        case .foundation: return LE("الحروف والأصوات", "Letters and sounds")
        case .grammar: return LE("قواعد", "Grammar")
        case .contrast: return LE("بين العربية والإنجليزية", "Arabic and English")
        case .produce: return LE("اكتب الجملة بنفسك", "Write the sentence yourself")
        case .writing: return LE("درس كتابة", "Writing lesson")
        case .article: return LE("قراءة", "Reading")
        case .situation: return LE("موقف واقعي", "Real-life listening")
        case .episode: return LE("حلقة استماع", "Podcast episode")
        case .part: return LE("كتاب أو مسلسل", "Book or series")
        case .career: return LE("موقف من العمل", "Work situation")
        case .mission: return LE("مهمة تكلّم", "Speaking mission")
        case .drill: return LE("نطق داخل الجمل", "Sounds in sentences")
        case .talk: return LE("طلاقة", "Fluency")
        case .words: return LE("كلمات جديدة", "New words")
        case .phrases: return LE("تعابير", "Expressions")
        }
    }

    var icon: String {
        switch self {
        case .review: return "rectangle.stack.fill"
        case .check, .unitCheck, .unitTest: return "seal"
        case .lesson: return "play.circle.fill"
        case .foundation: return "textformat.abc"
        case .grammar: return "textformat"
        case .contrast: return "arrow.left.arrow.right"
        case .produce: return "square.and.pencil"
        case .writing: return "pencil.line"
        case .article: return "doc.richtext"
        case .situation: return "ear.and.waveform"
        case .episode: return "headphones"
        case .part: return "book.fill"
        case .career: return "briefcase.fill"
        case .mission: return "person.wave.2.fill"
        case .drill: return "waveform.and.mic"
        case .talk: return "speedometer"
        case .words: return "text.book.closed.fill"
        case .phrases: return "quote.bubble.fill"
        }
    }
}
