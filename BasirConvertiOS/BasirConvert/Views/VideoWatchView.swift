import AVFoundation
import AVKit
import SwiftUI
import WebKit

/// The player under "Watch with description": the video kept on the phone,
/// or a YouTube video in YouTube's own embedded player.
@MainActor
protocol DescribedPlayer: AnyObject {
    func currentTime() async -> Double?
    func play()
    func pause()
    func seek(to seconds: Double)
    func setVolume(_ volume: Float)
}

@MainActor
final class LocalVideoPlayer: DescribedPlayer {
    let player: AVPlayer

    init(url: URL) { player = AVPlayer(url: url) }

    func currentTime() async -> Double? {
        let seconds = CMTimeGetSeconds(player.currentTime())
        return seconds.isFinite ? seconds : nil
    }
    func play() { player.play() }
    func pause() { player.pause() }
    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    func setVolume(_ volume: Float) { player.volume = volume }
}

@MainActor
final class YouTubeVideoPlayer: NSObject, DescribedPlayer, WKScriptMessageHandler {
    let webView: WKWebView
    var onReady: (() -> Void)?
    var onError: ((Int) -> Void)?

    init(pageURL: URL) {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let controller = WKUserContentController()
        configuration.userContentController = controller
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        controller.add(WeakMessageHandler(self), name: "basir")
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.load(URLRequest(url: pageURL))
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let event = body["event"] as? String else { return }
        switch event {
        case "ready": onReady?()
        case "error": onError?((body["code"] as? Int) ?? 0)
        default: break
        }
    }

    func currentTime() async -> Double? {
        let value = try? await webView.evaluateJavaScript("player && player.getCurrentTime ? player.getCurrentTime() : -1")
        guard let seconds = (value as? NSNumber)?.doubleValue, seconds >= 0 else { return nil }
        return seconds
    }
    func play() { webView.evaluateJavaScript("player && player.playVideo()", completionHandler: nil) }
    func pause() { webView.evaluateJavaScript("player && player.pauseVideo()", completionHandler: nil) }
    func seek(to seconds: Double) {
        webView.evaluateJavaScript("player && player.seekTo(\(max(0, seconds)), true)", completionHandler: nil)
    }
    func setVolume(_ volume: Float) {
        webView.evaluateJavaScript("player && player.setVolume(\(Int(volume * 100)))", completionHandler: nil)
    }
}

/// WKUserContentController keeps its handlers alive; this breaks the cycle.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

/// What the video does while a description or a translated line is said.
enum VideoSoundMode: String, CaseIterable, Identifiable {
    case lower, full, pause
    var id: String { rawValue }
}

