import SwiftUI

@MainActor
final class CourseSearchViewModel: ObservableObject {
    @Published var query = ""
    @Published var lessons: [Lesson] = []
    @Published var isLoading = true
    @Published private(set) var filtered: [Lesson] = []
    @Published private(set) var groups: [LibrarySearch.Group] = []
    /// The query the results belong to.
    @Published private(set) var searched = ""
    private var texts: [String] = []

    /// The path's lessons, then everything else in the app.
    func search() async {
        let asked = LibrarySearch.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { (filtered, groups, searched) = (lessons, [], ""); return }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        let found = await LibraryStore.shared.search(asked)
        // An older search must not replace the results of what was typed since.
        guard !Task.isCancelled, asked == LibrarySearch.fold(query).trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        filtered = zip(lessons, texts).filter { $0.1.contains(asked) }.map(\.0)
        groups = found
        searched = asked
    }

    func load(repository: CourseRepositoryProtocol) async {
        isLoading = true
        if let catalog = try? await repository.catalog() {
            lessons = catalog.levels.flatMap(\.units).flatMap(\.lessons)
            texts = lessons.map { lesson in
                LibrarySearch.fold(([lesson.titleAr, lesson.titleEn, lesson.objectiveAr] + lesson.vocabulary.flatMap { [$0.english, $0.arabic] }).joined(separator: "\n"))
            }
        }
        isLoading = false
        await search()
    }
}

struct CourseSearchView: View {
    @EnvironmentObject private var container: AppContainer
    @StateObject private var model = CourseSearchViewModel()
    /// Carried over from another search box.
    var initialQuery = ""

    var body: some View {
        List {
            if model.isLoading {
                ProgressView(L("جارٍ تجهيز البحث"))
            }
            if !model.isLoading, !model.searched.isEmpty, model.filtered.isEmpty, model.groups.isEmpty {
                ContentUnavailableView.search(text: model.query)
            }
            ForEach(model.groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        NavigationLink { StudyItemScreen(item: entry.item) } label: {
                            LibraryRow(title: entry.item.title, detail: [entry.item.titleAr, entry.item.level].filter { !$0.isEmpty }.joined(separator: " • "), icon: group.kind.icon)
                        }
                    }
                } header: {
                    Text(group.total > group.entries.count ? LfE("%@: أقرب %@ من %@", "%@: the closest %@ of %@", group.kind.title, "\(group.entries.count)", "\(group.total)") : group.kind.title)
                }
            }
            if !model.filtered.isEmpty {
                Section(LE("دروس المسار", "Path lessons")) {
                    ForEach(model.filtered) { lesson in
                        NavigationLink { LessonPlayerView(lesson: lesson) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L(lesson.titleAr)).font(.headline)
                                SpokenEnglish(lesson.titleEn)
                                    .foregroundStyle(.secondary)
                                    .environment(\.layoutDirection, .leftToRight)
                                Text(L(lesson.objectiveAr))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: LE("درس، قاعدة، موقف، أو كلمة", "A lesson, rule, situation or word"))
        .diagnosticsScreen("Search")
        .navigationTitle(LE("البحث في كل المحتوى", "Search everything"))
        .task {
            guard model.lessons.isEmpty else { return }
            if model.query.isEmpty { model.query = initialQuery }
            await model.load(repository: container.courseRepository)
        }
        .task(id: model.query) { if !model.isLoading { await model.search() } }
    }
}
