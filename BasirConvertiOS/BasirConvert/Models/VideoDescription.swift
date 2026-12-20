import Foundation

/// A video described for listening, as the server returns it
/// (GET /api/jobs/{id}/summary for a video job): what it is, its chapters
/// with their times, the scenes as they happen, the text on screen and who
/// says what. Times are seconds from the start of the video.
/// What the person asks Basir for: the description, the dialogue translated,
/// or both. The server makes only what was asked for.
enum VideoScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case describe, both, translate, summarize
    var id: String { rawValue }
    /// The job's mode on the server.
    var serverMode: String {
        switch self {
        case .describe: return "video"
        case .both: return "video_dialogue"
        case .translate: return "video_translate"
        case .summarize: return "video_summary"
        }
    }
    /// Part of the request key: the same video asked for differently is a different job.
    var keySuffix: String {
        switch self {
        case .describe: return ""
        case .both: return "-dialogue"
        case .translate: return "-translate"
        case .summarize: return "-summary"
        }
    }
    var describes: Bool { self == .describe || self == .both }
    var translates: Bool { self == .both || self == .translate }
    var summarizes: Bool { self == .summarize }
}

/// How the person wants a video summarised. Changing it after the summary
/// is made rewrites the summary from the notes Basir kept, in seconds,
/// without watching the video again.
struct VideoSummaryOptions: Codable, Equatable, Sendable {
    enum Length: String, Codable, CaseIterable, Identifiable, Sendable {
        case short, medium, long
        var id: String { rawValue }
    }
    enum Format: String, Codable, CaseIterable, Identifiable, Sendable {
        case points, paragraph, timeline
        var id: String { rawValue }
    }
    enum Focus: String, Codable, CaseIterable, Identifiable, Sendable {
        case general, ideas, steps, facts, story
        var id: String { rawValue }
    }

    var length: Length = .medium
    var format: Format = .points
    var focus: Focus = .general
    /// What matters to the person, in their own words ("only the saving tips").
    var custom: String = ""
    /// "ar" or "en"; empty: the app's language.
    var language: String = ""
    var quotes: Bool = true
    var simple: Bool = false
    /// Shown on the phone only: each point with its time in the video.
    var showTimes: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        // Every field optional: options saved by an earlier build still open.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        length = (try? c.decode(Length.self, forKey: .length)) ?? .medium
        format = (try? c.decode(Format.self, forKey: .format)) ?? .points
        focus = (try? c.decode(Focus.self, forKey: .focus)) ?? .general
        custom = (try? c.decode(String.self, forKey: .custom)) ?? ""
        language = (try? c.decode(String.self, forKey: .language)) ?? ""
        quotes = (try? c.decode(Bool.self, forKey: .quotes)) ?? true
        simple = (try? c.decode(Bool.self, forKey: .simple)) ?? false
        showTimes = (try? c.decode(Bool.self, forKey: .showTimes)) ?? true
    }

    /// What the server is sent (the person's words trimmed to what it accepts).
    func request(appLanguage: String) -> VideoSummaryOptions {
        var copy = self
        copy.custom = String(custom.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(300))
        if copy.language.isEmpty { copy.language = appLanguage == "en" ? "en" : "ar" }
        return copy
    }

    /// Kept between uses, so the summary comes out as the person last chose.
    private static let storageKey = "video_summary_options_v1"

    static func saved() -> VideoSummaryOptions {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(VideoSummaryOptions.self, from: data) else { return VideoSummaryOptions() }
        return value
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.storageKey) }
    }
}

/// The summary as the server wrote it.
struct VideoSummary: Codable, Equatable, Sendable {
    struct Item: Codable, Equatable, Identifiable, Sendable {
        var time: Int?
        var title: String = ""
        var text: String
        var id: String { "\(time ?? -1)|\(text.prefix(32))" }
    }

