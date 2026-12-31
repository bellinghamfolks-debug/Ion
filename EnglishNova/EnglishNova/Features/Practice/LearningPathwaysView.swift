import SwiftUI

/// Why the learner studies. It changes what the days are made of; the lessons and the level stay the same.
struct LearningPathwaysView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        List {
            Section {
                ForEach(LearningPathwayID.allCases) { goal in
                    let selected = settings.selectedLearningPathway == goal
                    Button { choose(goal) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: goal.systemImage).foregroundStyle(AppTheme.brand).frame(width: 32).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(goal.titleAr).font(.headline)
                                Text(GoalFocus.summary(goal)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if selected { Image(systemName: "checkmark").foregroundStyle(AppTheme.brand).accessibilityHidden(true) }
                        }
                        .frame(minHeight: 60)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("goal.\(goal.rawValue)")
                }
            } footer: {
                Text(LE("يتغير يومك من اختيارك التالي، وما أنجزته يبقى. ودروس مستواك لا تتغير بتغير الهدف.", "Your days change from here on, and what you finished stays. The lessons of your level don't change with the goal."))
            }
            if settings.selectedLearningPathway == .academicIELTS {
                NavigationLink(LE("الوصول إلى 6.0 في IELTS", "Reach 6.0 in IELTS")) { IELTSBandSixView() }
            }
        }
        .diagnosticsScreen("Goal")
        .navigationTitle(LE("هدفك من التعلّم", "Your reason for learning"))
    }

    private func choose(_ goal: LearningPathwayID) {
        guard settings.selectedLearningPathway != goal else { return }
        settings.selectLearningPathway(goal)
        if goal != .academicIELTS { settings.studyMode = suggestedMode(for: goal) }
        AccessibilityNotification.Announcement(LfE("هدفك الآن: %@", "Your goal is now: %@", goal.titleAr)).post()
    }

    private func suggestedMode(for pathway: LearningPathwayID) -> StudyMode {
        switch pathway {
        case .foundations: return .balanced
        case .dailyFluency: return .conversation
        case .academicIELTS, .stepMastery: return .exam
        case .careerEnglish, .legalGovernance: return .career
        }
    }
}
