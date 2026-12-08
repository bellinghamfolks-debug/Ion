import SwiftUI

private enum LibrarySort: String, CaseIterable, Identifiable {
    case newest
    case oldest
    case name
    case size

    var id: String { rawValue }

    @MainActor
    func title(_ l10n: L10n) -> String {
        switch self {
        case .newest: return l10n.t("الأحدث أولًا", "Newest first")
        case .oldest: return l10n.t("الأقدم أولًا", "Oldest first")
        case .name: return l10n.t("بالاسم", "By name")
        case .size: return l10n.t("بالحجم", "By size")
        }
    }
}

struct ResultLibraryView: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var library: OutputLibraryStore
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var previewItem: OutputRecord?
    @State private var shareItem: OutputRecord?
    @State private var exportItem: OutputRecord?
    @State private var openItem: OutputRecord?
    @State private var renameItem: OutputRecord?
    @State private var deleteItem: OutputRecord?
    @State private var reportItem: OutputRecord?
    @State private var readItem: OutputRecord?
    @State private var summaryItems: SummaryTargets?
    @State private var choosingForSummary = false
    @State private var chosenForSummary: Set<String> = []
    @State private var newName = ""
    @State private var query = ""
    @AppStorage("library_sort") private var sortRaw = LibrarySort.newest.rawValue

    private var sort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .newest }

    private var filtered: [OutputRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = needle.isEmpty ? library.items : library.items.filter {
            $0.displayName.localizedCaseInsensitiveContains(needle)
                || ($0.sourceName?.localizedCaseInsensitiveContains(needle) ?? false)
                // A file is also found by what its summary says (ت15).
                || (SummaryStore.latest(forOutput: $0.url)?.searchableText.localizedCaseInsensitiveContains(needle) ?? false)
        }
        switch sort {
        case .newest: return matches.sorted { $0.createdAt > $1.createdAt }
        case .oldest: return matches.sorted { $0.createdAt < $1.createdAt }
        case .name: return matches.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        case .size: return matches.sorted { $0.byteCount > $1.byteCount }
        }
    }

    private struct LibraryGroup: Identifiable {
        let id: String
        let title: String?
        let items: [OutputRecord]
    }

    /// Day groups when sorting by date; a single unnamed group otherwise.
    private var groups: [LibraryGroup] {
        let items = filtered
        guard sort == .newest || sort == .oldest else { return [LibraryGroup(id: "all", title: nil, items: items)] }
        let calendar = Calendar.current
        var order: [Date] = []
        var buckets: [Date: [OutputRecord]] = [:]
        for item in items {
            let day = calendar.startOfDay(for: item.createdAt)
            if buckets[day] == nil { order.append(day) }
            buckets[day, default: []].append(item)
        }
        return order.map {
            LibraryGroup(id: String($0.timeIntervalSince1970), title: dayTitle($0), items: buckets[$0] ?? [])
        }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: BasirSpacing.m) {
                    Text(l10n.t("ملفاتي", "My files"))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    activeTasks
                    if library.items.isEmpty {
                        InfoCard(
                            title: l10n.t("لا توجد ملفات محفوظة", "No saved files"),
                            text: l10n.t("ابدأ بتحويل ملف أو ترجمته من تبويب «جديد». ستجد النتيجة هنا بعد اكتمالها.",
                                         "Convert or translate a file from the New tab. Your result will appear here when it’s ready."),
                            systemImage: "tray"
                        )
                    } else {
                        sortMenu
                        if library.items.count > 1 {
                            CardActionButton(title: l10n.t("تلخيص عدة ملفات", "Summarize several files"),
                                             systemImage: "square.stack.3d.up") {
                                chosenForSummary = []
                                choosingForSummary = true
                            }
                        }
                        if filtered.isEmpty {
                            InfoCard(title: l10n.t("لا توجد نتائج مطابقة", "No matching files"),
                                     text: l10n.t("جرّب جزءًا من اسم الملف أو كلمة من ملخصه.", "Try part of the file name or a word from its summary."),
                                     systemImage: "magnifyingglass")
                        }
                        ForEach(groups) { group in
                            if let title = group.title { SectionHeading(title: title) }
                            ForEach(group.items) { item in resultCard(item) }
                        }
                    }
                    if let error = library.errorMessage { InlineMessage(text: error, isError: true) }
                }
                .appScreenContent(bottomPadding: 28)
            }
            .refreshable { library.refresh() }
        }
        .foregroundStyle(BasirPalette.primaryText)
        .navigationTitle(l10n.t("ملفاتي", "My files"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: l10n.t("ابحث في ملفاتك", "Search your files"))
        .onAppear { library.refresh() }
        .sheet(item: $previewItem) { QuickLookPreview(url: $0.url).ignoresSafeArea() }
        .fullScreenCover(item: $readItem) { DocumentReaderView(url: $0.url) }
        .fullScreenCover(item: $summaryItems) { SummaryLauncherView(input: .outputs($0.urls)) }
        .sheet(isPresented: $choosingForSummary) { multiSummaryPicker }
        .sheet(item: $shareItem) { ActivityShareView(urls: [$0.url]) }
        .sheet(item: $exportItem) { ExportDocumentPicker(urls: [$0.url]) }
        .sheet(item: $openItem) { OpenInApplicationView(url: $0.url) }
        .sheet(item: $reportItem) { item in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: BasirSpacing.l) {
                        Text(item.displayName)
                            .font(.title3.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        if let report = item.quality {
                            QualityReportCard(report: report, resultURL: item.url)
                        }
                    }
                    .appScreenContent()
                }
                .background(BasirPalette.background.ignoresSafeArea())
                .navigationTitle(l10n.t("تقرير الجودة", "Quality report"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(l10n.t("تم", "Done")) { reportItem = nil }
                    }
                }
            }
            .escapeToDismiss { reportItem = nil }
            .presentationDetents([.medium, .large])
        }
        .alert(l10n.t("إعادة تسمية الملف", "Rename file"), isPresented: Binding(
            get: { renameItem != nil }, set: { if !$0 { renameItem = nil } }
        )) {
            TextField(l10n.t("اسم الملف", "File name"), text: $newName)
            Button(l10n.t("إلغاء", "Cancel"), role: .cancel) { renameItem = nil }
            Button(l10n.t("حفظ", "Save")) {
                if let item = renameItem { _ = try? library.rename(item, to: newName) }
                renameItem = nil
            }
        }
        .confirmationDialog(
            l10n.t("حذف هذا الملف؟", "Delete this file?"),
            isPresented: Binding(get: { deleteItem != nil }, set: { if !$0 { deleteItem = nil } }),
            titleVisibility: .visible
        ) {
            Button(l10n.t("حذف نهائيًا", "Delete permanently"), role: .destructive) {
                if let item = deleteItem {
                    try? library.delete(item)
                    ReaderMemory(fileName: item.url.lastPathComponent).forget()
                }
                deleteItem = nil
            }
            Button(l10n.t("إلغاء", "Cancel"), role: .cancel) { deleteItem = nil }
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker(l10n.t("الترتيب", "Sort"), selection: $sortRaw) {
                ForEach(LibrarySort.allCases) { Text($0.title(l10n)).tag($0.rawValue) }
            }
        } label: {
            Label(l10n.t("الترتيب: \(sort.title(l10n))", "Sort: \(sort.title(l10n))"),
                  systemImage: "arrow.up.arrow.down")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
        }
        .tint(BasirPalette.accent)
    }

    /// Tasks still in flight, first, so My files shows everything in one
    /// list: what is being made and what is ready.
    @ViewBuilder private var activeTasks: some View {
        let active = viewModel.activeJobs
        if !active.isEmpty {
            SectionHeading(title: l10n.t("قيد العمل: \(active.count)", "In progress: \(active.count)"))
            ForEach(active) { job in
                Button { viewModel.selectJob(job.id) } label: {
                    VStack(alignment: .leading, spacing: BasirSpacing.xs) {
                        Label(job.sourceName, systemImage: "hourglass")
                            .font(.headline)
                            .lineLimit(2)
                        Text(activeStatus(job))
                            .font(.footnote)
                            .foregroundStyle(BasirPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .glassSurface()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(job.sourceName)
                .accessibilityValue(activeStatus(job))
                .accessibilityHint(l10n.t("اضغط مرتين لفتح المهمة", "Double-tap to open the task"))
            }
        }
    }

    private func activeStatus(_ job: BasirJob) -> String {
        if job.isContinuingOnServer { return job.serverContinuationText(l10n) }
        switch job.status {
        case .running: return JobStep.spokenStatus(for: job.progress, l10n: l10n)
        case .queued: return l10n.t("بانتظار دورها", "Waiting its turn")
        case .paused: return l10n.t("متوقفة مؤقتًا", "Paused")
        case .waitingForNetwork: return l10n.t("بانتظار الاتصال", "Waiting for a connection")
        default: return ""
        }
    }

    private func resultCard(_ item: OutputRecord) -> some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            Label(item.displayName, systemImage: "doc.richtext.fill")
                .font(.headline)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Text(metadataText(item))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if let quality = item.quality {
                Button { reportItem = item } label: { QualityBadge(report: quality) }
                    .buttonStyle(.plain)
            }
            AdaptiveStack {
                if item.isReadable {
                    CardActionButton(title: l10n.t("قراءة في بصير", "Read in Basir"), systemImage: "text.book.closed.fill",
                                     prominent: true) {
                        readItem = item
                    }
                }
                CardActionButton(title: l10n.t("معاينة", "Preview"), systemImage: "eye.fill", prominent: !item.isReadable) {
                    previewItem = item
                }
            }
            if item.isReadable {
                CardActionButton(title: SummaryStore.hasSummary(forOutput: item.url)
                                    ? l10n.t("الملخص", "Summary") : l10n.t("لخّص", "Summarize"),
                                 systemImage: "text.badge.star") {
                    summaryItems = SummaryTargets(urls: [item.url])
                }
            }
            AdaptiveStack {
                CardActionButton(title: l10n.t("مشاركة", "Share"), systemImage: "square.and.arrow.up") {
                    shareItem = item
                }
                Menu {
                    Button { exportItem = item } label: {
                        Label(l10n.t("حفظ في الملفات", "Save to Files"), systemImage: "folder.badge.plus")
                    }
                    Button { openItem = item } label: {
                        Label(l10n.t("فتح باستخدام", "Open in app"), systemImage: "arrow.up.forward.app")
                    }
                    Button { beginRename(item) } label: {
                        Label(l10n.t("إعادة تسمية", "Rename"), systemImage: "pencil")
                    }
                    Button(role: .destructive) { deleteItem = item } label: {
                        Label(l10n.t("حذف", "Delete"), systemImage: "trash")
                    }
                } label: {
                    Label(l10n.t("المزيد", "More"), systemImage: "ellipsis.circle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(BasirPalette.accent.opacity(0.10),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .tint(BasirPalette.accent)
            }
        }
        .glassSurface()
        // VoiceOver: one stop per file. Double-tap previews; swipe up or down
        // for share, save, open, rename, delete, and the verification report.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.displayName)
        .accessibilityValue(accessibilitySummary(item))
        .accessibilityHint(item.isReadable
            ? l10n.t("اضغط مرتين لقراءة الملف. اسحب لأعلى أو لأسفل لاختيار إجراء آخر.",
                     "Double-tap to read in Basir. Swipe up or down for more actions.")
            : l10n.t("اضغط مرتين لمعاينة الملف. اسحب لأعلى أو لأسفل لاختيار إجراء آخر.",
                     "Double-tap to preview. Swipe up or down for more actions."))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if item.isReadable { readItem = item } else { previewItem = item } }
        .modifier(ReadActionModifier(item: item, title: l10n.t("قراءة في بصير", "Read in Basir")) { readItem = item })
        .accessibilityAction(named: l10n.t("معاينة", "Preview")) { previewItem = item }
        .accessibilityAction(named: l10n.t("الملخص", "Summary")) {
            if item.isReadable { summaryItems = SummaryTargets(urls: [item.url]) }
        }
        .accessibilityAction(named: l10n.t("مشاركة", "Share")) { shareItem = item }
        .accessibilityAction(named: l10n.t("حفظ في الملفات", "Save to Files")) { exportItem = item }
        .accessibilityAction(named: l10n.t("فتح باستخدام", "Open in app")) { openItem = item }
        .accessibilityAction(named: l10n.t("إعادة تسمية", "Rename")) { beginRename(item) }
        .accessibilityAction(named: l10n.t("حذف", "Delete")) { deleteItem = item }
        .modifier(ReportActionModifier(item: item, title: l10n.t("تقرير الجودة", "Quality report")) {
            reportItem = item
        })
    }

    /// Choose the files to summarize together (ت9).
    private var multiSummaryPicker: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(library.items.filter(\.isReadable)) { item in
                        let chosen = chosenForSummary.contains(item.id)
                        Button {
                            if chosen { chosenForSummary.remove(item.id) } else { chosenForSummary.insert(item.id) }
                        } label: {
                            HStack {
                                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(BasirPalette.accent)
                                    .accessibilityHidden(true)
                                Text(item.displayName).foregroundStyle(BasirPalette.primaryText)
                            }
                        }
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                } footer: {
                    Text(l10n.t("اختر من ملفين إلى 12 ملفًا. يجمع بصير أهم النقاط في ملخص واحد، ويوضح أوجه التشابه والاختلاف مع الإشارة إلى الملف والصفحة.",
                                "Basir writes one summary of what the files agree on, where they differ and what only one says, naming the file and page of every point. Choose two to twelve files."))
                }
            }
            .navigationTitle(l10n.t("تلخيص عدة ملفات", "Summarize several files"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(l10n.t("إلغاء", "Cancel")) { choosingForSummary = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(l10n.t("لخّص (\(chosenForSummary.count))", "Summarize (\(chosenForSummary.count))")) {
                        let urls = library.items.filter { chosenForSummary.contains($0.id) }.map(\.url)
                        choosingForSummary = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { summaryItems = SummaryTargets(urls: urls) }
                    }
                    .disabled(!(2...12).contains(chosenForSummary.count))
                }
            }
        }
    }

    private func beginRename(_ item: OutputRecord) {
        newName = item.displayName
        renameItem = item
    }

    private func accessibilitySummary(_ item: OutputRecord) -> String {
        var parts = [metadataText(item)]
        if let quality = item.quality {
            parts.append(quality.hasConcerns ? l10n.t("اكتمل الفحص مع ملاحظات", "checked with notes")
                                             : l10n.t("اكتمل فحص الجودة", "quality check complete"))
        }
        return parts.joined(separator: l10n.isArabic ? "، " : ", ")
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return l10n.t("اليوم", "Today") }
        if calendar.isDateInYesterday(day) { return l10n.t("أمس", "Yesterday") }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(l10n.locale))
    }

    private func metadataText(_ item: OutputRecord) -> String {
        var parts = [item.humanReadableSize,
                     item.createdAt.formatted(.dateTime.hour().minute().locale(l10n.locale))]
        if let source = item.sourceName { parts.append(l10n.t("المصدر: \(source)", "Source: \(source)")) }
        if let count = item.itemCount { parts.append(l10n.t("العناصر: \(count)", "Items: \(count)")) }
        if let language = item.languageCode, language != "auto" {
            let value = SupportedLanguage.language(code: language).name(interface: l10n.language)
            parts.append(l10n.t("اللغة: \(value)", "Language: \(value)"))
        }
        return parts.joined(separator: " • ")
    }
}

