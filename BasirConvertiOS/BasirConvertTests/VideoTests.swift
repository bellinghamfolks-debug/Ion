import AVFoundation
import XCTest
@testable import BasirConvert

final class VideoTests: XCTestCase {
    private let watch = "https://www.youtube.com/watch?v=dQw4w9WgXcQ"

    func testEveryFormOfYouTubeLinkBecomesOneWatchURL() {
        for link in [watch, "youtu.be/dQw4w9WgXcQ", "https://youtu.be/dQw4w9WgXcQ?si=abc&t=30",
                     "https://m.youtube.com/watch?v=dQw4w9WgXcQ&list=PL1", "https://www.youtube.com/shorts/dQw4w9WgXcQ",
                     "https://youtube.com/live/dQw4w9WgXcQ", "شاهد هذا https://youtu.be/dQw4w9WgXcQ رائع"] {
            XCTAssertEqual(YouTubeLink.watchURL(from: link), watch, link)
        }
    }

    func testOtherLinksAreRefused() {
        for link in ["https://vimeo.com/123", "https://www.youtube.com/@channel", "https://youtube.com/playlist?list=PL1",
                     "https://evil.example/watch?v=dQw4w9WgXcQ", "", "youtube.com/watch?v=short"] {
            XCTAssertNil(YouTubeLink.watchURL(from: link), link)
        }
    }

    private let serverJSON = """
    {"language":"ar","source":"youtube","title":"درس الطبخ","kind":"وصفة","one_line":"طاهٍ يحضّر الكبسة.",
     "summary":"يغسل الأرز ثم يطبخ اللحم.","duration_seconds":1500,"setting":"مطبخ","people":["رجل بمريلة"],
     "spoken_language":"العربية","has_speech":true,
     "chapters":[{"start":0,"title":"المكونات","description":"يعرض المكونات."},{"start":700,"title":"الطبخ","description":""}],
     "scenes":[{"start":10,"end":60,"description":"أرز في وعاء"},{"start":710,"end":760,"description":"لحم في قدر"}],
     "on_screen_text":[{"time":20,"text":"كبسة لحم"}],
     "speech":[{"time":30,"speaker":"الطاهي","summary":"يشرح المقادير."}],
     "segments_described":3,"segments_total":3,"notes":[]}
    """

    func testTheServerDescriptionDecodesAndScenesFallUnderTheirChapters() throws {
        let video = try VideoDescription.decode(Data(serverJSON.utf8))
        XCTAssertEqual(video.oneLine, "طاهٍ يحضّر الكبسة.")
        XCTAssertEqual(video.durationSeconds, 1500)
        XCTAssertEqual(video.scenes(in: video.chapters[0]).map(\.start), [10])
        XCTAssertEqual(video.scenes(in: video.chapters[1]).map(\.start), [710])
        XCTAssertFalse(video.isPartial)
        // Kept on the phone and read back the same.
        XCTAssertEqual(try VideoDescription.decode(video.encoded()), video)
    }

    func testTimesAreWrittenAndSpoken() {
        XCTAssertEqual(VideoDescription.clock(185), "3:05")
        XCTAssertEqual(VideoDescription.clock(3725), "1:02:05")
        XCTAssertEqual(VideoDescription.spokenTime(185, arabic: true), "الدقيقة 3 والثانية 5")
        XCTAssertEqual(VideoDescription.spokenTime(120, arabic: false), "minute 2")
    }

    func testTheReaderGetsHeadingsForEachChapter() throws {
        let video = try VideoDescription.decode(Data(serverJSON.utf8))
        let blocks = VideoReaderBlocks.blocks(video, arabic: true)
        let headings = blocks.filter(\.isHeading).map(\.text)
        XCTAssertEqual(headings.first, "درس الطبخ")
        XCTAssertTrue(headings.contains("0:00 المكونات"))
        XCTAssertTrue(headings.contains("11:40 الطبخ"))
        XCTAssertTrue(blocks.contains { $0.text == "0:20: «كبسة لحم»" })
    }

    func testThreeHoursAndAMinuteAreAcceptedButNotFour() {
        XCTAssertTrue(VideoCompressor.isAllowed(seconds: 3 * 3600 + 60))
        XCTAssertTrue(VideoCompressor.isAllowed(seconds: 7200))
        XCTAssertFalse(VideoCompressor.isAllowed(seconds: 4 * 3600))
    }