    var options: VideoSummaryOptions = VideoSummaryOptions()
    var headline: String = ""
    var overview: String = ""
    var points: [Item] = []
    var needs: [String] = []
    var takeaways: [String] = []
    var quotes: [VideoDescription.Quote] = []
    var wordCount: Int = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        options = (try? c.decode(VideoSummaryOptions.self, forKey: .options)) ?? VideoSummaryOptions()
        headline = (try? c.decode(String.self, forKey: .headline)) ?? ""
        overview = (try? c.decode(String.self, forKey: .overview)) ?? ""
        points = (try? c.decode([Item].self, forKey: .points)) ?? []
        needs = (try? c.decode([String].self, forKey: .needs)) ?? []
        takeaways = (try? c.decode([String].self, forKey: .takeaways)) ?? []
        quotes = (try? c.decode([VideoDescription.Quote].self, forKey: .quotes)) ?? []
        wordCount = (try? c.decode(Int.self, forKey: .wordCount)) ?? 0
    }

    /// The overview as paragraphs.
    var paragraphs: [String] {
        overview.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Minutes to hear it at a calm speaking rate (about 130 words a minute).
    var listeningMinutes: Int { max(1, Int((Double(wordCount) / 130).rounded(.up))) }
}

struct VideoDescription: Codable, Equatable, Sendable {
    struct Chapter: Codable, Equatable, Identifiable, Sendable {
        var start: Int
        var title: String
        var description: String = ""
        var id: Int { start }
    }

    struct Scene: Codable, Equatable, Identifiable, Sendable {
        var start: Int
        var end: Int
        var description: String
        /// The scene in a few words, said when the quiet is short (newer servers).
        var brief: String?
        var id: String { "\(start)|\(description.prefix(24))" }
    }

    struct ScreenText: Codable, Equatable, Identifiable, Sendable {
        var time: Int
        var text: String
        var id: String { "\(time)|\(text)" }
    }

    struct Speech: Codable, Equatable, Identifiable, Sendable {
        var time: Int
        /// When the turn ends (newer servers): descriptions keep out of it.
        var end: Int?
        var speaker: String = ""
        var summary: String
        var id: String { "\(time)|\(summary.prefix(24))" }
    }

    /// A line spoken in another language, translated, timed to be said as it is spoken.
    struct DialogueLine: Codable, Equatable, Identifiable, Sendable {
        var start: Int
        var end: Int
        var speaker: String = ""
        var language: String = ""
        var translation: String
        var id: String { "\(start)|\(translation.prefix(24))" }
    }

    /// Something said or shown, noted for the summary (summary jobs only).
    struct KeyPoint: Codable, Equatable, Sendable {
        var time: Int
        var text: String
        var kind: String = ""
    }

    struct Quote: Codable, Equatable, Identifiable, Sendable {
        var time: Int
        var speaker: String = ""
        var text: String
        var id: String { "\(time)|\(text.prefix(24))" }
    }

    var language: String = "ar"
    var source: String = "upload"
    var title: String = ""
    var kind: String = ""
    var oneLine: String = ""
    var summary: String = ""
    var durationSeconds: Int = 0
    var setting: String = ""
    var people: [String] = []
    var spokenLanguage: String = ""
    var hasSpeech: Bool = true
    var chapters: [Chapter] = []
    var scenes: [Scene] = []
    var onScreenText: [ScreenText] = []
    var speech: [Speech] = []
    /// Missing in descriptions made before translation existed.
    var dialogue: [DialogueLine]? = nil
    var hasDialogue: Bool { !(dialogue ?? []).isEmpty }
    /// Summary jobs: the notes Basir took (kept so the summary can be
    /// written again in another form) and the summary itself.
    var keyPoints: [KeyPoint]? = nil
    var quotes: [Quote]? = nil
    var digest: VideoSummary? = nil
    var isSummary: Bool { digest != nil }
    /// Scenes or text to describe (a translation-only result or a summary has none).
    var hasDescription: Bool { !scenes.isEmpty || (!onScreenText.isEmpty && digest == nil) }
    var segmentsDescribed: Int = 0
    var segmentsTotal: Int = 0
    var notes: [String] = []