/// Says each description at its moment and translates the dialogue live.
///
/// Translated lines are said as they are spoken, over the video turned down
/// (or at full volume, or with the video paused, as the person chooses), in a
/// voice of their own, or by VoiceOver, a little faster when a line is short so
/// it ends with the line. Descriptions are fitted into the quiet: the whole
/// description between people's words, the scene in a few words when the gap
/// is short, and never over a translated line. The video's sound glides down
/// and back up instead of jumping. Play and Pause follow the person: nothing
/// restarts a video they paused.
@MainActor
final class DescribedWatchController: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var current: String = ""
    @Published private(set) var subtitle: String = ""
    /// What the person asked for: playing or paused.
    @Published private(set) var playing = false
    @Published var describing = true {
        didSet { if !describing, speakingKind == .description { stopSpeaking() } }
    }
    /// The video during a description: turned down (the default), full, or paused.
    @Published var descriptionMode = VideoSoundMode(rawValue: UserDefaults.standard.string(forKey: "video_watch_description_mode") ?? "") ?? .lower {
        didSet { UserDefaults.standard.set(descriptionMode.rawValue, forKey: "video_watch_description_mode") }
    }
    @Published var translating = UserDefaults.standard.object(forKey: "video_watch_translate") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(translating, forKey: "video_watch_translate")
            if !translating, speakingKind == .dialogue { stopSpeaking() }
        }
    }
    @Published var dialogueMode = VideoSoundMode(rawValue: UserDefaults.standard.string(forKey: "video_watch_dialogue_mode") ?? "") ?? .lower {
        didSet { UserDefaults.standard.set(dialogueMode.rawValue, forKey: "video_watch_dialogue_mode") }
    }
    /// Read by VoiceOver (its voice and speed) rather than Basir's own voices.
    @Published var useScreenReader = UserDefaults.standard.object(forKey: "video_watch_screen_reader") as? Bool
        ?? UIAccessibility.isVoiceOverRunning {
        didSet { UserDefaults.standard.set(useScreenReader, forKey: "video_watch_screen_reader") }
    }

    @Published var originalVolume: Double = UserDefaults.standard.object(forKey: "video_original_volume") as? Double ?? 1 {
        didSet { UserDefaults.standard.set(originalVolume, forKey: "video_original_volume"); setVolume(Float(originalVolume)) }
    }
    @Published var narrationVolume: Double = UserDefaults.standard.object(forKey: "video_narration_volume") as? Double ?? 1 {
        didSet { UserDefaults.standard.set(narrationVolume, forKey: "video_narration_volume") }
    }
    let cues: [DescriptionCue]
    let lines: [DialogueCue]
    /// When people speak (from newer descriptions): descriptions keep out of it.
    let spans: [SpeechSpan]
    let player: DescribedPlayer
    private let arabic: Bool
    private let speech = AVSpeechSynthesizer()
    private let descriptionVoice: AVSpeechSynthesisVoice?
    private let dialogueVoice: AVSpeechSynthesisVoice?
    private var nextCue = 0
    private var nextLine = 0
    private var lastTime: Double = 0
    private var ticker: Task<Void, Never>?
    /// The video is held still until what is being said ends.
    private var holding = false
    private enum Kind { case description, dialogue }
    private var speakingKind: Kind?
    private var lastSaid: (text: String, kind: Kind)?
    private var announcementDeadline: Date?
    /// The utterance being said: a late "finished" from an earlier one is ignored.
    private var utteranceID: ObjectIdentifier?
    /// When Basir last started speaking over the playing video.
    private var spokeAt: Date?
    /// The video's sound as last set, and the glide toward a new level.
    private var volume: Float = 1
    private var glide: Task<Void, Never>?

    var hasDescription: Bool { !cues.isEmpty }
    var hasDialogue: Bool { !lines.isEmpty }

    init(cues: [DescriptionCue], lines: [DialogueCue], spans: [SpeechSpan] = [], player: DescribedPlayer, arabic: Bool) {
        self.cues = cues
        self.lines = lines
        self.spans = spans
        self.player = player
        self.arabic = arabic
        // Two different voices, so a translated line is never mistaken for a description.
        let language = arabic ? "ar" : "en"
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) }
            .sorted { $0.quality.rawValue > $1.quality.rawValue }
        descriptionVoice = voices.first ?? AVSpeechSynthesisVoice(language: arabic ? "ar-SA" : "en-US")
        dialogueVoice = voices.first { $0.identifier != voices.first?.identifier && $0.gender != voices.first?.gender }
            ?? voices.dropFirst().first ?? descriptionVoice
        super.init()
        speech.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(announcementFinished),
                                               name: UIAccessibility.announcementDidFinishNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(audioInterrupted),
                                               name: AVAudioSession.interruptionNotification, object: nil)
    }

    func start() {
        // Mixed with others: Basir's voice must never stop the video, and a
        // YouTube video plays in another process, which a non-mixing session interrupts.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
    }

    func stop() {
        ticker?.cancel()
        stopSpeaking()
        player.pause()
        playing = false
    }

    func togglePlay() {
        if playing {
            playing = false
            player.pause()
            if speech.isSpeaking { speech.pauseSpeaking(at: .word) }
        } else {
            playing = true
            if speech.isPaused { speech.continueSpeaking() }
            // While something holds the video, it plays when that ends.
            if !(holding && isBusy) {
                holding = false
                setVolume(isBusy ? volumeWhileSpeaking() : Float(originalVolume))
                player.play()
            }
        }
    }

    func jump(by seconds: Double) {
        Task {
            let now = await player.currentTime() ?? lastTime
            seek(to: now + seconds)
        }
    }

    func previousDescription() {
        Task {
            let now = await player.currentTime() ?? lastTime
            let index = (AudioDescription.currentIndex(at: now - 2, in: cues) ?? 0)
            seek(to: Double(cues.indices.contains(index) ? cues[index].time : 0))
        }
    }

    func nextDescription() {
        Task {
            let now = await player.currentTime() ?? lastTime
            let index = AudioDescription.nextIndex(at: now + 1, in: cues)
            if cues.indices.contains(index) { seek(to: Double(cues[index].time)) }
        }
    }

    /// Back to the translated line before the one just said, which is said again.
    func previousTranslatedLine() {
        Task {
            let now = await player.currentTime() ?? lastTime
            let index = lines.lastIndex { $0.start < now - 2 } ?? 0
            if lines.indices.contains(index) { seek(to: lines[index].start) }
        }
    }

    func nextTranslatedLine() {
        Task {
            let now = await player.currentTime() ?? lastTime
            if let index = lines.firstIndex(where: { $0.start > now + 0.5 }) { seek(to: lines[index].start) }
        }
    }

    /// Says again the last description or translated line.
    func repeatLast() {
        guard let last = lastSaid else { return }
        say(last.text, kind: last.kind)
    }

    private func seek(to seconds: Double) {
        stopSpeaking()
        holding = false
        player.seek(to: seconds)
        setVolume(Float(originalVolume))
        if playing { player.play() }
        lastTime = seconds
        nextCue = AudioDescription.nextIndex(at: seconds, in: cues)
        nextLine = AudioDescription.nextDialogue(at: seconds, in: lines)
    }

    private var isBusy: Bool {
        if let deadline = announcementDeadline {
            if Date() < deadline { return true }
            announcementDeadline = nil
            finishedSpeaking()
        }
        return speech.isSpeaking || speech.isPaused
    }

    private func tick() async {
        guard let now = await player.currentTime() else { return }
        // A jump (the player's own controls, or ours) restarts from there.
        if abs(now - lastTime) > 3 {
            nextCue = AudioDescription.nextIndex(at: now, in: cues)
            nextLine = AudioDescription.nextDialogue(at: now, in: lines)
            if isBusy && !holding { stopSpeaking() }
        }
        // Played from the video's own controls: follow it.
        if !playing, !holding, now > lastTime + 0.2 { playing = true }
        // Stopped just as Basir began to speak (the system took the sound away):
        // the person did not pause it, so it plays on.
        if playing, !holding, abs(now - lastTime) < 0.01, let spokeAt, Date().timeIntervalSince(spokeAt) < 4 {
            player.play()
        }
        lastTime = now
        // Lines already over are not worth saying late.
        while lines.indices.contains(nextLine), now > lines[nextLine].end + AudioDescription.dialogueGrace { nextLine += 1 }
        guard playing, !isBusy else { return }

        if translating, lines.indices.contains(nextLine), lines[nextLine].start <= now + 0.15 {
            let line = lines[nextLine]
            nextLine += 1
            subtitle = line.text
            say(line.text, kind: .dialogue,
                rate: AudioDescription.rateFactor(line.text, start: max(now, line.start), end: line.end))
            return
        }
        guard describing, cues.indices.contains(nextCue), Double(cues[nextCue].time) <= now + 0.2 else { return }
        // Only the latest scene is worth describing when several came due while waiting.
        while cues.indices.contains(nextCue + 1), Double(cues[nextCue + 1].time) <= now { nextCue += 1 }
        let cue = cues[nextCue]
        let text: String
        if descriptionMode == .pause {
            // The video waits for the whole description.
            text = cue.text
        } else {
            let upcoming = translating && lines.indices.contains(nextLine) ? lines[nextLine].start : nil
            let beforeLine = upcoming.map { $0 > now - 0.1 ? $0 - now : Double.infinity } ?? .infinity
            let quiet = AudioDescription.quiet(at: now, spans: spans)
            // Nil: people are talking or a line is near; wait (a later scene replaces this one).
            guard let fitted = AudioDescription.fitted(cue, quiet: quiet, beforeLine: beforeLine,
                                                       waited: now - Double(cue.time)) else { return }
            text = fitted
        }
        nextCue += 1
        current = text
        let underSpeech = cue.nearSpeech || AudioDescription.quiet(at: now, spans: spans) < AudioDescription.speakingTime(text)
        say(text, kind: .description, nearSpeech: underSpeech)
    }

    /// The video's sound glides to `target`: quickly down before Basir speaks,
    /// gently back up after, so nothing jumps.
    private func setVolume(_ target: Float, seconds: Double = 0) {
        glide?.cancel()
        guard seconds > 0, abs(target - volume) > 0.02 else {
            volume = target
            player.setVolume(target)
            return
        }
        let from = volume
        let steps = 6
        glide = Task { @MainActor [weak self] in
            for step in 1...steps {
                guard let self, !Task.isCancelled else { return }
                let value = from + (target - from) * Float(step) / Float(steps)
                self.volume = value
                self.player.setVolume(value)
                try? await Task.sleep(nanoseconds: UInt64(seconds / Double(steps) * 1_000_000_000))
            }
        }
    }

    private func volumeWhileSpeaking(nearSpeech: Bool = false) -> Float {
        switch speakingKind {
        case .dialogue: return Float(originalVolume) * (dialogueMode == .full ? 1 : 0.25)
        default: return Float(originalVolume) * (descriptionMode == .full ? 1 : nearSpeech ? 0.2 : 0.35)
        }
    }

    private func say(_ text: String, kind: Kind, nearSpeech: Bool = false, rate: Double = 1) {
        stopSpeaking()
        speakingKind = kind
        lastSaid = (text, kind)
        let pause = (kind == .description ? descriptionMode : dialogueMode) == .pause
        if pause {
            holding = true
            player.pause()
        } else {
            setVolume(volumeWhileSpeaking(nearSpeech: nearSpeech), seconds: 0.15)
            spokeAt = Date()
        }
        if useScreenReader && UIAccessibility.isVoiceOverRunning {
            // VoiceOver's own voice and speed; its finish notice ends the turn.
            announcementDeadline = Date().addingTimeInterval(AudioDescription.speakingTime(text) * 2 + 2)
            UIAccessibility.post(notification: .announcement,
                                 argument: NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: false]))
            return
        }
        let utterance = AVSpeechUtterance(string: SpeechPronunciation.apply(text))
        utterance.volume = Float(narrationVolume)
        utterance.voice = kind == .dialogue ? dialogueVoice : descriptionVoice
        if kind == .dialogue, dialogueVoice?.identifier == descriptionVoice?.identifier {
            utterance.pitchMultiplier = 1.2   // one voice only: still told apart
        }
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate,
                             AVSpeechUtteranceDefaultSpeechRate * (kind == .dialogue ? 1.12 : 1.05) * Float(rate))
        utteranceID = ObjectIdentifier(utterance)
        speech.speak(utterance)
    }

    private func stopSpeaking() {
        speech.stopSpeaking(at: .immediate)
        utteranceID = nil
        announcementDeadline = nil
        speakingKind = nil
    }

    @objc private func audioInterrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
        Task { @MainActor in
            try? AVAudioSession.sharedInstance().setActive(true)
            if self.playing && !self.holding { self.player.play() }
        }
    }

    @objc private func announcementFinished(_ note: Notification) {
        Task { @MainActor in
            guard self.announcementDeadline != nil else { return }
            self.announcementDeadline = nil
            self.finishedSpeaking()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.utteranceID == id else { return }
            self.utteranceID = nil
            self.finishedSpeaking()
        }
    }

    private func finishedSpeaking() {
        speakingKind = nil
        setVolume(Float(originalVolume), seconds: 0.45)
        if holding {
            holding = false
            if playing { player.play() }
        }
    }
}

