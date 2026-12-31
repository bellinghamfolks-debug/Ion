import Foundation

/// One thing the learner can find by a word, and the plan item that opens it.
struct SearchEntry: Identifiable, Hashable {
    let id: String
    let item: StudyItem
    /// Titles first, then what it is about. Already folded.
    let title: String
    let text: String
}

/// Finds anything in the app by a word in English or Arabic, however it is spelled.
enum LibrarySearch {
    struct Group: Identifiable, Equatable {
        let kind: StudyItem.Kind
        let entries: [SearchEntry]
        let total: Int
        var id: String { kind.rawValue }
    }

    /// Case, vowel marks, hamza forms, ة and ى make no difference.
    static func fold(_ text: String) -> String {
        var output = ""
        for scalar in text.lowercased().precomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0x064B...0x0652, 0x0670, 0x0640, 0x2068, 0x2069: continue
            case 0x0622, 0x0623, 0x0625, 0x0671: output += "ا"
            case 0x0649: output += "ي"
            case 0x0629: output += "ه"
            case 0x2019: output += "'"
            default: output.unicodeScalars.append(scalar)
            }
        }
        return output
    }

    /// 0 is the thing itself, 3 only mentions it. Nil when a word of the query is missing.
    static func rank(_ query: String, title: String, text: String) -> Int? {
        let names = title.components(separatedBy: "\n")
        if names.contains(query) { return 0 }
        if names.contains(where: { $0.hasPrefix(query) }) { return 1 }
        if title.contains(query) { return 2 }
        let words = query.split(separator: " ")
        guard !words.isEmpty, words.allSatisfy({ title.contains($0) || text.contains($0) }) else { return nil }
        return 3
    }

    /// The best matches of each kind, the kind with the closest match first.
    static func groups(_ query: String, in entries: [SearchEntry], limit: Int = 8) -> [Group] {
        let query = fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return [] }
        var found: [StudyItem.Kind: [(rank: Int, position: Int, entry: SearchEntry)]] = [:]
        for (position, entry) in entries.enumerated() {
            if let rank = rank(query, title: entry.title, text: entry.text) { found[entry.item.kind, default: []].append((rank, position, entry)) }
        }
        return found.map { kind, matches -> (best: (Int, Int), group: Group) in
            let sorted = matches.sorted { ($0.rank, $0.position) < ($1.rank, $1.position) }
            return (best: (sorted[0].rank, sorted[0].position), group: Group(kind: kind, entries: sorted.prefix(limit).map(\.entry), total: sorted.count))
        }
        .sorted { $0.best < $1.best }.map(\.group)
    }
}

