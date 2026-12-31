import SwiftUI

/// Turns a lesson into something to listen to: with pauses to answer in your head, or hands-free, answering aloud.
enum AudioLesson {
    static func steps(words: [VocabularyWord], english voice: String, spoken: Bool) -> [LongPlayer.Step] {
        var steps: [LongPlayer.Step] = []
        for (line, word) in words.enumerated() {
            func say(_ text: String, _ voice: String, _ style: String) { if !text.isEmpty { steps.append(.init(kind: .say(text: text, voice: voice, style: style), line: line)) } }
            let style = word.english.split(separator: " ").count <= 3 ? "word" : "normal"
            say(word.arabic, "arabic-guide", "normal")
            if spoken {
                say(word.english, voice, style)
                steps.append(.init(kind: .answer(expected: word.english), line: line))
            } else {
                steps.append(.init(kind: .wait(2.2), line: line))
            }
            say(word.english, voice, style)
            if !spoken { steps.append(.init(kind: .wait(1.2), line: line)); say(word.english, voice, style) }
            say(word.example, voice, "normal")
            say(word.exampleArabic, "arabic-guide", "normal")
            if spoken, (3...10).contains(word.example.split(separator: " ").count) {
                say(word.example, voice, "slow")
                steps.append(.init(kind: .answer(expected: word.example), line: line))
            }
        }
        return steps
    }
}

/// Audio lessons for a locked phone, the car, or no hands at all.
struct AudioLessonsView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var player = LongPlayer.shared
    @AppStorage("audioLesson.spoken") private var spoken = false
    @State private var lessons: [Lesson] = []
    @State private var due: [VocabularyWord] = []
    @State private var extra: [LibraryStore.WordSet] = []
    @State private var car = false
    @State private var problem: String?

    var body: some View {
        List {
            Section {
                Toggle(LE("بلا لمس: أجيب بصوتي", "Hands-free: I answer aloud"), isOn: $spoken)
                Button(LE("وضع السيارة", "Car mode"), systemImage: "car.fill") { car = true }
                if let problem { Text(problem) }
            } footer: {
                Text(spoken
                     ? LE("تسمع المعنى والكلمة، ثم نغمة قصيرة تعني: تكلّم. تسمع بعدها إن أصبت.", "You hear the meaning and the word, then a short tone that means: speak. Then you hear whether you got it.")
                     : LE("تسمع المعنى، ولك ثانيتان لتتذكر الكلمة قبل أن تسمعها. يعمل والهاتف مقفل.", "You hear the meaning and have two seconds to recall the word before it is said. Works with the phone locked."))
            }
            if player.isPlaying { Section(LE("يعمل الآن", "Now playing")) { NowPlayingControls() } }
            Section {
                if !due.isEmpty { button(LfE("كلمات المراجعة المستحقة: %@", "Words due for review: %@", "\(due.count)"), words: due, id: "audio-due") }
                ForEach(lessons) { lesson in button(LE(lesson.titleAr, lesson.titleEn), words: lesson.vocabulary, id: "audio-" + lesson.id) }
            }
            if !extra.isEmpty {
                Section(LE("من المفردات الأكثر استخدامًا", "From the most-used words")) {
                    ForEach(extra) { set in button(set.words.prefix(3).map(\.w).joined(separator: ", ") + "…", words: set.words.map(\.vocabulary), id: "audio-" + set.id) }
                }
            }
        }
        .diagnosticsScreen("AudioLessons")
        .navigationTitle(LE("دروس والهاتف مقفل", "Lessons with the phone locked"))
        .fullScreenCover(isPresented: $car) { CarModeView { playNext() } }
        .accessibilityAction(.magicTap) { player.isPlaying ? player.toggle() : playNext() }
        .task {
            due = Array(await container.vocabularyRepository.dueCards(on: .now).prefix(20).map(\.word))
            let progress = await container.progressRepository.snapshot()
            let all = (try? await container.courseRepository.catalog())?.levels.first { $0.level == session.selectedLevel }?.units.flatMap(\.lessons) ?? []
            // What comes next first, then what was learned, newest first.
            lessons = Array(all.filter { progress.lessons[$0.id]?.completedAt == nil }.prefix(5)) + all.filter { progress.lessons[$0.id]?.completedAt != nil }.reversed()
            let level = session.selectedLevel == .a0 ? "A1" : session.selectedLevel.rawValue
            // The next sets not yet studied or heard.
            extra = Array(await LibraryStore.shared.wordSets().filter { set in
                set.words[0].l == level && [set.id, "audio-" + set.id].allSatisfy { progress.knowledgeStates[LibraryBookmarks.knowledgeID($0)] == nil }
            }.prefix(5))
        }
    }

    private func button(_ title: String, words: [VocabularyWord], id: String) -> some View {
        Button { start(words, title: title, id: id) } label: {
            LibraryRow(title: title, detail: LfE("%@ كلمات", "%@ words", "\(words.count)"), icon: player.isPlaying && player.sourceID == id ? "speaker.wave.3.fill" : "play.circle.fill")
        }
    }

    private func playNext() {
        if !due.isEmpty { start(due, title: LE("كلمات المراجعة", "Review words"), id: "audio-due") }
        else if let next = lessons.first { start(next.vocabulary, title: LE(next.titleAr, next.titleEn), id: "audio-" + next.id) }
    }

    private func start(_ words: [VocabularyWord], title: String, id: String) {
        problem = nil
        Task {
            if spoken, !(await VoiceAnswer.permitted()) {
                problem = LE("اسمح للتطبيق بالميكروفون والتعرف على الكلام من إعدادات الآيفون.", "Allow the microphone and speech recognition in iPhone Settings.")
                return
            }
            let voice = NaturalVoicePreferences.voice(for: settings.accentVariant == .british ? "en-GB" : "en-US")
            player.onFinish = {
                Task {
                    // Hearing words isn't a result, so it doesn't count as a perfect score.
                    await container.progressRepository.recordKnowledge(itemID: LibraryBookmarks.knowledgeID(id), score: 1, at: .now)
                    await container.practiced("audio-lessons", title: title, domain: .listening, score: nil, minutes: max(2, words.count / 2))
                }
            }
            player.play(AudioLesson.steps(words: words, english: voice, spoken: spoken), title: title, sourceID: id)
        }
    }
}

