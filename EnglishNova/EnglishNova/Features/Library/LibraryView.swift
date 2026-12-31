import SwiftUI

/// The listening library: podcasts, books, the drama series, news at your level, and your own texts.
struct LibraryView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var podcasts: [LibraryPiece] = []
    @State private var books: [LibrarySeries] = []
    @State private var seasons: [LibrarySeries] = []
    @State private var finished: Set<String> = []
    @State private var level: CEFRLevel?
    @State private var query = ""

    var body: some View {
        List {
            if query.isEmpty {
                Section(LE("جديد كل يوم", "New every day")) {
                    NavigationLink { NewsView() } label: {
                        LibraryRow(title: LE("أخبار اليوم بمستواك", "Today's news at your level"), detail: LE("قصص قصيرة مكتوبة من جديد بلغة تفهمها", "Short stories rewritten in language you understand"), icon: "newspaper.fill")
                    }
                    NavigationLink { ImportTextView() } label: {
                        LibraryRow(title: LE("حوّل أي نص إلى درس", "Turn any text into a lesson"), detail: LE("مقال تلصقه أو ملف تختاره", "An article you paste or a file you choose"), icon: "doc.text.fill")
                    }
                }
                if !seasons.isEmpty {
                    Section(LE("المسلسل الصوتي", "Audio drama")) {
                        ForEach(seasons) { series in NavigationLink { SeriesView(series: series, finished: finished) } label: { seriesRow(series, icon: "theatermasks.fill") } }
                    }
                }
                if !books.isEmpty {
                    Section(LE("كتب مسموعة", "Audiobooks")) {
                        ForEach(books) { series in NavigationLink { SeriesView(series: series, finished: finished) } label: { seriesRow(series, icon: "book.fill") } }
                    }
                }
            }
            Section {
                Picker(LE("المستوى", "Level"), selection: $level) {
                    Text(LE("كل المستويات", "All levels")).tag(CEFRLevel?.none)
                    ForEach(CEFRLevel.allCases.filter { $0 != .a0 }) { Text($0.rawValue).tag(CEFRLevel?.some($0)) }
                }
                ForEach(shown) { piece in
                    NavigationLink { PieceView(piece: piece) } label: {
                        LibraryRow(title: piece.title, detail: "\(piece.titleAr) • \(piece.level) • " + LfE("%@ د", "%@ min", "\(piece.minutes)"),
                                   icon: "headphones", done: finished.contains(piece.id), started: LibraryBookmarks.position(piece.id) > 0)
                    }
                }
            } header: {
                Text(LfE("بودكاست: %@ حلقة", "Podcasts: %@ episodes", "\(podcasts.count)"))
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: LE("ابحث في الحلقات", "Search episodes"))
        .diagnosticsScreen("Library")
        .navigationTitle(LE("مكتبة الاستماع", "Listening library"))
        .task {
            if podcasts.isEmpty {
                level = session.selectedLevel == .a0 ? .a1 : session.selectedLevel
                podcasts = await LibraryStore.shared.podcasts()
                books = await LibraryStore.shared.books()
                seasons = await LibraryStore.shared.seasons()
            }
            finished = await container.finishedLibraryIDs()
        }
    }

    private var shown: [LibraryPiece] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return podcasts.filter {
            text.isEmpty ? (level == nil || $0.level == level?.rawValue) : ($0.title.localizedCaseInsensitiveContains(text) || $0.titleAr.contains(text))
        }
    }

    private func seriesRow(_ series: LibrarySeries, icon: String) -> some View {
        let done = series.parts.filter { finished.contains($0.id) }.count
        return LibraryRow(title: series.title, detail: "\(series.titleAr) • \(series.level) • " + LfE("%@ من %@", "%@ of %@", "\(done)", "\(series.parts.count)"),
                          icon: icon, done: done == series.parts.count)
    }
}

