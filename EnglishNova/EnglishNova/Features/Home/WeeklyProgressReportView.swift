import SwiftUI

@MainActor
final class WeeklyProgressReportViewModel: ObservableObject {
    @Published var report: WeeklyLearningReport?
    /// Rules, sentence sets and units that passed their second check this week.
    @Published var kept = 0
    @Published var isLoading = true

    func load(container: AppContainer) async {
        isLoading = true
        async let progressTask = container.progressRepository.snapshot()
        async let dueTask = container.vocabularyRepository.dueCards(on: .now)
        let progress = await progressTask
        let dueCards = await dueTask
        report = AdvancedAnalyticsEngine.weeklyReport(
            progress: progress,
            dueReviewCount: dueCards.count
        )
        if let report { kept = CourseProgress.kept(progress.practiceSessions, from: report.startDate, to: report.endDate.addingTimeInterval(86_400)) }
        isLoading = false
    }
}

struct WeeklyProgressReportView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model = WeeklyProgressReportViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if model.isLoading {
                    ProgressView(L("جارٍ إعداد التقرير"))
                } else if let report = model.report {
                    Text(L("تقرير الأسبوع")).font(.largeTitle.bold())
                    Text(dateRange(report))
                        .foregroundStyle(.secondary)

                    InfoCard(title: L("الاستمرارية"), systemImage: "calendar.badge.checkmark") {
                        AccessibleProgressView(
                            title: LfE("%@ من %@ أيام اخترتها", "%@ of the %@ days you chose", "\(report.activeDays)", "\(planned)"),
                            value: min(1, Double(report.activeDays) / Double(max(1, planned)))
                        )
                        Text(localizedNarrative(report))
                    }

                    InfoCard(title: L("ملخص الأسبوع"), systemImage: "chart.bar.fill") {
                        LabeledContent(L("وقت التعلّم"), value: Lf("%@ دقيقة", "\(report.totalMinutes)"))
                        LabeledContent(L("الدروس المكتملة"), value: "\(report.completedLessons)")
                        LabeledContent(L("جلسات التدريب"), value: "\(report.practiceSessions)")
                        LabeledContent(LE("ثبت بعد أيام من تعلّمه", "Stayed, days after you learned it"), value: "\(model.kept)")
                        LabeledContent(L("متوسط نتائج التدريب"), value: "\(Int(report.averagePracticeScore * 100))%")
                        LabeledContent(L("مراجعات مستحقة"), value: "\(report.dueReviewCount)")
                    }

                    if let strongest = report.strongestDomain {
                        InfoCard(title: L("أقوى مجال هذا الأسبوع"), systemImage: "crown.fill") {
                            Label(strongest.titleAr, systemImage: strongest.systemImage)
                                .font(.title2.bold())
                        }
                    }
                    InfoCard(title: LE("أسبوعك القادم", "Your next week"), systemImage: "calendar") {
                        ForEach(nextWeek(report), id: \.self) { Text($0) }
                    }

                    ShareLink(item: localizedShareText(report)) {
                        Label(L("مشاركة التقرير كنص"), systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Text(L("يُنشأ هذا التقرير من بيانات التعلّم الموجودة في التطبيق. لا تؤدي مشاهدة التقرير وحدها إلى إرسال بيانات جديدة."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle(L("التقرير الأسبوعي"))
        .task { await model.load(container: container) }
        .refreshable { await model.load(container: container) }
    }

    private func dateRange(_ report: WeeklyLearningReport) -> String {
        let start = report.startDate.formatted(date: .abbreviated, time: .omitted)
        let end = report.endDate.formatted(date: .abbreviated, time: .omitted)
        return LfE("من %@ إلى %@", "From %@ to %@", start, end)
    }

    private var planned: Int { settings.week.days.union(settings.week.review.map { [$0] } ?? []).count }

    private func localizedNarrative(_ report: WeeklyLearningReport) -> String {
        if report.activeDays >= planned { return LE("درست كل الأيام التي اخترتها. أحسنت.", "You studied on every day you chose. Well done.") }
        if report.activeDays * 2 >= planned { return LE("قريب من أسبوعك الذي اخترته. ما فاتك لا يتراكم.", "Close to the week you chose. What you missed doesn't pile up.") }
        return LE("كان أسبوعًا خفيفًا. ما فاتك لا يتراكم، ويمكنك اختيار أيام أقل من الإعدادات.", "It was a light week. What you missed doesn't pile up, and you can choose fewer days in Settings.")
    }

    /// Only what the plan does by itself, and what the coach said. No second list of homework.
    private func nextWeek(_ report: WeeklyLearningReport) -> [String] {
        var lines = [LE("أيامك القادمة تُبنى على هذه النتائج، ولا تحتاج إلى خطة أخرى.", "Your next days are built on these results. You don't need another plan.")]
        if let focus = report.focusDomain { lines.append(LfE("%@ يأخذ وقتًا أكثر، لأنه أضعف ما ظهر هذا الأسبوع.", "%@ gets more time, because it was the weakest this week.", focus.titleAr)) }
        if let next = CoachGuideStore.shared.current?.week?.next, !next.isEmpty { lines.append(next) }
        return lines
    }

    private func localizedShareText(_ report: WeeklyLearningReport) -> String {
        let lines = [
            LE("تقرير EnglishNova الأسبوعي", "EnglishNova Weekly Report"),
            dateRange(report),
            LfE("الأيام النشطة: %@", "Active days: %@", "\(report.activeDays)"),
            LfE("وقت التعلّم: %@ دقيقة", "Learning time: %@ min", "\(report.totalMinutes)"),
            LfE("الدروس المكتملة: %@", "Completed lessons: %@", "\(report.completedLessons)"),
            LfE("جلسات المهارات: %@", "Practice sessions: %@", "\(report.practiceSessions)"),
            LfE("ثبت بعد أيام من تعلّمه: %@", "Stayed, days after learning: %@", "\(model.kept)"),
            LfE("متوسط جلسات المهارات: %@٪", "Average practice score: %@%", "\(Int(report.averagePracticeScore * 100))"),
            localizedNarrative(report),
        ] + nextWeek(report)
        return lines.joined(separator: "\n")
    }
}
