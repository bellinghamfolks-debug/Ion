import Foundation

/// "Watch with description": what Basir says while the video plays, and when.
///
/// Each scene's description is said when the scene starts, with a new
/// chapter's title before it and the text that appears on screen around
/// then after it. It is fitted into the quiet: the whole description when
/// there is time before people speak, the scene in a few words when there is
/// little, and if people talk on, a short wait for a pause before the few
/// words are said under them. A translated line is never talked over. The
/// video keeps playing, turned down, or pauses for each description when the
/// person chooses.
struct DescriptionCue: Equatable, Sendable {
    let time: Int
    let text: String
    /// Someone speaks within this many seconds of the cue: the video goes lower.
    let nearSpeech: Bool
    /// The same moment in a few words, for a short quiet.
    var brief: String = ""
}

/// When people are speaking, from the description's speech turns that say
/// when they end. Descriptions are said in the gaps between them.
struct SpeechSpan: Equatable, Sendable {
    let start: Double
    let end: Double
}

/// A translated line of dialogue, said as it is spoken.
struct DialogueCue: Equatable, Sendable {
    let start: Double
    let end: Double
    let text: String
}

enum AudioDescription {
    /// Seconds around a cue in which speech counts as "talking now".
    static let speechWindow = 12
    /// On-screen text this close to a scene is said with it.
    static let textWindow = 4

    static func cues(_ video: VideoDescription, arabic: Bool) -> [DescriptionCue] {
        var items: [(time: Int, text: String, brief: String)] = []
        var chapterStarts = Dictionary(video.chapters.map { ($0.start, $0.title) }, uniquingKeysWith: { a, _ in a })
        var texts = video.onScreenText
        for scene in video.scenes.sorted(by: { $0.start < $1.start }) {
            var parts: [String] = []
            // A chapter starting at (or just before) this scene is announced with it.
            if let key = chapterStarts.keys.filter({ $0 <= scene.start && scene.start - $0 <= 30 }).min(by: { scene.start - $0 < scene.start - $1 }),
               let title = chapterStarts.removeValue(forKey: key) {
                parts.append(arabic ? "الفصل: \(title)." : "Chapter: \(title).")
            }
            parts.append(scene.description)
            let near = texts.filter { abs($0.time - scene.start) <= textWindow || ($0.time >= scene.start && $0.time <= min(scene.end, scene.start + textWindow)) }
            if !near.isEmpty {
                let quoted = near.map { "«\($0.text)»" }.joined(separator: arabic ? "، " : ", ")
                parts.append(arabic ? "مكتوب على الشاشة: \(quoted)." : "On screen: \(quoted).")
                texts.removeAll { item in near.contains(item) }
            }
            // The few-word version: the chapter (if any) and the scene's brief.
            let short = parts.count > 1 && parts[0].hasPrefix(arabic ? "الفصل" : "Chapter") ? [parts[0]] : []
            items.append((scene.start, parts.joined(separator: " "),
                          (short + [briefText(scene)]).joined(separator: " ")))
        }
        for text in texts {
            let said = arabic ? "مكتوب على الشاشة: «\(text.text)»." : "On screen: “\(text.text)”."
            items.append((text.time, said, said))
        }
        for (start, title) in chapterStarts {
            let said = arabic ? "الفصل: \(title)." : "Chapter: \(title)."
            items.append((start, said, said))
        }
        let speech = video.speech.map(\.time)
        return items.sorted { $0.time < $1.time }.map { item in
            DescriptionCue(time: item.time, text: item.text,
                           nearSpeech: speech.contains { abs($0 - item.time) <= speechWindow },
                           brief: item.brief)
        }
    }

    /// The server's brief, or the description's first sentence cut to twelve words.
    static func briefText(_ scene: VideoDescription.Scene) -> String {
        if let brief = scene.brief?.trimmingCharacters(in: .whitespacesAndNewlines), !brief.isEmpty {
            return brief.hasSuffix(".") ? brief : brief + "."
        }
        let first = scene.description.split(whereSeparator: { ".!؟?\n".contains($0) }).first.map(String.init)
            ?? scene.description
        let words = first.split(separator: " ")
        return words.prefix(12).joined(separator: " ") + "."
    }

