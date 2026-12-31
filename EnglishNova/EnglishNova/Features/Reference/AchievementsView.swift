import SwiftUI

struct AchievementsView: View {
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var container: AppContainer
    @State private var done: [StudyItem.Kind: Int] = [:]

    var body: some View {
        List {
            Section(LE("إنجازات الدورات", "Course badges")) {
                ForEach(CourseBadge.all) { badge in
                    let count = done[badge.kind] ?? 0
                    row(title: badge.title, detail: badge.detail, icon: badge.icon, unlocked: count >= badge.goal,
                        left: LfE("وصلت إلى %@ من %@", "%@ of %@ so far", "\(min(count, badge.goal))", "\(badge.goal)"))
                }
            }
            Section(LE("إنجازات النقاط", "Point badges")) {
                ForEach(ReferenceLibrary.achievements) { achievement in
                    row(title: L(achievement.titleAr), detail: L(achievement.descriptionAr), icon: achievement.systemImage, unlocked: session.points >= achievement.requiredPoints,
                        left: Lf("متبقي %@ نقطة", "\(max(0, achievement.requiredPoints - session.points))"))
                }
            }
        }
        .diagnosticsScreen("Achievements")
        .navigationTitle(L("الإنجازات"))
        .task {
            let states = await container.progressRepository.snapshot().knowledgeStates
            done = Dictionary(uniqueKeysWithValues: await CourseProgress.all(level: nil, states: states).map { ($0.kind, $0.done) })
        }
    }

    private func row(title: String, detail: String, icon: String, unlocked: Bool, left: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: unlocked ? icon : "lock.fill")
                .font(.title2)
                .frame(width: 42, height: 42)
                .background(.thinMaterial, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
                if !unlocked { Text(left).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if unlocked { Image(systemName: "checkmark.seal.fill").foregroundStyle(.tint) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(unlocked ? L("مفتوح") : L("مغلق"))
    }
}