extension AppContainer {
    func finishedLibraryIDs() async -> Set<String> {
        let prefix = LibraryBookmarks.knowledgeID("")
        return Set(await progressRepository.snapshot().knowledgeStates.keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
    }
}

struct LibraryRow: View {
    let title: String
    let detail: String
    let icon: String
    var done = false
    var started = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(AppTheme.brand).frame(width: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                SpokenEnglish(title).font(.body.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(AppTheme.success).accessibilityLabel(LE("أنهيتها", "Finished")) }
            else if started { Image(systemName: "circle.lefthalf.filled").foregroundStyle(AppTheme.accentTeal).accessibilityLabel(LE("بدأتها", "Started")) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SeriesView: View {
    let series: LibrarySeries
    let finished: Set<String>

    var body: some View {
        List {
            Section {
                SpokenEnglish(series.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(series.titleAr).font(.headline)
                Text(series.blurbAr)
            }
            Section {
                ForEach(Array(series.parts.enumerated()), id: \.element.id) { index, part in
                    NavigationLink { PieceView(piece: part, following: Array(series.parts.dropFirst(index + 1))) } label: {
                        LibraryRow(title: "\(index + 1). \(part.title)", detail: part.titleAr + " • " + LfE("%@ د", "%@ min", "\(part.minutes)"),
                                   icon: "play.circle.fill", done: finished.contains(part.id), started: LibraryBookmarks.position(part.id) > 0)
                    }
                }
            }
        }
        .navigationTitle(series.level)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct NewsView: View {
    @EnvironmentObject private var session: UserSession
    @State private var news: DailyNews?
    @State private var problem: String?
    @State private var level: CEFRLevel = .a2

    var body: some View {
        List {
            Section {
                Picker(LE("المستوى", "Level"), selection: $level) {
                    ForEach(CEFRLevel.allCases.filter { $0 != .a0 }) { Text($0.rawValue).tag($0) }
                }
            }
            if let news {
                Section {
                    ForEach(Array(news.stories.enumerated()), id: \.offset) { index, story in
                        let piece = story.piece(id: "news-\(news.day)-\(news.level)-\(index)", level: news.level, voice: index % 2 == 0 ? "us-female" : "uk-male")
                        NavigationLink { PieceView(piece: piece, domain: .reading) } label: {
                            LibraryRow(title: story.title, detail: story.titleAr, icon: "newspaper.fill")
                        }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(LE("الأخبار من مصدر مفتوح، ويعيد المساعد كتابتها بلغة أبسط. قد يفوته تفصيل؛ ارجع إلى المصدر للتأكد.",
                                "Stories come from an open source and are rewritten more simply by the assistant. Check the source for full details."))
                        if let url = URL(string: news.creditUrl) { Link(news.credit, destination: url) }
                    }
                }
            } else if let problem {
                Text(problem)
                Button(LE("حاول مرة أخرى", "Try again")) { Task { await load() } }
            } else {
                ProgressView(LE("تُحضَّر أخبار اليوم… أول مرة في اليوم تستغرق قرابة دقيقة.", "Preparing today's news… the first time each day takes about a minute."))
            }
        }
        .diagnosticsScreen("News")
        .navigationTitle(LE("أخبار اليوم", "Today's news"))
        .onAppear { if news == nil { level = session.selectedLevel == .a0 ? .a1 : session.selectedLevel } }
        .task(id: level) { await load() }
    }

    private func load() async {
        problem = nil
        news = nil
        switch await LearningService.shared.news(level: level) {
        case .success(let value): news = value
        case .failure(let error): if !Task.isCancelled { problem = error.message }
        }
    }
}

/// Paste an article or choose a file; it becomes a lesson at the learner's level.
struct ImportTextView: View {
    @EnvironmentObject private var session: UserSession
    @State private var text = ""
    @State private var choosing = false
    @State private var working = false
    @State private var reading = false
    @State private var problem: String?
    @State private var saved: [LibraryPiece] = ImportedPieces.all()
    @State private var opened: LibraryPiece?

    var body: some View {
        Form {
            Section {
                TextEditor(text: $text).frame(minHeight: 160).accessibilityLabel(LE("ألصق النص هنا", "Paste the text here"))
                PasteButton(payloadType: String.self) { items in Task { @MainActor in text = items.joined(separator: "\n") } }
                Button(LE("اختر ملفًا", "Choose a file"), systemImage: "folder") { choosing = true }.disabled(reading)
                if reading { ProgressView(LE("يُقرأ الملف…", "Reading the file…")) }
            } footer: {
                Text(LE("PDF أو Word أو نص أو صورة لصفحة، حتى الصفحات الممسوحة. يُقرأ الملف على جهازك.", "PDF, Word, text or a picture of a page, scanned pages included. The file is read on your device."))
            }
            Section {
                Button { Task { await make() } } label: {
                    if working { ProgressView(LE("يُحضَّر الدرس…", "Preparing the lesson…")) } else { Text(LE("حوّله إلى درس", "Turn it into a lesson")) }
                }
                .disabled(working || reading || ImportedFile.wordCount(text) < ImportedFile.leastWords)
                if let problem { Text(problem) }
                if !text.isEmpty, ImportedFile.wordCount(text) < ImportedFile.leastWords { Text(LE("النص قصير. نحتاج إلى 25 كلمة على الأقل.", "The text is short. At least 25 words are needed.")) }
            } footer: {
                Text(LE("يُرسل النص إلى الخادم ليُعاد بمستواك، ولا يُحفظ هناك. الدرس نفسه يبقى في جهازك.",
                        "The text is sent to the server to be rewritten at your level and isn't kept there. The lesson stays on your device."))
            }
            if !saved.isEmpty {
                Section(LE("دروسك من نصوصك", "Your lessons")) {
                    ForEach(saved) { piece in
                        NavigationLink { PieceView(piece: piece, domain: .reading) } label: { LibraryRow(title: piece.title, detail: piece.titleAr, icon: "doc.text.fill") }
                    }
                    .onDelete { offsets in
                        offsets.forEach { ImportedPieces.remove(saved[$0].id) }
                        saved = ImportedPieces.all()
                    }
                }
            }
        }
        .diagnosticsScreen("Import")
        .navigationTitle(LE("حوّل نصك إلى درس", "Turn your text into a lesson"))
        .sheet(isPresented: $choosing) {
            FileChooser(types: ImportedFile.types) { url in
                choosing = false
                if let url { Task { await read(url) } }
            }
            .ignoresSafeArea()
        }
        .navigationDestination(item: $opened) { PieceView(piece: $0, domain: .reading) }
    }

    private func read(_ url: URL) async {
        reading = true
        problem = nil
        defer { reading = false }
        AccessibilityNotification.Announcement(LE("يُقرأ الملف", "Reading the file")).post()
        do {
            text = try await ImportedFile.text(of: url)
            AccessibilityNotification.Announcement(LfE("قُرئ الملف: %@. اضغط «حوّله إلى درس».", "File read: %@. Press Turn it into a lesson.",
                                                        LE(ArabicCount.words(ImportedFile.wordCount(text)), "\(ImportedFile.wordCount(text)) words"))).post()
        } catch {
            let failure = error as? ImportedFile.Failure ?? .unreadable
            problem = failure.message
            FeedbackSoundEngine.shared.play(.failure)
            AccessibilityNotification.Announcement(failure.message).post()
            // The kind of file and what went wrong; never its name or its text.
            DiagnosticsCenter.shared.log("library", "تعذر إدراج ملف", ["kind": url.pathExtension.lowercased(), "reason": String(describing: failure)])
        }
    }

    private func make() async {
        working = true
        defer { working = false }
        problem = nil
        switch await LearningService.shared.lesson(from: text, level: session.selectedLevel) {
        case .success(let written):
            let piece = written.piece(id: "mine-\(UUID().uuidString)", level: session.selectedLevel.rawValue, voice: "us-female")
            ImportedPieces.save(piece)
            saved = ImportedPieces.all()
            opened = piece
        case .failure(let error): problem = error.message
        }
    }
}

/// Lessons made from the learner's own texts, kept on this device (the newest forty).
enum ImportedPieces {
    private static var file: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("EnglishNova", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("imported-lessons.json")
    }
    static func all() -> [LibraryPiece] { (try? JSONDecoder().decode([LibraryPiece].self, from: Data(contentsOf: file))) ?? [] }
    static func save(_ piece: LibraryPiece) { write([piece] + all()) }
    static func remove(_ id: String) { write(all().filter { $0.id != id }) }
    private static func write(_ pieces: [LibraryPiece]) {
        try? JSONEncoder().encode(Array(pieces.prefix(40))).write(to: file, options: [.atomic, .completeFileProtection])
    }
}