/// "Watch with description".
struct VideoWatchView: View {
    @EnvironmentObject private var l10n: L10n
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller: DescribedWatchController
    @State private var failure: String?
    @State private var exporting = false
    @State private var exported: URL?
    @State private var exportProgress = ""
    private let exportSource: URL?

    private var local: LocalVideoPlayer? { controller.player as? LocalVideoPlayer }
    private var youtube: YouTubeVideoPlayer? { controller.player as? YouTubeVideoPlayer }

    init(video: VideoDescription, localURL: URL?, youtubePage: URL?, arabic: Bool) {
        exportSource = localURL
        // Made once for the life of the screen (StateObject evaluates this once).
        _controller = StateObject(wrappedValue: {
            // A translation-only video has chapters but nothing to describe.
            let cues = video.hasDescription ? AudioDescription.cues(video, arabic: arabic) : []
            let player: DescribedPlayer = localURL.map { LocalVideoPlayer(url: $0) }
                ?? YouTubeVideoPlayer(pageURL: youtubePage ?? URL(string: "about:blank")!)
            return DescribedWatchController(cues: cues, lines: AudioDescription.dialogueCues(video),
                                            spans: AudioDescription.speechSpans(video), player: player, arabic: arabic)
        }())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BasirSpacing.l) {
                    Group {
                        if let local {
                            VideoPlayer(player: local.player)
                        } else if let youtube {
                            WebPlayerView(webView: youtube.webView)
                        }
                    }
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel(l10n.t("الفيديو", "The video"))

                    if let failure { InlineMessage(text: failure, isError: true) }

                    if controller.hasDescription && controller.describing {
                        VStack(alignment: .leading, spacing: BasirSpacing.s) {
                            Text(l10n.t("الوصف الآن", "Describing now")).font(.headline).accessibilityAddTraits(.isHeader)
                            Text(controller.current.isEmpty ? l10n.t("سيبدأ الوصف مع بداية التشغيل.", "Descriptions start when the video plays.")
                                                            : controller.current)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .glassSurface()
                        .accessibilityElement(children: .combine)
                    }

                    if controller.hasDialogue && controller.translating {
                        VStack(alignment: .leading, spacing: BasirSpacing.s) {
                            Text(l10n.t("الحوار الآن", "Dialogue now")).font(.headline).accessibilityAddTraits(.isHeader)
                            Text(controller.subtitle.isEmpty ? "…" : controller.subtitle)
                                .font(.title3.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .glassSurface()
                        .accessibilityElement(children: .combine)
                    }

                    PrimaryActionButton(title: controller.playing ? l10n.t("إيقاف مؤقت", "Pause") : l10n.t("تشغيل", "Play"),
                                        systemImage: controller.playing ? "pause.fill" : "play.fill") { controller.togglePlay() }
                    AdaptiveStack {
                        CardActionButton(title: l10n.t("رجوع 10 ثوانٍ", "Back 10 seconds"), systemImage: "gobackward.10") { controller.jump(by: -10) }
                        CardActionButton(title: l10n.t("تقديم 10 ثوانٍ", "Forward 10 seconds"), systemImage: "goforward.10") { controller.jump(by: 10) }
                    }
                    if controller.hasDescription {
                        AdaptiveStack {
                            CardActionButton(title: l10n.t("الوصف السابق", "Previous description"), systemImage: "backward.end.fill") { controller.previousDescription() }
                            CardActionButton(title: l10n.t("الوصف التالي", "Next description"), systemImage: "forward.end.fill") { controller.nextDescription() }
                        }
                    }
                    if controller.hasDialogue {
                        AdaptiveStack {
                            CardActionButton(title: l10n.t("الجملة السابقة", "Previous line"), systemImage: "text.bubble") { controller.previousTranslatedLine() }
                            CardActionButton(title: l10n.t("الجملة التالية", "Next line"), systemImage: "text.bubble.fill") { controller.nextTranslatedLine() }
                        }
                    }
                    CardActionButton(title: l10n.t("أعد آخر ما قيل", "Repeat the last line"), systemImage: "arrow.counterclockwise") { controller.repeatLast() }

                    if let source = exportSource, controller.hasDescription {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(l10n.t("تصدير الفيديو بوصف صوتي", "Export narrated video")).font(.headline).accessibilityAddTraits(.isHeader)
                            Text(l10n.t("تُثبّت الصورة أثناء كل وصف لحفظ الحوار الأصلي والوصف كاملين. يزداد طول النسخة الناتجة، وتبقى النسخة الأصلية محفوظة.", "The image pauses for each description to preserve both original dialogue and narration. The exported video is longer; the source is preserved."))
                                .font(.subheadline)
                            Button(l10n.t("إنشاء فيديو موصوف", "Create narrated video")) {
                                guard !exporting else { return }
                                if controller.playing { controller.togglePlay() }
                                exporting = true; failure = nil
                                Task {
                                    defer { exporting = false }
                                    do {
                                        exported = try await DescribedVideoExporter.export(source: source, cues: controller.cues) { done, total in
                                            exportProgress = l10n.t("إعداد الوصف \(done) من \(total)", "Rendering description \(done) of \(total)")
                                        }
                                    } catch { failure = l10n.t("تعذر تصدير الفيديو بوصفه الصوتي. بقي الفيديو الأصلي محفوظًا.", "Narrated video export failed. The source video is preserved.") }
                                }
                            }.disabled(exporting)
                            if exporting { ProgressView(exportProgress) }
                            if let exported { ShareLink(item: exported) { Label(l10n.t("مشاركة الفيديو الموصوف", "Share narrated video"), systemImage: "square.and.arrow.up") } }
                        }.glassSurface()
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeading(title: l10n.t("مستويات الصوت", "Audio levels"))
                        Slider(value: $controller.originalVolume, in: 0...1) { Text(l10n.t("صوت الفيديو الأصلي", "Original video audio")) }
                        if !controller.useScreenReader {
                            Slider(value: $controller.narrationVolume, in: 0...1) { Text(l10n.t("صوت الوصف والترجمة", "Description and translation audio")) }
                        }
                    }.glassSurface()

                    // Each has its own controls, shown only when the video has it.
                    if controller.hasDescription {
                        VStack(alignment: .leading, spacing: BasirSpacing.m) {
                            SectionHeading(title: l10n.t("الوصف الصوتي", "Audio description"))
                            Toggle(l10n.t("الوصف", "Description"), isOn: $controller.describing)
                            soundPicker(l10n.t("صوت الفيديو أثناء الوصف", "Video sound during a description"),
                                        selection: $controller.descriptionMode)
                            Text(l10n.t("«منخفض» و«كامل» يُبقيان الفيديو يعمل أثناء الوصف، و«إيقاف مؤقت» يوقفه حتى ينتهي الوصف.",
                                        "“Lower” and “Full” keep the video playing during a description; “Pause” holds it until the description ends."))
                                .font(.footnote)
                                .foregroundStyle(BasirPalette.secondaryText)
                        }
                        .glassSurface()
                    }

                    if controller.hasDialogue {
                        VStack(alignment: .leading, spacing: BasirSpacing.m) {
                            SectionHeading(title: l10n.t("ترجمة الحوار الحية", "Live dialogue translation"))
                            Toggle(l10n.t("الترجمة", "Translation"), isOn: $controller.translating)
                            soundPicker(l10n.t("صوت الفيديو أثناء الترجمة", "Video sound during a translation"),
                                        selection: $controller.dialogueMode)
                            Text(controller.hasDescription
                                 ? l10n.t("تُقال ترجمة كل جملة لحظة قولها بصوت غير صوت الوصف، ولا يُقال الوصف إلا في الفواصل بين الجمل، فلا يتداخلان.",
                                          "Each line's translation is said as it is spoken, in a voice other than the description's; descriptions are said only in the pauses between lines, so they never overlap.")
                                 : l10n.t("تُقال ترجمة كل جملة لحظة قولها.", "Each line's translation is said as it is spoken."))
                                .font(.footnote)
                                .foregroundStyle(BasirPalette.secondaryText)
                        }
                        .glassSurface()
                    }

                    Toggle(l10n.t("القراءة بقارئ الشاشة", "Read with the screen reader"), isOn: $controller.useScreenReader)
                        .glassSurface()
                }
                .appScreenContent()
            }
            .background(BasirPalette.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(l10n.t("إغلاق", "Close")) { controller.stop(); dismiss() }
                }
            }
        }
        .accessibilityAction(.magicTap) { controller.togglePlay() }
        .escapeToDismiss { controller.stop(); dismiss() }
        .onAppear {
            controller.start()
            youtube?.onError = { code in
                failure = [101, 150, 152, 153].contains(code)
                    ? l10n.t("صاحب هذا الفيديو لا يسمح بتشغيله خارج YouTube. ما زال الوصف كاملًا متاحًا في صفحة الوصف.",
                             "This video's owner doesn't allow it to play outside YouTube. The full description is still on the description page.")
                    : l10n.t("تعذّر تشغيل الفيديو.", "The video could not be played.")
            }
        }
        .onDisappear { controller.stop() }
    }
}

extension VideoWatchView {
    private var title: String {
        switch (controller.hasDescription, controller.hasDialogue) {
        case (true, true): return l10n.t("مشاهدة مع الوصف والترجمة", "Watch with description and translation")
        case (false, true): return l10n.t("مشاهدة مع الترجمة", "Watch with translation")
        default: return l10n.t("مشاهدة مع الوصف", "Watch with description")
        }
    }

    private func soundPicker(_ label: String, selection: Binding<VideoSoundMode>) -> some View {
        VStack(alignment: .leading, spacing: BasirSpacing.s) {
            Text(label).font(.subheadline.weight(.semibold))
            Picker(label, selection: selection) {
                Text(l10n.t("منخفض", "Lower")).tag(VideoSoundMode.lower)
                Text(l10n.t("كامل", "Full")).tag(VideoSoundMode.full)
                Text(l10n.t("إيقاف مؤقت", "Pause")).tag(VideoSoundMode.pause)
            }
            .pickerStyle(.segmented)
        }
    }
}

private struct WebPlayerView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) { }
}