    static func decode(_ data: Data) throws -> VideoDescription {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(VideoDescription.self, from: data)
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(self)
    }

    /// Whether part of the video could not be described.
    var isPartial: Bool { segmentsTotal > 0 && segmentsDescribed < segmentsTotal }

    /// The scenes of one chapter: from its start to the next chapter's.
    func scenes(in chapter: Chapter) -> [Scene] {
        let next = chapters.first { $0.start > chapter.start }?.start ?? Int.max
        return scenes.filter { $0.start >= chapter.start && $0.start < next }
    }

    func dialogue(in chapter: Chapter) -> [DialogueLine] {
        let next = chapters.first { $0.start > chapter.start }?.start ?? Int.max
        return (dialogue ?? []).filter { $0.start >= chapter.start && $0.start < next }
    }

    /// 3:05, or 1:02:05 past the hour.
    static func clock(_ seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs) : String(format: "%d:%02d", minutes, secs)
    }

    /// How a time is said: "الدقيقة 3 والثانية 5" reads better aloud than "3:05".
    static func spokenTime(_ seconds: Int, arabic: Bool) -> String {
        let total = max(0, seconds)
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        if arabic {
            var parts: [String] = []
            if hours > 0 { parts.append("الساعة \(hours)") }
            parts.append("الدقيقة \(minutes)")
            if secs > 0 { parts.append("الثانية \(secs)") }
            return parts.joined(separator: " و")
        }
        var parts: [String] = []
        if hours > 0 { parts.append("hour \(hours)") }
        parts.append("minute \(minutes)")
        if secs > 0 { parts.append("second \(secs)") }
        return parts.joined(separator: ", ")
    }
}

/// YouTube links Basir accepts, in the forms people paste and share.
enum YouTubeLink {
    /// The canonical watch URL, or nil for anything that is not one YouTube video.
    static func watchURL(from text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // A shared message often has words around the link.
        if let found = value.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            .map(String.init).first(where: { $0.lowercased().contains("youtu") }) {
            value = found
        }
        guard !value.isEmpty else { return nil }
        if !value.contains("://") { value = "https://" + value }
        guard let components = URLComponents(string: value), var host = components.host?.lowercased() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        if host.hasPrefix("m.") { host.removeFirst(2) }
        let parts = components.path.split(separator: "/").map(String.init)
        var id = ""
        if host == "youtu.be" {
            id = parts.first ?? ""
        } else if ["youtube.com", "music.youtube.com", "youtube-nocookie.com"].contains(host) {
            if parts.first == "watch" {
                id = components.queryItems?.first(where: { $0.name == "v" })?.value ?? ""
            } else if parts.count >= 2, ["shorts", "live", "embed", "v"].contains(parts[0]) {
                id = parts[1]
            }
        }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        guard id.count == 11, id.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return "https://www.youtube.com/watch?v=\(id)"
    }
}

