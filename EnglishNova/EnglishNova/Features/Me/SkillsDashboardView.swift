import SwiftUI

/// Six-skill dashboard with an approximate CEFR estimate.
struct SkillsDashboardView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var scores: [SkillScore] = []
    @State private var estimate: CEFREstimate?
    @State private var courses: [CourseProgress] = []
    @State private var isLoading = true
    @State private var proven: ProvenLevel?
    @State private var levels: [AdvancedSkillDomain: CEFRLevel] = [:]
    private var courseLevel: String { session.selectedLevel == .a0 ? "A1" : session.selectedLevel.rawValue }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.cardSpacing) {
                if isLoading {
                    ProgressView(LE("جارٍ حساب مهاراتك", "Calculating your skills"))
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    if let estimate { estimateCard(estimate) }
                    provenCard
                    skillsCard
                    if let focus = SkillsDashboardEngine.focus(scores) { focusCard(focus) }
                    coursesCard
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle(LE("مهاراتي ومستواي", "My skills and level"))
        .task { await load() }
        .refreshable { await load() }
    }

    private func estimateCard(_ estimate: CEFREstimate) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LE("مستواك التقريبي", "Your estimated level"))
                .font(.headline)
                .foregroundStyle(.white.opacity(0.9))
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(estimate.level.rawValue)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(estimate.level.titleAr)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            ProgressView(value: estimate.progressInLevel)
                .tint(.white)
                .accessibilityHidden(true)
            Text(confidenceText(estimate.confidence))
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.9))
            Text(LE("تقدير تقريبي من دروسك وتدريبك واختبار تحديد المستوى، وليس شهادة رسمية.",
                    "An estimate from your lessons, practice and placement test, not an official certificate."))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.heroGradient, in: RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LfE("مستواك التقريبي %@، %@. التقدّم نحو المستوى التالي %@ بالمئة. %@",
                                "Estimated level %@, %@. %@ percent toward the next level. %@",
                                estimate.level.rawValue, estimate.level.titleAr,
                                "\(Int((estimate.progressInLevel * 100).rounded()))", confidenceText(estimate.confidence)))
    }

    /// What is studied and what is proved are said apart.
    private var provenCard: some View {
        InfoCard(title: LE("ما تدرسه، وما أثبتّه", "What you study, and what you have proved"), systemImage: "checkmark.seal.fill", tint: AppTheme.accentTeal) {
            Text(LfE("تدرس الآن: %@", "You study now: %@", session.selectedLevel.rawValue)).font(.headline)
            if let proven {
                Text(LfE("أثبتّه في اختبار %@: %@", "Proved in the test of %@: %@", proven.date.formatted(date: .abbreviated, time: .omitted), proven.level.rawValue)).font(.headline)
                ForEach(AdvancedSkillDomain.allCases) { skill in
                    Text(LfE("%@: %@", "%@: %@", skill.titleAr, proven.skills[skill]?.rawValue ?? LE("لم تُختبر بعد", "not tested yet")))
                }
                if proven.skills[.speaking] == nil || proven.skills[.writing] == nil {
                    Text(LE("لإثبات التحدث والكتابة أضف قسميهما في اختبار المستوى القادم.", "To prove speaking and writing, add their parts to your next level test.")).font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(LE("لم تُختبر بعد. يدخل اختبار المستوى في أيامك في وقته.", "Not tested yet. The level test joins your days when it is time."))
            }
            ForEach(AdvancedSkillDomain.allCases.filter { levels[$0] != nil }) { skill in
                Text(LfE("تدريبك في %@ من مستوى %@ الآن، لأن نتائجك فيها تختلف عن بقية المهارات.", "Your practice in %@ is at level %@ now, because your results there differ from your other skills.", skill.titleAr, levels[skill]?.rawValue ?? ""))
                    .font(.footnote)
            }
        }
    }

    private var skillsCard: some View {
        InfoCard(title: LE("المهارات الست", "The six skills"), systemImage: "hexagon.fill", tint: AppTheme.brand) {
            ForEach(scores) { score in
                HStack(spacing: 12) {
                    Image(systemName: score.skill.systemImage)
                        .foregroundStyle(AppTheme.brand)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(score.skill.title).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(score.value.map { "\(Int(($0 * 100).rounded()))%" } ?? LE("بيانات قليلة", "Not enough data"))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: score.value ?? 0)
                            .tint(tint(for: score.value))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(score.value.map {
                    LfE("%@: %@ بالمئة", "%@: %@ percent", score.skill.title, "\(Int(($0 * 100).rounded()))")
                } ?? LfE("%@: لا توجد بيانات كافية بعد", "%@: not enough data yet", score.skill.title))
            }
            Text(LE("تُحسب من إجاباتك في الدروس وجلسات التدريب. تظهر النسبة بعد خمس محاولات على الأقل.",
                    "Calculated from your lesson answers and practice sessions. A percentage appears after at least five attempts."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func focusCard(_ skill: DashboardSkill) -> some View {
        NavigationLink { destination(for: skill) } label: {
            InfoCard(title: LE("تأخذ وقتًا أكثر الآن", "Getting more time now"), systemImage: "scope", tint: AppTheme.streak) {
                Text(LfE("%@: أيامك تعطيها وقتًا أكثر حتى تتحسن", "%@: your days give it more time until it improves", skill.title))
                    .font(.title3.bold())
                Text(LE("تدرّب عليها الآن أيضًا", "Practise it now as well"))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.brand)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func destination(for skill: DashboardSkill) -> some View {
        switch skill {
        case .vocabulary: ReviewView()
        case .grammar: GrammarCourseView()
        case .reading: ArticlesView()
        case .listening: SituationsView()
        case .speaking: MissionsView()
        case .writing: WritingCourseView()
        }
    }

    /// The courses at the learner's level. Rules and sentence sets count only after their second check.
    private var coursesCard: some View {
        InfoCard(title: LfE("دوراتك في المستوى %@", "Your courses at level %@", courseLevel), systemImage: "square.stack.3d.up.fill", tint: AppTheme.accentTeal) {
            ForEach(courses) { course in
                NavigationLink { course.kind.course } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(course.kind.courseTitle).font(.subheadline.weight(.semibold))
                        ProgressView(value: course.share).tint(AppTheme.accentTeal).accessibilityHidden(true)
                        Text(course.summary).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func confidenceText(_ confidence: CEFREstimate.Confidence) -> String {
        switch confidence {
        case .low: return LE("دقة التقدير: منخفضة — أكمل دروسًا أكثر أو اختبار تحديد المستوى", "Confidence: low — complete more lessons or the placement test")
        case .medium: return LE("دقة التقدير: متوسطة", "Confidence: medium")
        case .high: return LE("دقة التقدير: جيدة", "Confidence: good")
        }
    }

    private func tint(for value: Double?) -> Color {
        guard let value else { return .secondary }
        if value >= 0.8 { return AppTheme.success }
        if value >= 0.6 { return AppTheme.accentTeal }
        return AppTheme.streak
    }

    private func load() async {
        let catalog = try? await container.courseRepository.catalog()
        let progress = await container.progressRepository.snapshot()
        scores = SkillsDashboardEngine.scores(progress: progress)
        estimate = SkillsDashboardEngine.estimate(catalog: catalog, progress: progress, selectedLevel: session.selectedLevel)
        courses = await CourseProgress.all(level: courseLevel, states: progress.knowledgeStates)
        proven = ProvenLevel.of(progress)
        levels = SkillLevels.map(progress, level: session.selectedLevel)
        isLoading = false
    }
}

extension CourseProgress {
    var summary: String {
        guard Self.checked.contains(kind) else { return LfE("أنهيت %@ من %@", "%@ of %@ finished", "\(done)", "\(total)") }
        let mastered = LfE("أتقنت %@ من %@", "%@ of %@ mastered", "\(done)", "\(total)")
        return waiting == 0 ? mastered : mastered + LfE("، و%@ في انتظار اختبار التثبيت", ", %@ waiting for a second check", "\(waiting)")
    }
}

extension StudyItem.Kind {
    /// The whole course, as it is named in the Practice tab.
    var courseTitle: String {
        switch self {
        case .grammar: return LE("القواعد خطوة خطوة", "Grammar step by step")
        case .produce: return LE("اكتب الجملة بنفسك", "Write the sentence yourself")
        case .writing: return LE("تعلّم الكتابة", "Learn to write")
        case .article: return LE("مقالات بمستواك", "Articles at your level")
        case .situation: return LE("مواقف واقعية للاستماع", "Real-life listening")
        case .mission: return LE("مهمات تكلّم", "Speaking missions")
        case .drill: return LE("الأصوات الصعبة داخل الجمل", "Hard sounds in sentences")
        default: return title
        }
    }

    @MainActor @ViewBuilder
    var course: some View {
        switch self {
        case .grammar: GrammarCourseView()
        case .produce: ProduceSetsView()
        case .writing: WritingCourseView()
        case .article: ArticlesView()
        case .situation: SituationsView()
        case .mission: MissionsView()
        case .drill: SoundDrillsView()
        default: PracticeView()
        }
    }
}