    func testALongVideoGetsASmallerPictureThatFits() {
        XCTAssertEqual(VideoCompressor.presets(for: 600).first, AVAssetExportPreset960x540)
        XCTAssertEqual(VideoCompressor.presets(for: 3 * 3600).last, AVAssetExportPresetLowQuality)
        XCTAssertTrue(VideoCompressor.fits(estimatedBytes: 200 * 1024 * 1024))
        XCTAssertFalse(VideoCompressor.fits(estimatedBytes: 380 * 1024 * 1024), "estimates run low: a margin is kept")
        XCTAssertFalse(VideoCompressor.fits(estimatedBytes: 0), "no estimate is not a fit")
    }

    func testNotificationsSpeakOfTheVideo() {
        XCTAssertTrue(JobNotifier.ready(task: .video, title: "t", arabic: true).body.contains("وصف الفيديو جاهز"))
        XCTAssertTrue(JobNotifier.working(task: .video, title: "t", percent: 40, uploading: false, arabic: true)
            .body.contains("جارٍ وصف الفيديو"))
    }

    func testCuesSayTheChapterWithTheSceneAndTheTextOnScreenAtItsOwnTime() throws {
        let video = try VideoDescription.decode(Data(serverJSON.utf8))
        let cues = AudioDescription.cues(video, arabic: true)
        XCTAssertEqual(cues.map(\.time), [10, 20, 710])
        XCTAssertEqual(cues[0].text, "الفصل: المكونات. أرز في وعاء")
        XCTAssertEqual(cues[1].text, "مكتوب على الشاشة: «كبسة لحم».")
        XCTAssertTrue(cues[2].text.hasPrefix("الفصل: الطبخ."))
        // Someone speaks at 0:30: the video goes lower under the cue at 0:20.
        XCTAssertEqual(cues.map(\.nearSpeech), [false, true, false])
    }

    func testFindingTheNextAndCurrentCue() throws {
        let cues = AudioDescription.cues(try VideoDescription.decode(Data(serverJSON.utf8)), arabic: false)
        XCTAssertEqual(AudioDescription.nextIndex(at: 0, in: cues), 0)
        XCTAssertEqual(AudioDescription.nextIndex(at: 100, in: cues), 2)
        XCTAssertEqual(AudioDescription.nextIndex(at: 800, in: cues), 3)
        XCTAssertNil(AudioDescription.currentIndex(at: 5, in: cues))
        XCTAssertEqual(AudioDescription.currentIndex(at: 720, in: cues), 2)
    }

    private var dialogueJSON: String {
        serverJSON.replacingOccurrences(of: "\"notes\":[]}", with: """
        "notes":[],
         "dialogue":[{"start":12,"end":15,"speaker":"المذيعة","language":"en","translation":"مرحبًا بكم."},
                     {"start":5,"end":8,"speaker":"المذيعة","language":"en","translation":"أهلًا."},
                     {"start":16,"end":14,"speaker":"الضيف","language":"en","translation":"شكرًا لاستضافتي."},
                     {"start":20,"end":23,"speaker":"","language":"fr","translation":"إلى اللقاء."}]}
        """)
    }

    func testADescriptionMadeBeforeTranslationHasNoDialogue() throws {
        let video = try VideoDescription.decode(Data(serverJSON.utf8))
        XCTAssertNil(video.dialogue)
        XCTAssertTrue(AudioDescription.dialogueCues(video).isEmpty)
        XCTAssertFalse(VideoReaderBlocks.blocks(video, arabic: true).contains { $0.text == "الحوار مترجمًا" })
    }

    func testTranslatedLinesNameTheSpeakerOnlyWhenItChanges() throws {
        let video = try VideoDescription.decode(Data(dialogueJSON.utf8))
        let lines = AudioDescription.dialogueCues(video)
        XCTAssertEqual(lines.map(\.start), [5, 12, 16, 20])
        XCTAssertEqual(lines.map(\.text), ["المذيعة: أهلًا.", "مرحبًا بكم.", "الضيف: شكرًا لاستضافتي.", "إلى اللقاء."])
        // A line that ends before it starts ends where it starts.
        XCTAssertEqual(lines[2].end, 16)
        XCTAssertEqual(try VideoDescription.decode(video.encoded()), video)
        let blocks = VideoReaderBlocks.blocks(video, arabic: true)
        XCTAssertTrue(blocks.contains { $0.isHeading && $0.text == "الحوار مترجمًا" })
        XCTAssertTrue(blocks.contains { $0.text == "0:16: الضيف: شكرًا لاستضافتي." })
    }