/// The description as reader blocks, so the in-app reader reads it from start
/// to end with headings to jump between parts.
enum VideoReaderBlocks {
    static func blocks(_ video: VideoDescription, arabic: Bool) -> [ReaderBlock] {
        var blocks: [ReaderBlock] = []
        func add(_ kind: ReaderBlock.Kind, _ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            blocks.append(ReaderBlock(id: blocks.count, kind: kind, text: trimmed))
        }
        let t = { (ar: String, en: String) in arabic ? ar : en }
        add(.heading(1), video.title.isEmpty ? t("وصف الفيديو", "Video description") : video.title)
        add(.paragraph, video.oneLine)
        add(.paragraph, t("المدة: ", "Length: ") + VideoDescription.clock(video.durationSeconds))
        if !video.summary.isEmpty {
            add(.heading(2), t("الملخص", "Summary"))
            add(.paragraph, video.summary)
        }
        if !video.people.isEmpty {
            add(.heading(2), t("الأشخاص", "People"))
            video.people.forEach { add(.listItem(ordered: false, level: 0), $0) }
        }
        if video.chapters.isEmpty {
            if !video.scenes.isEmpty { add(.heading(2), t("المشاهد", "Scenes")) }
            video.scenes.forEach { add(.paragraph, "\(VideoDescription.clock($0.start)): \($0.description)") }
        } else {
            for chapter in video.chapters {
                add(.heading(2), "\(VideoDescription.clock(chapter.start)) \(chapter.title)")
                add(.paragraph, chapter.description)
                video.scenes(in: chapter).forEach { add(.paragraph, "\(VideoDescription.clock($0.start)): \($0.description)") }
            }
        }
        if !video.onScreenText.isEmpty {
            add(.heading(2), t("النصوص على الشاشة", "Text on screen"))
            video.onScreenText.forEach { add(.paragraph, "\(VideoDescription.clock($0.time)): «\($0.text)»") }
        }
        if video.hasDialogue {
            add(.heading(2), t("الحوار مترجمًا", "Dialogue, translated"))
            dialogueBlocks(video, chapterLevel: 3, add: add)
        }
        if !video.speech.isEmpty {
            add(.heading(2), t("الكلام", "Speech"))
            video.speech.forEach {
                let who = $0.speaker.isEmpty ? "" : "\($0.speaker): "
                add(.paragraph, "\(VideoDescription.clock($0.time)): \(who)\($0.summary)")
            }
        }
        return blocks
    }

    /// The translation alone, to read through or move by chapter headings.
    static func translation(_ video: VideoDescription, arabic: Bool) -> [ReaderBlock] {
        var blocks: [ReaderBlock] = []
        func add(_ kind: ReaderBlock.Kind, _ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            blocks.append(ReaderBlock(id: blocks.count, kind: kind, text: trimmed))
        }
        let title = arabic ? "الترجمة" : "Translation"
        add(.heading(1), video.title.isEmpty ? title : "\(title): \(video.title)")
        dialogueBlocks(video, chapterLevel: 2, add: add)
        return blocks
    }

    /// Each translated line with its time, under the heading of its chapter.
    private static func dialogueBlocks(_ video: VideoDescription, chapterLevel: Int,
                                       add: (ReaderBlock.Kind, String) -> Void) {
        func line(_ item: VideoDescription.DialogueLine) {
            let who = item.speaker.isEmpty ? "" : "\(item.speaker): "
            add(.paragraph, "\(VideoDescription.clock(item.start)): \(who)\(item.translation)")
        }
        let chapters = video.chapters.filter { !video.dialogue(in: $0).isEmpty }
        guard !chapters.isEmpty else { (video.dialogue ?? []).forEach(line); return }
        // Lines before the first chapter (none, as it starts at 0) would otherwise be lost.
        (video.dialogue ?? []).filter { $0.start < (video.chapters.first?.start ?? 0) }.forEach(line)
        for chapter in chapters {
            add(.heading(chapterLevel), "\(VideoDescription.clock(chapter.start)) \(chapter.title)")
            video.dialogue(in: chapter).forEach(line)
        }
    }
}

/// The summary as sections, the same everywhere: on screen, in the reader,
/// copied and shared.
enum VideoSummaryContent {
    struct Line: Equatable, Identifiable, Sendable {
        var time: Int?
        var title: String = ""
        var text: String
        var id: String { "\(time ?? -1)|\(title)|\(text.prefix(32))" }
    }

    struct Section: Equatable, Identifiable, Sendable {
        enum Kind: String, Sendable { case overview, needs, points, takeaways, quotes, chapters }
        var kind: Kind
        var title: String
        var paragraphs: [String] = []
        var lines: [Line] = []
        /// Steps are numbered; everything else is a plain list.
        var numbered = false
        var id: String { kind.rawValue }
    }

