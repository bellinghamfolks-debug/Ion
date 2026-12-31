import SwiftUI

/// Progress monitoring written by the learner's AI coach from their real data.
struct CoachAnalysisView: View {
    @EnvironmentObject private var sync: ProgressSyncService
    @State private var analysis: CoachAnalysis?
    @State private var problem: String?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("مدرّبك الشخصي", "Your personal coach")).font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(LE("تحليل يكتبه مدرّبك من بيانات تعلّمك الحقيقية، مرة في الأسبوع أو حين تطلبه.",
                        "An analysis your coach writes from your real learning data, once a week or when you ask."))
                    .foregroundStyle(.secondary)

                if loading {
                    ProgressView(LE("مدرّبك يحلّل تقدّمك…", "Your coach is analysing your progress…"))
                        .frame(maxWidth: .infinity)
                } else if let analysis {
                    content(analysis)
                } else if let problem {
                    InfoCard(title: LE("تعذّر التحليل الآن", "No analysis right now"), systemImage: "exclamationmark.circle") {
                        Text(problem)
                        Button(LE("حاول مرة أخرى", "Try again")) { Task { await load(refresh: false) } }
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Coach")
        .navigationTitle(LE("مدرّبك الشخصي", "Your coach"))
        .task { await load(refresh: false) }
        .refreshable { await load(refresh: true) }
    }

    @ViewBuilder
    private func content(_ a: CoachAnalysis) -> some View {
        InfoCard(title: LE("أين أنت الآن", "Where you are now"), systemImage: "location.fill") {
            if !a.level.isEmpty { Text(a.level).font(.title3.bold()) }
            Text(a.summary)
        }
        if !a.skills.isEmpty {
            InfoCard(title: LE("مهاراتك", "Your skills"), systemImage: "chart.bar.fill", tint: AppTheme.accentTeal) {
                ForEach(a.skills) { skill in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(skill.title).font(.headline)
                        if !skill.status.isEmpty { Text(skill.status) }
                        if !skill.trend.isEmpty { Label(skill.trend, systemImage: "arrow.up.right").foregroundStyle(.secondary) }
                        if !skill.advice.isEmpty { Label(skill.advice, systemImage: "lightbulb.fill") }
                    }
                    .accessibilityElement(children: .combine)
                    .padding(.vertical, 4)
                }
            }
        }
        if !a.strengths.isEmpty {
            InfoCard(title: LE("نقاط قوتك", "Your strengths"), systemImage: "star.fill", tint: AppTheme.success) {
                ForEach(a.strengths, id: \.self) { Text("• \($0)") }
            }
        }
        if !a.stuck.isEmpty {
            InfoCard(title: LE("أين تتعثّر ولماذا", "Where you get stuck, and why"), systemImage: "exclamationmark.triangle.fill",
                     tint: AppTheme.warning) {
                ForEach(a.stuck, id: \.self) { Text("• \($0)") }
            }
        }
        if !a.plan.isEmpty {
            InfoCard(title: LE("خطتك للأيام السبعة القادمة", "Your plan for the next 7 days"), systemImage: "calendar") {
                ForEach(a.plan) { day in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(day.day): \(day.focus)").font(.headline)
                        Text(day.activity)
                    }
                    .accessibilityElement(children: .combine)
                    .padding(.vertical, 2)
                }
            }
        }
        if !a.weeklyReport.isEmpty {
            InfoCard(title: LE("تقرير الأسبوع", "This week's report"), systemImage: "doc.text.fill") { Text(a.weeklyReport) }
        }
        if !a.motivation.isEmpty {
            Text(a.motivation).font(.title3.weight(.semibold)).foregroundStyle(AppTheme.brand)
        }
        Button {
            Task { await load(refresh: true) }
        } label: {
            Label(LE("اطلب تحليلًا جديدًا", "Ask for a fresh analysis"), systemImage: "arrow.clockwise")
                .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
        }
        .buttonStyle(.bordered)
    }

    private func load(refresh: Bool) async {
        loading = true
        problem = nil
        _ = await sync.push(showFeedback: false)
        let result = await CoachService.shared.analysis(refresh: refresh)
        loading = false
        switch result {
        case .success(let value): analysis = value
        case .failure(let error): problem = CoachService.message(for: error)
        }
    }
}
