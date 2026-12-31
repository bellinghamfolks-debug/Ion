import SwiftUI

/// The "Practice" tab: eight doors. Today's plan chooses for the learner; here the learner chooses.
@MainActor
struct PracticeView: View {
    @State private var searchText = ""
    @AppStorage(FirstWeek.allKey) private var showsAll = false

    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var doors: [PracticeDoor] {
        let all = PracticeCatalog.doors()
        guard !showsAll, let open = FirstWeek.doors() else { return all }
        return open.compactMap { id in all.first { $0.id == id } }
    }

    var body: some View {
        List {
            if query.isEmpty {
                Section {
                    ForEach(doors) { door in
                        NavigationLink { DoorView(door: door) } label: { PracticeRow(title: door.title, detail: door.detail, icon: door.icon, tint: door.tint) }
                            .accessibilityIdentifier("door.\(door.id.rawValue)")
                    }
                } footer: {
                    if doors.count < PracticeDoor.ID.allCases.count {
                        Text(LE("في أسبوعك الأول نفتح لك بابًا جديدًا كل يوم.", "In your first week we open a new door every day."))
                    }
                }
                if doors.count < PracticeDoor.ID.allCases.count {
                    Button(LE("أظهر كل شيء", "Show everything")) { showsAll = true }.frame(minHeight: 44).accessibilityIdentifier("practice.all")
                }
            } else {
                NavigationLink { CourseSearchView(initialQuery: searchText) } label: {
                    Label(LfE("ابحث عن «%@» داخل الدروس والمقالات والكلمات", "Search inside lessons, articles and words for “%@”", searchText), systemImage: "magnifyingglass").frame(minHeight: 44)
                }
                .accessibilityIdentifier("practice.searchAll")
                ForEach(found) { option in OptionLink(option: option, tint: AppTheme.brand) }
            }
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: LE("ابحث عن تدريب", "Search practice"))
        .diagnosticsScreen("Practice")
        .navigationTitle(LE("تدرّب", "Practice"))
    }

    /// Search always covers everything, whatever the first week shows.
    private var found: [PracticeOption] {
        PracticeCatalog.doors().flatMap(\.options).flatMap(\.all).filter { $0.title.localizedCaseInsensitiveContains(query) || $0.detail.localizedCaseInsensitiveContains(query) }
    }
}

/// Behind a door: the best thing to do now, then at most six choices.
struct DoorView: View {
    let door: PracticeDoor
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var account: AccountService
    @EnvironmentObject private var network: NetworkMonitor
    @ObservedObject private var store = DayPlanStore.shared
    @State private var step: DayStep?
    @State private var quota: AIQuota?

    /// Doors where a screen, not a piece of content, is the best first choice.
    private var first: (option: PracticeOption, reason: String)? {
        switch door.id {
        case .talk where account.isAuthenticated && network.isConnected:
            return door.options.first.map { ($0, LE("الكلام الحقيقي أسرع طريق إلى الطلاقة.", "Real talk is the quickest way to fluency.")) }
        case .tests:
            let due = ProgressMeasure.isDue(store.progress), tested = ProgressMeasure.daysSinceLast(store.progress) != nil
            if due || !tested || store.isReadyForNextLevel {
                return door.options.first { $0.id == "placement" }.map { ($0, tested ? LE("حان وقت قياس تقدمك.", "It is time to measure your progress.") : LE("لم تختبر مستواك بعد.", "You haven't tested your level yet.")) }
            }
            return door.options.first { $0.id == "mock" }.map { ($0, LE("تجربة بتوقيت الاختبار الحقيقي.", "A try at real test speed.")) }
        case .games: return door.options.first.map { ($0, LE("تحدّي اليوم لا يأخذ أكثر من دقائق.", "Today's challenge takes only a few minutes.")) }
        default: return nil
        }
    }

    var body: some View {
        List {
            Section(LE("الأنسب لك الآن", "Best for you now")) {
                if let first {
                    NavigationLink { first.option.screen() } label: { PracticeRow(title: first.option.title, detail: first.reason, icon: first.option.icon, tint: door.tint) }
                        .accessibilityIdentifier("door.best")
                } else if let step {
                    NavigationLink { StudyItemScreen(item: step.item) } label: {
                        PracticeRow(title: LE(step.item.titleAr, step.item.title), detail: "\(step.item.kind.title). \(LE(ArabicCount.minutes(step.item.minutes), "\(step.item.minutes) minutes")). \(step.reason.text)", icon: step.item.kind.icon, tint: door.tint)
                    }
                    .accessibilityIdentifier("door.best")
                } else {
                    ProgressView()
                }
            }
            Section {
                ForEach(door.options) { OptionLink(option: $0, tint: door.tint) }
            } footer: {
                if door.id == .talk, let quota {
                    Text(LfE("رصيد المساعد الذكي اليوم: %@ من %@. يتجدد عند منتصف الليل بتوقيت الرياض، والدروس والمراجعة لا تستهلكه.",
                             "Today's AI allowance: %@ of %@ left. It renews at midnight Riyadh time, and lessons and review don't use it.", "\(quota.remainingUnits)", "\(quota.dailyUnits)"))
                }
            }
        }
        .diagnosticsScreen("Door-\(door.id.rawValue)")
        .navigationTitle(door.title)
        .onAppear { Task { if first == nil { step = await store.suggestion(container, kinds: door.kinds, among: Set(door.options.flatMap(\.all).map(\.id))) } } }
        .task(id: account.isAuthenticated) {
            guard door.id == .talk else { return }
            quota = account.isAuthenticated ? try? await AIStudioService().quota() : nil
        }
    }
}

/// Several short things of the same kind.
struct PracticeGroupView: View {
    let title: String
    let options: [PracticeOption]

    var body: some View {
        List(options) { OptionLink(option: $0, tint: AppTheme.brand) }
            .navigationTitle(title)
            .diagnosticsScreen("PracticeGroup")
    }
}

struct OptionLink: View {
    let option: PracticeOption
    let tint: Color

    var body: some View {
        NavigationLink { option.screen() } label: { PracticeRow(title: option.title, detail: option.detail, icon: option.icon, tint: tint) }
            .accessibilityIdentifier("practice.\(option.id)")
    }
}

struct PracticeRow: View {
    let title: String
    let detail: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