    // MARK: Fitting descriptions into the quiet

    /// How long to wait for people to pause before the few words are said under them.
    static let patience = 6.0

    /// When people speak, from turns that say when they end (older
    /// descriptions say only when a turn begins: nothing is assumed).
    static func speechSpans(_ video: VideoDescription) -> [SpeechSpan] {
        video.speech.compactMap { turn in
            guard let end = turn.end, end > turn.time else { return nil }
            return SpeechSpan(start: Double(turn.time), end: Double(end))
        }.sorted { $0.start < $1.start }
    }

    /// Seconds of quiet from `now` until the next span begins: 0 inside one,
    /// infinity when none is ahead.
    static func quiet(at now: Double, spans: [SpeechSpan]) -> Double {
        if spans.contains(where: { $0.start <= now + 0.1 && now < $0.end - 0.3 }) { return 0 }
        guard let next = spans.first(where: { $0.start > now }) else { return .infinity }
        return next.start - now
    }

    /// What to say for a cue now: the whole description if it fits the quiet
    /// before people speak, else the few words, else (after waiting a while)
    /// the few words under the speech, but never into a translated line.
    /// Nil: wait.
    static func fitted(_ cue: DescriptionCue, quiet: Double, beforeLine: Double, waited: Double) -> String? {
        let brief = cue.brief.isEmpty ? cue.text : cue.brief
        let room = min(quiet, beforeLine)
        if speakingTime(cue.text) <= room { return cue.text }
        if speakingTime(brief) <= room { return brief }
        if waited >= patience, speakingTime(brief) <= beforeLine { return brief }
        return nil
    }

    // MARK: Translated lines said within their own time

    /// How much faster than usual a translated line is said so that it ends
    /// with the line (or soon after), never slower and at most a third faster.
    static func rateFactor(_ text: String, start: Double, end: Double) -> Double {
        let available = max(1.0, end - start + dialogueGrace * 0.4)
        return min(1.33, max(1.0, speakingTime(text) / available))
    }

    /// The first cue still to come at `time` (seconds into the video).
    static func nextIndex(at time: Double, in cues: [DescriptionCue]) -> Int {
        cues.firstIndex { Double($0.time) >= time - 0.5 } ?? cues.count
    }

    /// The cue being described at `time`: the last one that has started.
    static func currentIndex(at time: Double, in cues: [DescriptionCue]) -> Int? {
        cues.lastIndex { Double($0.time) <= time + 0.5 }
    }

    // MARK: Live translation of the dialogue

    /// Seconds after a line ends that its translation is still worth saying.
    static let dialogueGrace = 2.5

    /// The translated lines, the speaker named when it changes (as subtitles do).
    static func dialogueCues(_ video: VideoDescription) -> [DialogueCue] {
        var previous = ""
        return (video.dialogue ?? []).sorted { $0.start < $1.start }.map { line in
            let speaker = line.speaker.trimmingCharacters(in: .whitespaces)
            let text = !speaker.isEmpty && speaker != previous ? "\(speaker): \(line.translation)" : line.translation
            previous = speaker.isEmpty ? previous : speaker
            return DialogueCue(start: Double(line.start), end: Double(max(line.end, line.start)), text: text)
        }
    }

    /// The first line not yet over at `time`.
    static func nextDialogue(at time: Double, in lines: [DialogueCue]) -> Int {
        lines.firstIndex { $0.end + dialogueGrace >= time } ?? lines.count
    }

    /// About how long a sentence takes to say, in seconds (on the long side,
    /// so a description never runs into the next translated line).
    static func speakingTime(_ text: String) -> Double {
        max(1.2, Double(text.count) / 11.0 + 0.4)
    }

    /// Whether a description fits before the next translated line starts,
    /// so descriptions are said in the quiet between lines.
    static func fitsBefore(_ text: String, now: Double, nextLineStart: Double?) -> Bool {
        guard let next = nextLineStart, next > now - 0.1 else { return true }
        return next - now >= speakingTime(text)
    }
}
