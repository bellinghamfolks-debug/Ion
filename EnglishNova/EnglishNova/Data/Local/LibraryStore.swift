import Foundation

/// Loads the library, each file once and only when a screen needs it.
actor LibraryStore {
    static let shared = LibraryStore()

    private struct File<Item: Decodable>: Decodable { let items: [Item] }
    private var cache: [String: Any] = [:]
    private var dictionary: [String: String]?
    /// Built on the first search (see LibrarySearch.swift).
    var index: [SearchEntry]?

    func podcasts() -> [LibraryPiece] { load("podcasts") }
    func books() -> [LibrarySeries] { load("books") }
    func seasons() -> [LibrarySeries] { load("seasons") }
    func careers() -> [LibraryPiece] { load("careers") }
    func foundation() -> [FoundationLesson] { load("foundation") }
    func phrases() -> [PhraseSet] { load("phrases") }
    func contrast() -> [ContrastLesson] { load("contrast") }
    func sounds() -> [SoundLesson] { load("sounds") }
    func stress() -> [StressLesson] { load("stress") }
    func fastSpeech() -> [FastSpeechLesson] { load("fast") }
    func stepForms() -> [STEPForm] { load("step") }
    func extraWords() -> [ExtraWord] { load("words") }
    func grammar() -> [GrammarLesson] { load("grammar") }
    func writing() -> [WritingLesson] { load("writing") }
    func produceSets() -> [ProduceSet] { load("produce") }
    func articles() -> [Article] { load("articles") }
    func situations() -> [LibraryPiece] { load("situations") }
    func missions() -> [SpeakingMission] { load("missions") }
    func drills() -> [SoundSentences] { load("drills") }

    private func load<Item: Decodable>(_ name: String) -> [Item] {
        forgetOldContent()
        if let ready = cache[name] as? [Item] { return ready }
        do {
            let items = try ContentFiles.shared.read(name) { try Self.items(Item.self, $0) }
            cache[name] = items
            return items
        } catch {
            DiagnosticsCenter.shared.log("library", "تعذر قراءة ملف من المكتبة", ["file": name, "error": String(describing: error).prefix(300).description])
            return []
        }
    }

    private var revision = 0

    /// After a content update, everything kept from the older files is read again.
    func forgetOldContent() {
        let current = ContentFiles.shared.revision
        guard current != revision else { return }
        revision = current
        cache = [:]
        dictionary = nil
        index = nil
        wordIndex = [:]
    }

    private static func items<Item: Decodable>(_ type: Item.Type, _ data: Data) throws -> [Item] {
        let items = try JSONDecoder().decode(File<Item>.self, from: data).items
        guard !items.isEmpty else { throw ContentFiles.ReadError.missing }
        return items
    }

    /// Reads a downloaded file the way the app will, before it replaces the one in use.
    static func check(_ name: String, _ data: Data) throws {
        switch name {
        case "podcasts", "careers", "situations": _ = try items(LibraryPiece.self, data)
        case "books", "seasons": _ = try items(LibrarySeries.self, data)
        case "foundation": _ = try items(FoundationLesson.self, data)
        case "phrases": _ = try items(PhraseSet.self, data)
        case "contrast": _ = try items(ContrastLesson.self, data)
        case "sounds": _ = try items(SoundLesson.self, data)
        case "stress": _ = try items(StressLesson.self, data)
        case "fast": _ = try items(FastSpeechLesson.self, data)
        case "step": _ = try items(STEPForm.self, data)
        case "words": _ = try items(ExtraWord.self, data)
        case "grammar": _ = try items(GrammarLesson.self, data)
        case "writing": _ = try items(WritingLesson.self, data)
        case "produce": _ = try items(ProduceSet.self, data)
        case "articles": _ = try items(Article.self, data)
        case "missions": _ = try items(SpeakingMission.self, data)
        case "drills": _ = try items(SoundSentences.self, data)
        case "curriculum": _ = try BundledContentLoader.decode(data)
        case "translations": _ = try JSONDecoder().decode([String: String].self, from: data)
        case "placement_bank": _ = try PlacementQuestionBank.decode(data)
        case "ielts_bank": try IELTSObjectiveLibrary.check(data)
        default: throw ContentFiles.ReadError.missing
        }
    }

    /// The extended vocabulary, ten at a time, in order of use inside each level.
    struct WordSet: Hashable, Identifiable { let id: String; let words: [ExtraWord] }

    func wordSets() -> [WordSet] {
        let words = extraWords()
        return ["A1", "A2", "B1", "B2", "C1"].flatMap { level -> [WordSet] in
            let list = words.filter { $0.l == level }
            return stride(from: 0, to: list.count, by: 10).map { start in
                let set = Array(list[start..<min(start + 10, list.count)])
                return WordSet(id: "words-" + set[0].w, words: set)
            }
        }
    }

    // MARK: - Meeting a word again

    private var wordIndex: [String: Set<String>] = [:]

    /// The words of a text, each with its likely dictionary forms. Kept, because the plan asks for them every day.
    func words(of piece: LibraryPiece) -> Set<String> {
        forgetOldContent()
        if let ready = wordIndex[piece.id] { return ready }
        let text = piece.lines.map(\.text).joined(separator: " ")
        let found = Set(text.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" }).flatMap { Self.baseForms(String($0)) })
        wordIndex[piece.id] = found
        return found
    }

    /// Which of the learner's own words this piece uses, so they are met again in real sentences.
    func returning(_ cards: [ReviewCard], in piece: LibraryPiece) -> [ReviewCard] {
        let words = words(of: piece)
        return cards.filter { card in
            let parts = card.word.english.lowercased().split(separator: " ").map(String.init)
            if parts.count > 1 { return piece.lines.contains { $0.text.range(of: card.word.english, options: .caseInsensitive) != nil } }
            return parts.first.map(words.contains) ?? false
        }
    }

    // MARK: - Any word

    /// The Arabic meaning of a word met anywhere, from the course, the extended vocabulary and the phrases.
    func meaning(of word: String, catalog: CourseCatalog?) -> String? {
        forgetOldContent()
        if dictionary == nil {
            var map: [String: String] = [:]
            for word in extraWords() { map[word.w.lowercased()] = word.ar }
            for set in phrases() { for item in set.items { map[item.en.lowercased()] = item.ar } }
            for level in catalog?.levels ?? [] {
                for unit in level.units { for lesson in unit.lessons { for word in lesson.vocabulary { map[word.english.lowercased()] = word.arabic } } }
            }
            dictionary = map
        }
        for form in Self.baseForms(word) { if let found = dictionary?[form] { return found } }
        return nil
    }

    /// The word itself, then its likely dictionary forms ("studied" → "study", "running" → "run").
    static func baseForms(_ word: String) -> [String] {
        let w = word.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: CharacterSet.letters.inverted)
        guard w.count > 1 else { return [w] }
        var forms = [w]
        func add(_ cut: Int, _ suffix: String = "") {
            guard w.count - cut >= 2 else { return }
            forms.append(String(w.dropLast(cut)) + suffix)
        }
        func undouble(_ cut: Int) {
            let stem = Array(w.dropLast(cut))
            if stem.count >= 3, stem[stem.count - 1] == stem[stem.count - 2] { forms.append(String(stem.dropLast())) }
        }
        if w.hasSuffix("'s") { add(2) }
        if w.hasSuffix("ies") { add(3, "y") }
        if w.hasSuffix("es") { add(2) }
        if w.hasSuffix("s") { add(1) }
        if w.hasSuffix("ied") { add(3, "y") }
        if w.hasSuffix("ed") { add(1); add(2); undouble(2) }
        if w.hasSuffix("ing") { add(3); add(3, "e"); undouble(3) }
        if w.hasSuffix("ly") { add(2) }
        if w.hasSuffix("ier") { add(3, "y") }
        if w.hasSuffix("er") { add(1); add(2); undouble(2) }
        if w.hasSuffix("iest") { add(4, "y") }
        if w.hasSuffix("est") { add(2); add(3); undouble(3) }
        return forms
    }
}

/// Where the learner stopped in each piece. What they finished is in the synced progress ("library:" items).
enum LibraryBookmarks {
    private static let key = "library.positions"

    static func position(_ id: String) -> Int { (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?[id] ?? 0 }

    static func save(_ id: String, position: Int) {
        var all = (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]
        if position <= 0 { all[id] = nil } else { all[id] = position }
        UserDefaults.standard.set(all, forKey: key)
    }

    static func knowledgeID(_ id: String) -> String { "library:" + id }
}