struct NowPlayingControls: View {
    @ObservedObject private var player = LongPlayer.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(player.title).font(.headline)
            if let answer = player.lastAnswer { Text(answer.right ? LE("آخر إجابة: صحيحة", "Last answer: right") : LfE("سمعتُ: %@", "I heard: %@", answer.heard.isEmpty ? "—" : answer.heard)) }
            HStack {
                Button(LE("أعد", "Repeat"), systemImage: "gobackward") { player.repeatLine() }
                Spacer()
                Button(player.isPaused ? LE("متابعة", "Resume") : LE("إيقاف مؤقت", "Pause"), systemImage: player.isPaused ? "play.fill" : "pause.fill") { player.toggle() }
                Spacer()
                Button(LE("التالي", "Next"), systemImage: "goforward") { player.nextLine() }
            }
            .buttonStyle(.bordered)
            Menu(player.sleepAt == nil ? LE("مؤقت النوم", "Sleep timer") : LE("مؤقت النوم يعمل", "Sleep timer is on")) {
                ForEach([15, 30, 45], id: \.self) { minutes in Button(LfE("بعد %@ دقيقة", "After %@ minutes", "\(minutes)")) { player.sleep(after: minutes) } }
                Button(LE("إلغاء المؤقت", "Cancel timer")) { player.sleep(after: nil) }
            }
            Button(LE("إنهاء", "Stop"), role: .destructive) { player.stop() }
        }
    }
}

/// Four huge buttons and nothing to read. The screen stays on.
struct CarModeView: View {
    let startNext: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = LongPlayer.shared