extension LibraryStore {
    /// Everything outside the path's own lessons, which the search screen already has.
    func searchEntries() -> [SearchEntry] {
        forgetOldContent()
        if let index { return index }
        var all: [SearchEntry] = []
        func add(_ id: String, _ kind: StudyItem.Kind, _ skill: AdvancedSkillDomain, _ level: String, _ title: String, _ titleAr: String, _ text: [String] = [], key: String? = nil) {
            all.append(SearchEntry(id: key ?? kind.rawValue + ":" + id,
                                   item: StudyItem(id: id, kind: kind, skill: skill, level: level, title: title, titleAr: titleAr, minutes: 0),
                                   title: LibrarySearch.fold(title + "\n" + titleAr), text: LibrarySearch.fold(text.joined(separator: "\n"))))
        }
        for x in grammar() { add(x.id, .grammar, .grammar, x.level, x.title, x.titleAr, x.forms.map(\.form) + x.explain) }
        for x in contrast() { add(x.id, .contrast, .grammar, x.level, x.title, x.titleAr, [x.arabicWay, x.englishWay]) }
        for x in writing() { add(x.id, .writing, .writing, x.level, x.title, x.titleAr, [x.goalAr, x.task]) }
        for x in produceSets() { add(x.id, .produce, .writing, x.level, x.title, x.titleAr) }
        for x in missions() { add(x.id, .mission, .speaking, x.level, x.title, x.titleAr, [x.situation] + x.goals + x.phrases.map(\.en)) }
        for x in situations() { add(x.id, .situation, .listening, x.level, x.title, x.titleAr, x.words.map(\.en)) }
        for x in articles() { add(x.id, .article, .reading, x.level, x.title, x.titleAr, x.words.map(\.en)) }
        for x in podcasts() { add(x.id, .episode, .listening, x.level, x.title, x.titleAr, x.words.map(\.en)) }
        for series in seasons() + books() {
            for x in series.parts { add(x.id, .part, .listening, x.level, x.title, x.titleAr, [series.title, series.titleAr]) }
        }
        for x in careers() { add(x.id, .career, .speaking, x.level, x.title, x.titleAr, [x.goalAr ?? ""]) }
        for x in drills() { add(x.id, .drill, .speaking, "", x.title, x.titleAr) }
        for x in foundation() { add(x.id, .foundation, .reading, "A1", x.title, x.titleAr) }
        for x in phrases() { add(x.id, .phrases, .vocabulary, x.items.first?.level ?? "", x.title, x.titleAr, x.items.flatMap { [$0.en, $0.ar] }) }
        for set in wordSets() {
            for word in set.words { add(set.id, .words, .vocabulary, word.l, word.w, word.ar, key: "word:" + word.id) }
        }
        index = all
        return all
    }

    func search(_ query: String) -> [LibrarySearch.Group] { LibrarySearch.groups(query, in: searchEntries()) }

