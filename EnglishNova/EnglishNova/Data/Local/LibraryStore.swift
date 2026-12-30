import Foundation

/// Loads the bundled library, each file once and only when a screen needs it.
actor LibraryStore {
    static let shared = LibraryStore()

    private struct File<Item: Decodable>: Decodable { let items: [Item] }
    private var cache: [String: Any] = [:]
    private var dictionary: [String: String]?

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

    private func load<Item: Decodable>(_ name: String) -> [Item] {
        if let ready = cache[name] as? [Item] { return ready }
        let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Library")
            ?? Bundle.main.url(forResource: name, withExtension: "json")
        guard let url else { return [] }
        do {
            let items = try JSONDecoder().decode(File<Item>.self, from: Data(contentsOf: url)).items
            cache[name] = items
            return items
        } catch {
            DiagnosticsCenter.shared.log("library", "تعذر قراءة ملف من المكتبة", ["file": name, "error": String(describing: error).prefix(300).description])
            return []
        }
    }

    // MARK: - Any word

    /// The Arabic meaning of a word met anywhere, from the course, the extended vocabulary and the phrases.
    func meaning(of word: String, catalog: CourseCatalog?) -> String? {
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