    static func sections(_ video: VideoDescription, arabic: Bool) -> [Section] {
        guard let digest = video.digest else { return [] }
        let t = { (ar: String, en: String) in arabic ? ar : en }
        var sections: [Section] = []
        if !digest.paragraphs.isEmpty {
            sections.append(Section(kind: .overview, title: t("الملخص", "Summary"), paragraphs: digest.paragraphs))
        }
        if !digest.needs.isEmpty {
            sections.append(Section(kind: .needs, title: t("ما تحتاجه", "What you need"),
                                    lines: digest.needs.map { Line(text: $0) }))
        }
        if !digest.points.isEmpty {
            let steps = digest.options.focus == .steps
            let title = steps ? t("الخطوات", "Steps")
                : digest.options.format == .timeline ? t("التسلسل الزمني", "Timeline") : t("أهم النقاط", "Key points")
            sections.append(Section(kind: .points, title: title,
                                    lines: digest.points.map { Line(time: $0.time, title: $0.title, text: $0.text) },
                                    numbered: steps))
        }
        if !digest.takeaways.isEmpty {
            sections.append(Section(kind: .takeaways, title: t("الخلاصة", "Takeaways"),
                                    lines: digest.takeaways.map { Line(text: $0) }))
        }
        if !digest.quotes.isEmpty {
            sections.append(Section(kind: .quotes, title: t("اقتباسات", "Quotes"), lines: digest.quotes.map {
                Line(time: $0.time, title: $0.speaker, text: arabic ? "«\($0.text)»" : "“\($0.text)”")
            }))
        }
        if !video.chapters.isEmpty {
            sections.append(Section(kind: .chapters, title: t("الفصول", "Chapters"),
                                    lines: video.chapters.map { Line(time: $0.start, text: $0.title) }))
        }
        return sections
    }

    /// One line as it is written: "3:05 Title: text", the time only when asked for.
    static func written(_ line: Line, times: Bool) -> String {
        let stamp = times && line.time != nil ? "\(VideoDescription.clock(line.time ?? 0)) " : ""
        let title = line.title.isEmpty ? "" : "\(line.title): "
        return "\(stamp)\(title)\(line.text)"
    }

    /// As VoiceOver says it: the time in words, after the text, so the point comes first.
    static func spoken(_ line: Line, times: Bool, arabic: Bool) -> String {
        let title = line.title.isEmpty ? "" : "\(line.title): "
        guard times, let time = line.time else { return "\(title)\(line.text)" }
        return "\(title)\(line.text)\(arabic ? "، " : ", ")\(VideoDescription.spokenTime(time, arabic: arabic))"
    }

    /// The whole summary as plain text, to copy or share.
    static func plainText(_ video: VideoDescription, title: String, arabic: Bool) -> String {
        guard let digest = video.digest else { return "" }
        let times = digest.options.showTimes
        var out: [String] = [title]
        if !digest.headline.isEmpty { out.append(digest.headline) }
        for section in sections(video, arabic: arabic) {
            out.append("")
            out.append(section.title)
            out.append(contentsOf: section.paragraphs)
            for (index, line) in section.lines.enumerated() {
                out.append((section.numbered ? "\(index + 1). " : "• ") + written(line, times: times))
            }
        }
        return out.joined(separator: "\n")
    }

    /// For the in-app reader: headings to move between sections, read from start to end.
    static func readerBlocks(_ video: VideoDescription, title: String, arabic: Bool) -> [ReaderBlock] {
        guard let digest = video.digest else { return [] }
        let times = digest.options.showTimes
        var blocks: [ReaderBlock] = []
        func add(_ kind: ReaderBlock.Kind, _ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            blocks.append(ReaderBlock(id: blocks.count, kind: kind, text: trimmed))
        }
        add(.heading(1), title)
        add(.paragraph, digest.headline)
        for section in sections(video, arabic: arabic) {
            add(.heading(2), section.title)
            section.paragraphs.forEach { add(.paragraph, $0) }
            section.lines.forEach { add(.listItem(ordered: section.numbered, level: 0), written($0, times: times)) }
        }
        return blocks
    }
}