    func testTheTranslationIsBrowsedByChapterLikeTheDescription() throws {
        var video = try VideoDescription.decode(Data(dialogueJSON.utf8))
        video.dialogue?.append(.init(start: 720, end: 724, speaker: "الضيف", language: "en", translation: "هذا لذيذ."))
        XCTAssertEqual(video.dialogue(in: video.chapters[0]).count, 4)
        XCTAssertEqual(video.dialogue(in: video.chapters[1]).map(\.translation), ["هذا لذيذ."])
        let blocks = VideoReaderBlocks.translation(video, arabic: true)
        XCTAssertEqual(blocks.filter(\.isHeading).map(\.text), ["الترجمة: درس الطبخ", "0:00 المكونات", "11:40 الطبخ"])
        XCTAssertEqual(blocks.last?.text, "12:00: الضيف: هذا لذيذ.")
        XCTAssertEqual(blocks.filter { !$0.isHeading }.count, 5, "every line, none lost")
    }

    func testALineIsStillSaidJustAfterItEndsButNotLater() throws {
        let lines = AudioDescription.dialogueCues(try VideoDescription.decode(Data(dialogueJSON.utf8)))
        XCTAssertEqual(AudioDescription.nextDialogue(at: 0, in: lines), 0)
        XCTAssertEqual(AudioDescription.nextDialogue(at: 10, in: lines), 0)   // ended at 8, within the grace
        XCTAssertEqual(AudioDescription.nextDialogue(at: 11, in: lines), 1)
        XCTAssertEqual(AudioDescription.nextDialogue(at: 30, in: lines), 4)
    }

    func testDescriptionsAreFittedIntoThePausesBetweenLines() {
        let short = "باب يُفتح."
        let long = String(repeating: "رجل يمشي في شارع مزدحم. ", count: 4)
        XCTAssertTrue(AudioDescription.fitsBefore(short, now: 10, nextLineStart: nil))
        XCTAssertTrue(AudioDescription.fitsBefore(short, now: 10, nextLineStart: 12))
        XCTAssertFalse(AudioDescription.fitsBefore(long, now: 10, nextLineStart: 12))
        XCTAssertTrue(AudioDescription.fitsBefore(long, now: 10, nextLineStart: 30))
        // A line already under way does not hold the description back.
        XCTAssertTrue(AudioDescription.fitsBefore(long, now: 10, nextLineStart: 9))
    }

    func testAShortQuietGetsTheFewWordsAndALineIsNeverTalkedOver() {
        let long = String(repeating: "رجل يمشي في شارع مزدحم ويحمل حقيبة. ", count: 3)
        let cue = DescriptionCue(time: 10, text: long, nearSpeech: false, brief: "رجل يمشي بحقيبة.")
        // Plenty of quiet: the whole description.
        XCTAssertEqual(AudioDescription.fitted(cue, quiet: 60, beforeLine: .infinity, waited: 0), long)
        // People speak in three seconds: the few words.
        XCTAssertEqual(AudioDescription.fitted(cue, quiet: 3, beforeLine: .infinity, waited: 0), "رجل يمشي بحقيبة.")
        // People are talking: wait, then the few words under them.
        XCTAssertNil(AudioDescription.fitted(cue, quiet: 0, beforeLine: .infinity, waited: 2))
        XCTAssertEqual(AudioDescription.fitted(cue, quiet: 0, beforeLine: .infinity, waited: 7), "رجل يمشي بحقيبة.")
        // A translated line is about to start: never over it, however long the wait.
        XCTAssertNil(AudioDescription.fitted(cue, quiet: 0, beforeLine: 0.5, waited: 30))
    }

    func testSpeechTurnsWithAnEndMarkTheQuiet() throws {
        var video = try VideoDescription.decode(Data(serverJSON.utf8))
        XCTAssertTrue(AudioDescription.speechSpans(video).isEmpty, "a turn without its end assumes nothing")
        video.speech = [.init(time: 30, end: 40, speaker: "الطاهي", summary: "يشرح.")]
        let spans = AudioDescription.speechSpans(video)
        XCTAssertEqual(AudioDescription.quiet(at: 25, spans: spans), 5)
        XCTAssertEqual(AudioDescription.quiet(at: 35, spans: spans), 0)
        XCTAssertEqual(AudioDescription.quiet(at: 45, spans: spans), .infinity)
    }