struct SummaryTargets: Identifiable {
    let urls: [URL]
    var id: String { urls.map(\.path).joined(separator: "|") }
}

/// Adds the in-app reader action only to Word results.
private struct ReadActionModifier: ViewModifier {
    let item: OutputRecord
    let title: String
    let action: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if item.isReadable {
            content.accessibilityAction(named: title, action)
        } else {
            content
        }
    }
}

extension OutputRecord {
    /// Word results open in Basir's own reader.
    var isReadable: Bool { url.pathExtension.lowercased() == "docx" }
}

/// Adds the verification-report action only to files that have a report.
private struct ReportActionModifier: ViewModifier {
    let item: OutputRecord
    let title: String
    let action: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if item.quality != nil {
            content.accessibilityAction(named: title, action)
        } else {
            content
        }
    }
}

struct JobQueueView: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var viewModel: AppViewModel
    @ObservedObject private var serverTasks = ServerTaskCenter.shared
    @State private var pendingDeleteJobID: UUID?
    @State private var isReordering = false
    @State private var openServerTask: ServerTask?

    /// Completed and cancelled tasks leave the list by themselves; completed
    /// files are in My Files.
    private var listed: [BasirJob] { JobQueuePolicy.listed(viewModel.jobs) }

    var body: some View {
        ZStack {
            AuroraBackground()
            if listed.isEmpty && serverTasks.visible.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: BasirSpacing.m) {
                        Text(l10n.t("المهام", "Tasks"))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        InfoCard(title: l10n.t("لا توجد مهام جارية", "No tasks in progress"),
                                 text: l10n.t("أضف ملفًا من تبويب «جديد» لتحويله أو ترجمته. تظهر هنا المهام الجارية. المهمة المكتملة أو الملغاة تختفي من هنا تلقائيًا، وتجد ملف المكتملة في «ملفاتي».",
                                              "Start a task from the New tab. Tasks in progress appear here. Completed and cancelled tasks leave this list by themselves; completed files are in My Files."),
                                 systemImage: "checklist")
                    }
                    .appScreenContent(bottomPadding: 28)
                }
            } else {
                List {
                    if !listed.isEmpty {
                        Section {
                            ForEach(listed) { job in
                                row(job)
                            }
                            .onMove(perform: viewModel.moveListedJobs)
                        } header: {
                            Text(l10n.t("المهام", "Tasks"))
                                .font(.title2.weight(.bold))
                                .foregroundStyle(BasirPalette.primaryText)
                                .textCase(nil)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                    // Long summaries, kept here until they end.
                    if !serverTasks.visible.isEmpty {
                        ServerTasksSection(open: $openServerTask)
                    }
                }
                .scrollContentBackground(.hidden)
                .environment(\.editMode, .constant(isReordering ? .active : .inactive))
            }
        }
        .navigationTitle(l10n.t("المهام", "Tasks"))
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $openServerTask) { task in ServerTaskDestination(task: task) }
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(viewModel.queuePaused ? l10n.t("تشغيل القائمة", "Resume queue") : l10n.t("تعليق القائمة", "Hold queue")) { viewModel.toggleQueue() }
                    .accessibilityHint(l10n.t("يتحكم في بدء المهام التالية؛ تستمر المهمة الجارية.", "Controls subsequent tasks; the current task continues."))
            }
            if listed.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Button(isReordering ? l10n.t("تم", "Done") : l10n.t("ترتيب المهام", "Reorder tasks")) {
                        isReordering.toggle()
                    }
                }
            }
        }
        .confirmationDialog(
            l10n.t("حذف المهمة؟", "Delete task?"),
            isPresented: Binding(get: { pendingDeleteJobID != nil }, set: { if !$0 { pendingDeleteJobID = nil } }),
            titleVisibility: .visible
        ) {
            Button(l10n.t("حذف المهمة", "Delete task"), role: .destructive) {
                if let id = pendingDeleteJobID { viewModel.removeJob(id) }
                pendingDeleteJobID = nil
            }
            Button(l10n.t("إلغاء", "Cancel"), role: .cancel) { pendingDeleteJobID = nil }
        }
    }

    private func row(_ job: BasirJob) -> some View {
        Button { viewModel.selectJob(job.id) } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top) {
                    Image(systemName: icon(job.status))
                        .foregroundStyle(color(job.status))
                        .accessibilityHidden(true)
                    Text(job.sourceName)
                        .font(.headline)
                        .foregroundStyle(BasirPalette.primaryText)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(statusText(job))
                    .font(.subheadline)
                    .foregroundStyle(BasirPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if job.status == .running {
                    ProgressView(value: Double(JobStep.overallPercent(for: job.progress)), total: 100)
                        .tint(BasirPalette.accent)
                }
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(job.sourceName)
        .accessibilityValue(statusText(job))
        .contextMenu {
            if job.status != .running {
                Button(l10n.t("تنفيذ بأولوية", "Prioritize task"), systemImage: "arrow.up.to.line") { viewModel.prioritize(job.id) }
            }
        }
        .accessibilityAction(named: l10n.t("تنفيذ بأولوية", "Prioritize task")) { viewModel.prioritize(job.id) }
        .accessibilityAction(named: l10n.t("فتح المهمة", "Open task")) { viewModel.selectJob(job.id) }
        .accessibilityAction(named: job.status == .running ? l10n.t("إيقاف مؤقت", "Pause")
                                                           : (job.isReadyOnServer ? l10n.t("إعادة تنزيل النتيجة", "Download result again")
                                                               : l10n.t("استئناف أو إعادة المحاولة", "Resume or retry"))) {
            if job.status == .running { viewModel.pause() } else { viewModel.resume(jobID: job.id) }
        }
        .accessibilityAction(named: l10n.t("حذف المهمة", "Delete task")) {
            if job.status != .running { pendingDeleteJobID = job.id }
        }
        .listRowBackground(BasirPalette.surface)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if job.status == .running {
                Button { viewModel.pause() } label: { Label(l10n.t("إيقاف مؤقت", "Pause"), systemImage: "pause") }
                    .tint(.orange)
            } else if [.paused, .failed, .cancelled, .waitingForNetwork, .partial].contains(job.status) {
                Button { viewModel.resume(jobID: job.id) } label: { Label(job.isReadyOnServer ? l10n.t("إعادة تنزيل النتيجة", "Download result again") : l10n.t("استئناف", "Resume"), systemImage: "play") }
                    .tint(.green)
            }
            if job.status != .running {
                Button(role: .destructive) { pendingDeleteJobID = job.id } label: {
                    Label(l10n.t("حذف المهمة", "Delete task"), systemImage: "trash")
                }
            }
        }
    }

    private func statusText(_ job: BasirJob) -> String {
        if job.isReadyOnServer { return l10n.t("النتيجة جاهزة على الخادم؛ أعد تنزيلها دون إعادة التحويل.", "The result is ready on the server; download it again without converting again.") }
        if job.isContinuingOnServer { return job.serverContinuationText(l10n) }
        switch job.status {
        case .idle: return l10n.t("جديدة", "New")
        case .queued: return l10n.t("بانتظار البدء", "Queued")
        case .waitingForNetwork: return l10n.t("بانتظار الاتصال", "Waiting for connection")
        case .running: return JobStep.spokenStatus(for: job.progress, l10n: l10n)
        case .paused: return l10n.t("متوقفة مؤقتًا", "Paused")
        case .partial: return l10n.t("اكتمل جزئيًا", "Partially complete")
        case .completed: return l10n.t("مكتملة", "Completed")
        case .failed: return l10n.t("تعذّر إكمالها", "Could not complete")
        case .cancelled: return l10n.t("ملغاة", "Cancelled")
        }
    }

    private func icon(_ status: JobStatus) -> String {
        switch status {
        case .completed: return "checkmark.circle.fill"
        case .partial: return "exclamationmark.circle.fill"
        case .running: return "hourglass.circle.fill"
        case .paused: return "pause.circle.fill"
        case .waitingForNetwork: return "wifi.slash"
        case .failed: return "xmark.octagon.fill"
        case .cancelled: return "stop.circle.fill"
        default: return "clock.fill"
        }
    }

    private func color(_ status: JobStatus) -> Color {
        switch status {
        case .completed: return BasirPalette.success
        case .partial, .paused, .waitingForNetwork: return BasirPalette.warning
        case .failed: return BasirPalette.danger
        default: return BasirPalette.accent
        }
    }
}