    /// Every sentence the courses ask for, by the prompt kept with a mistake.
    func writtenTasks() -> [String: ProduceTask] {
        let all = grammar().flatMap { $0.produce + $0.later } + writing().flatMap(\.produce) + produceSets().flatMap(\.produce)
        return Dictionary(all.map { ($0.mistakePrompt, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

extension ProduceTask {
    /// How a missed sentence is written in the mistake notebook, and found again from it.
    var mistakePrompt: String { [ask, given].filter { !$0.isEmpty }.joined(separator: "\n") }
}

/// How far the learner is in one course: what they finished, and for rules and sentences what stayed days later.
struct CourseProgress: Identifiable, Equatable {
    let kind: StudyItem.Kind
    let total: Int
    let done: Int
    /// Passed once; its second check is still ahead.
    let waiting: Int
    var id: String { kind.rawValue }
    var share: Double { total == 0 ? 0 : Double(done) / Double(total) }

    static let checked: Set<StudyItem.Kind> = [.grammar, .produce]

    static func make(_ kind: StudyItem.Kind, ids: [String], states: [String: KnowledgeState], now: Date = .now) -> CourseProgress {
        let stages = ids.map { DelayedMastery.stage(LibraryBookmarks.knowledgeID($0), in: states, now: now) }
        guard checked.contains(kind) else { return CourseProgress(kind: kind, total: ids.count, done: stages.filter { $0 != .new }.count, waiting: 0) }
        let waiting = stages.filter { stage in
            switch stage {
            case .waiting, .due: return true
            case .new, .learning, .mastered, .recheck: return false
            }
        }.count
        return CourseProgress(kind: kind, total: ids.count, done: stages.filter(\.isMastered).count, waiting: waiting)
    }

    /// One level, or every level when it is nil. Sound drills have no level and are always counted whole.
    static func all(level: String?, states: [String: KnowledgeState], store: LibraryStore = .shared) async -> [CourseProgress] {
        func ids<Item>(_ items: [Item], _ itemLevel: (Item) -> String, _ id: (Item) -> String) -> [String] {
            items.filter { level == nil || itemLevel($0) == level }.map(id)
        }
        return [
            make(.grammar, ids: ids(await store.grammar(), \.level, \.id), states: states),
            make(.produce, ids: ids(await store.produceSets(), \.level, \.id), states: states),
            make(.writing, ids: ids(await store.writing(), \.level, \.id), states: states),
            make(.article, ids: ids(await store.articles(), \.level, \.id), states: states),
            make(.situation, ids: ids(await store.situations(), \.level, \.id), states: states),
            make(.mission, ids: ids(await store.missions(), \.level, \.id), states: states),
            make(.drill, ids: await store.drills().map(\.id), states: states)
        ]
    }

    /// How many different rules, sentence sets and units passed their second check in a period.
    static func kept(_ sessions: [PracticeSessionRecord], from start: Date, to end: Date) -> Int {
        Set(sessions.filter { $0.createdAt >= start && $0.createdAt < end && $0.sourceID.hasPrefix(DelayedMastery.laterID("")) && $0.score >= DelayedMastery.passMark }.map(\.sourceID)).count
    }
}

/// Badges for work in the courses. Points alone can't earn them.
struct CourseBadge: Identifiable, Equatable {
    let kind: StudyItem.Kind
    let goal: Int
    let icon: String
    var id: String { "\(kind.rawValue)-\(goal)" }

    static let all: [CourseBadge] = [
        CourseBadge(kind: .grammar, goal: 1, icon: "seal.fill"),
        CourseBadge(kind: .grammar, goal: 12, icon: "textformat"),
        CourseBadge(kind: .grammar, goal: 60, icon: "crown.fill"),
        CourseBadge(kind: .produce, goal: 10, icon: "square.and.pencil"),
        CourseBadge(kind: .writing, goal: 5, icon: "pencil.line"),
        CourseBadge(kind: .writing, goal: 30, icon: "book.closed.fill"),
        CourseBadge(kind: .article, goal: 20, icon: "doc.richtext"),
        CourseBadge(kind: .situation, goal: 20, icon: "ear.and.waveform"),
        CourseBadge(kind: .mission, goal: 10, icon: "person.wave.2.fill"),
        CourseBadge(kind: .mission, goal: 40, icon: "megaphone.fill")
    ]

    var title: String {
        switch (kind, goal) {
        case (.grammar, 1): return LE("أول قاعدة تثبت", "The first rule that stayed")
        case (.grammar, 12): return LE("أساس متين", "Solid ground")
        case (.grammar, _): return LE("القواعد كلها", "Every rule")
        case (.produce, _): return LE("جمل من الذاكرة", "Sentences from memory")
        case (.writing, 5): return LE("قلم يعمل", "A working pen")
        case (.writing, _): return LE("كاتب منتظم", "A steady writer")
        case (.article, _): return LE("قارئ جيد", "A good reader")
        case (.situation, _): return LE("أذن مدرّبة", "A trained ear")
        case (.mission, 10): return LE("يتكلم في الموقف", "Speaks on the spot")
        default: return LE("متحدث جريء", "A bold speaker")
        }
    }

    var detail: String {
        switch kind {
        case .grammar: return goal == 1 ? LE("انجح في اختبار التثبيت لقاعدة واحدة.", "Pass the second check of one rule.")
            : LfE("أتقن %@ قاعدة، كل واحدة بنجاحين بينهما أيام.", "Master %@ rules, each passed twice, days apart.", "\(goal)")
        case .produce: return LfE("أتقن %@ من مجموعات الجمل.", "Master %@ sentence sets.", "\(goal)")
        case .writing: return LfE("سلّم %@ من دروس الكتابة.", "Finish %@ writing lessons.", "\(goal)")
        case .article: return LfE("اقرأ %@ مقالًا وأجب عن أسئلتها.", "Read %@ articles and answer their questions.", "\(goal)")
        case .situation: return LfE("اسمع %@ موقفًا واقعيًا وأجب عن أسئلتها.", "Hear %@ real-life conversations and answer their questions.", "\(goal)")
        default: return LfE("أنهِ %@ من مهمات التكلم.", "Finish %@ speaking missions.", "\(goal)")
        }
    }
}