    var body: some View {
        VStack(spacing: 14) {
            big(player.isPlaying && !player.isPaused ? LE("إيقاف", "Pause") : LE("تشغيل", "Play"), player.isPlaying && !player.isPaused ? "pause.fill" : "play.fill", AppTheme.brand) {
                player.isPlaying ? player.toggle() : startNext()
            }
            HStack(spacing: 14) {
                big(LE("أعد", "Repeat"), "gobackward", AppTheme.accentTeal) { player.repeatLine() }
                big(LE("التالي", "Next"), "goforward", AppTheme.brandSecondary) { player.nextLine() }
            }
            Button { dismiss() } label: { Text(LE("إغلاق وضع السيارة", "Close car mode")).font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 64) }.buttonStyle(.bordered)
        }
        .padding()
        .accessibilityAction(.magicTap) { player.isPlaying ? player.toggle() : startNext() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func big(_ title: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 60, weight: .bold)).accessibilityHidden(true)
                Text(title).font(.largeTitle.bold())
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(color, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// Downloads every natural voice of a level, so it works with no internet at all.
@MainActor
final class LevelDownloader: ObservableObject {
    static let shared = LevelDownloader()
    @Published private(set) var level: String?
    @Published private(set) var done = 0
    @Published private(set) var total = 0
    @Published private(set) var failed = 0
    private var task: Task<Void, Never>?

    static func isComplete(_ level: String) -> Bool { UserDefaults.standard.bool(forKey: "offline.level.\(level)") }

    func start(_ course: CourseLevel, podcasts: [LibraryPiece], accent: AccentVariant) {
        guard level == nil else { return }
        let voice = NaturalVoicePreferences.voice(for: accent == .british ? "en-GB" : "en-US")
        var seen = Set<String>()
        var clips: [(text: String, voice: String, style: String)] = []
        func add(_ text: String, _ voice: String, _ style: String? = nil) {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 600, seen.insert(voice + text + (style ?? "")).inserted, style != nil || !SpokenEnglish.hasArabic(text) else { return }
            clips.append((text, voice, style ?? NaturalVoicePreferences.style(for: text, rate: 0.45)))
        }
        for lesson in course.units.flatMap(\.lessons) {
            lesson.vocabulary.forEach { add($0.english, voice); add($0.example, voice) }
            ExerciseSynthesizer.sequence(for: lesson).forEach { if let text = $0.speechText { add(text, voice) } }
        }
        for piece in podcasts { piece.lines.forEach { add($0.text, $0.voice, $0.voice == "narrator" ? "story" : "dialogue") } }
        let name = course.level.rawValue
        level = name; total = clips.count; done = 0; failed = 0
        task = Task {
            // Three at a time: quick, without crowding the server or the connection.
            await withTaskGroup(of: Bool.self) { group in
                var next = 0
                func feed() {
                    guard next < clips.count, !Task.isCancelled else { return }
                    let clip = clips[next]
                    next += 1
                    group.addTask { await NaturalVoiceStore.shared.clip(text: clip.text, voice: clip.voice, style: clip.style) != nil }
                }
                for _ in 0..<3 { feed() }
                for await ok in group {
                    done += 1
                    if !ok { failed += 1 }
                    feed()
                }
            }
            if !Task.isCancelled {
                UserDefaults.standard.set(failed == 0, forKey: "offline.level.\(name)")
                AccessibilityNotification.Announcement(failed == 0 ? LfE("اكتمل تنزيل المستوى %@", "Level %@ is downloaded", name)
                                                       : LfE("تعذر تنزيل %@ من الأصوات. أعد المحاولة لاحقًا لإكمالها.", "%@ voices could not be downloaded. Try again later to finish.", "\(failed)")).post()
            }
            level = nil
        }
    }

    func cancel() { task?.cancel(); task = nil; level = nil }
}

struct OfflineLevelsView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var downloader = LevelDownloader.shared
    @State private var catalog: CourseCatalog?
    @State private var podcasts: [LibraryPiece] = []

    var body: some View {
        List {
            Section {
                ForEach(catalog?.levels ?? []) { course in
                    if downloader.level == course.level.rawValue {
                        ProgressView(value: Double(downloader.done), total: Double(max(1, downloader.total))) { Text(LfE("تنزيل المستوى %@", "Downloading level %@", course.level.rawValue)) }
                            .accessibilityValue(LfE("%@ من %@", "%@ of %@", "\(downloader.done)", "\(downloader.total)"))
                        Button(LE("إيقاف التنزيل", "Stop download"), role: .destructive) { downloader.cancel() }
                    } else {
                        Button { downloader.start(course, podcasts: podcasts.filter { $0.level == course.level.rawValue }, accent: settings.accentVariant) } label: {
                            LibraryRow(title: LfE("المستوى %@", "Level %@", course.level.rawValue), detail: LE("الدروس وحلقات البودكاست", "Lessons and podcasts"), icon: "arrow.down.circle", done: LevelDownloader.isComplete(course.level.rawValue))
                        }
                        .disabled(downloader.level != nil)
                    }
                }
            } footer: {
                Text(LE("الدروس نفسها داخل التطبيق دائمًا. ما يُنزَّل هنا هو الأصوات الطبيعية. اترك التطبيق مفتوحًا حتى يكتمل، ويفضَّل الاتصال بالواي فاي.",
                        "Lessons are always in the app; this downloads their natural voices. Keep the app open until it finishes, preferably on Wi-Fi."))
            }
        }
        .diagnosticsScreen("Offline")
        .navigationTitle(LE("مستوى كامل دون إنترنت", "A full level offline"))
        .task {
            catalog = try? await container.courseRepository.catalog()
            podcasts = await LibraryStore.shared.podcasts()
        }
    }
}