    func testEachSceneHasItsFewWords() throws {
        let json = serverJSON.replacingOccurrences(of: #"{"start":10,"end":60,"description":"أرز في وعاء"}"#,
                                                   with: #"{"start":10,"end":60,"description":"أرز أبيض في وعاء زجاجي كبير.","brief":"أرز في وعاء"}"#)
        let cues = AudioDescription.cues(try VideoDescription.decode(Data(json.utf8)), arabic: true)
        XCTAssertEqual(cues[0].brief, "الفصل: المكونات. أرز في وعاء.")
        // Without a brief from the server: the description's first sentence.
        let older = AudioDescription.cues(try VideoDescription.decode(Data(serverJSON.utf8)), arabic: true)
        XCTAssertEqual(older[2].brief, "الفصل: الطبخ. لحم في قدر.")
    }

    func testAShortLineIsSaidALittleFasterButNeverRushed() {
        XCTAssertEqual(AudioDescription.rateFactor("نعم.", start: 10, end: 12), 1)
        let long = String(repeating: "كلمة ", count: 20)
        let factor = AudioDescription.rateFactor(long, start: 10, end: 12)
        XCTAssertGreaterThan(factor, 1)
        XCTAssertLessThanOrEqual(factor, 1.33)
    }

    func testEachChoiceAsksTheServerForOnlyThat() {
        XCTAssertEqual(VideoScope.allCases.map(\.serverMode), ["video", "video_dialogue", "video_translate", "video_summary"])
        XCTAssertEqual(Set(VideoScope.allCases.map(\.keySuffix)).count, 4, "each choice is its own job")
        XCTAssertEqual(VideoScope.describe.keySuffix, "", "descriptions made before the choice are found again")
        XCTAssertEqual(VideoScope.allCases.map(\.describes), [true, true, false, false])
        XCTAssertEqual(VideoScope.allCases.map(\.translates), [false, true, true, false])
        XCTAssertEqual(VideoScope.allCases.map(\.summarizes), [false, false, false, true])
    }

    // MARK: Summaries

    private let summaryJSON = """
    {"language": "ar", "source": "youtube", "title": "درس الادخار", "kind": "محاضرة", "one_line": "كيف تدّخر 20٪ من دخلك.",
     "summary": "", "duration_seconds": 1500, "setting": "", "people": [], "spoken_language": "العربية", "has_speech": true, "chapters": [{"start": 0, "title": "البداية", "description": ""}],
     "scenes": [], "on_screen_text": [{"time": 5, "text": "قاعدة 50/30/20"}], "speech": [], "dialogue": [],
     "key_points": [{"time": 30, "text": "ادّخر أولًا ثم أنفق.", "kind": "idea"}],
     "quotes": [{"time": 40, "speaker": "المحاضر", "text": "ادفع لنفسك أولًا."}],
     "digest": {"options": {"length": "short", "format": "points", "focus": "steps", "custom": "", "language": "ar",
                            "quotes": true, "simple": false},
                "headline": "خطة ادخار بسيطة.", "overview": "فكرة أولى.\\n\\nفكرة ثانية.",
                "points": [{"time": 30, "title": "", "text": "افتح حسابًا للادخار."},
                           {"time": null, "title": "", "text": "راجع خطتك كل شهر."}],
                "needs": ["حساب بنكي"], "takeaways": ["الادخار عادة."],
                "quotes": [{"time": 40, "speaker": "المحاضر", "text": "ادفع لنفسك أولًا."}], "word_count": 260},
     "segments_described": 3, "segments_total": 3, "notes": []}
    """

    func testASummaryIsReadWithItsNotesAndIsNotADescription() throws {
        let video = try VideoDescription.decode(Data(summaryJSON.utf8))
        XCTAssertTrue(video.isSummary)
        XCTAssertFalse(video.hasDescription, "text on screen alone does not make a summary a description")
        XCTAssertFalse(video.hasDialogue)
        XCTAssertEqual(video.keyPoints?.count, 1)
        let digest = try XCTUnwrap(video.digest)
        XCTAssertEqual(digest.options.focus, .steps)
        XCTAssertTrue(digest.options.showTimes, "times are shown unless the person hid them")
        XCTAssertEqual(digest.points.map(\.time), [30, nil])
        XCTAssertEqual(digest.paragraphs, ["فكرة أولى.", "فكرة ثانية."])
        XCTAssertEqual(digest.listeningMinutes, 2)
        // Kept on the phone and opened again unchanged.
        XCTAssertEqual(try VideoDescription.decode(video.encoded()), video)
        // Descriptions made before summaries existed open as before.
        XCTAssertFalse(try VideoDescription.decode(Data(serverJSON.utf8)).isSummary)
    }

    func testTheSummaryReadsTheSameOnScreenInTheReaderAndWhenShared() throws {
        var video = try VideoDescription.decode(Data(summaryJSON.utf8))
        let sections = VideoSummaryContent.sections(video, arabic: true)
        XCTAssertEqual(sections.map(\.title), ["الملخص", "ما تحتاجه", "الخطوات", "الخلاصة", "اقتباسات", "الفصول"])
        XCTAssertTrue(sections[2].numbered, "steps are numbered")
        let text = VideoSummaryContent.plainText(video, title: "درس الادخار", arabic: true)
        XCTAssertTrue(text.contains("1. 0:30 افتح حسابًا للادخار."))
        XCTAssertTrue(text.contains("2. راجع خطتك كل شهر."), "a point without a time has none")
        XCTAssertTrue(text.contains("• 0:40 المحاضر: «ادفع لنفسك أولًا.»"))
        let blocks = VideoSummaryContent.readerBlocks(video, title: "درس الادخار", arabic: true)
        XCTAssertEqual(blocks.first?.text, "درس الادخار")
        XCTAssertEqual(blocks.filter(\.isHeading).count, 7)
        // Times hidden: none written, and VoiceOver says the point before its time when shown.
        video.digest?.options.showTimes = false
        XCTAssertTrue(VideoSummaryContent.plainText(video, title: "t", arabic: true).contains("1. افتح حسابًا للادخار."))
        let line = VideoSummaryContent.Line(time: 65, text: "نقطة")
        XCTAssertEqual(VideoSummaryContent.spoken(line, times: true, arabic: true), "نقطة، الدقيقة 1 والثانية 5")
        XCTAssertEqual(VideoSummaryContent.spoken(line, times: false, arabic: true), "نقطة")
    }

    func testSummaryOptionsAreKeptAndSentTidy() throws {
        var options = VideoSummaryOptions()
        options.length = .long
        options.custom = "  فقط\n النصائح  " + String(repeating: "س", count: 400)
        let sent = options.request(appLanguage: "en")
        XCTAssertEqual(sent.language, "en", "the app's language unless another is chosen")
        XCTAssertTrue(sent.custom.hasPrefix("فقط النصائح "))
        XCTAssertEqual(sent.custom.count, 300)
        // Options saved by an earlier build, with fields missing, still open.
        let old = try JSONDecoder().decode(VideoSummaryOptions.self, from: Data(#"{"length": "short"}"#.utf8))
        XCTAssertEqual(old.length, .short)
        XCTAssertEqual(old.format, .points)
        // Showing or hiding times never asks the server to write it again.
        var shown = sent
        shown.showTimes = false
        XCTAssertTrue(VideoRunner.sameSummaryRequest(sent, shown))
        shown.format = .timeline
        XCTAssertFalse(VideoRunner.sameSummaryRequest(sent, shown))
    }

    func testASummaryUnderWayKeepsItsOptionsAcrossARestart() {
        VideoPending.clear()
        var pending = VideoPending(key: "video-abc-summary", title: "درس")
        pending.scope = .summarize
        var options = VideoSummaryOptions()
        options.format = .timeline
        pending.summaryOptions = options
        pending.save()
        XCTAssertEqual(VideoPending.load()?.summaryOptions?.format, .timeline)
        XCTAssertEqual(VideoPending.load()?.wanted, .summarize)
        VideoPending.clear()
    }

    func testATranslationOnlyResultHasNothingToDescribe() throws {
        var video = try VideoDescription.decode(Data(dialogueJSON.utf8))
        XCTAssertTrue(video.hasDescription && video.hasDialogue)
        video.scenes = []
        video.onScreenText = []
        XCTAssertFalse(video.hasDescription)
        XCTAssertFalse(try VideoDescription.decode(Data(serverJSON.utf8)).hasDialogue)
    }

    func testAVideoUnderWayIsKeptAcrossARestart() {
        VideoPending.clear()
        var pending = VideoPending(key: "video-abc", title: "رحلة", originalName: "original-1.mov")
        pending.save()
        XCTAssertEqual(VideoPending.load(), pending)
        pending.compressed = true
        pending.jobID = String(repeating: "a", count: 32)
        pending.save()
        XCTAssertEqual(VideoPending.load()?.jobID, pending.jobID)
        XCTAssertEqual(VideoPending.load()?.wanted, .describe, "translation is off unless asked for")
        // A video started on build 36 with its translation switch on.
        pending.translate = true
        pending.save()
        XCTAssertEqual(VideoPending.load()?.wanted, .both)
        pending.scope = .translate
        pending.save()
        XCTAssertEqual(VideoPending.load()?.wanted, .translate)
        VideoPending.clear()
        XCTAssertNil(VideoPending.load())
    }
}
