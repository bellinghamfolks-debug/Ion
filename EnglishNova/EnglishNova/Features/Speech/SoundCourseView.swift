import SwiftUI

/// The sounds that are hard for Arabic speakers, one by one: how the mouth makes it, telling it apart by ear, then saying it.
struct SoundCourseView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var lessons: [SoundLesson] = []
    @State private var finished: Set<String> = []

    var body: some View {
        List {
            Section {
                ForEach(lessons) { lesson in
                    NavigationLink { SoundLessonView(lesson: lesson) } label: {
                        LibraryRow(title: lesson.title, detail: lesson.titleAr, icon: "mouth.fill", done: finished.contains(lesson.id))
                    }
                }
            } footer: {
                Text(LE("ابدأ بالأصوات غير الموجودة في العربية، فهي أكثر ما يغيّر المعنى.", "Start with the sounds Arabic doesn't have: they change meaning the most."))
            }
        }
        .diagnosticsScreen("Sounds")
        .navigationTitle(LE("أصوات يصعب نطقها", "Hard sounds"))
        .task {
            lessons = await LibraryStore.shared.sounds()
            finished = await container.finishedLibraryIDs()
        }
    }
}

struct SoundLessonView: View {
    let lesson: SoundLesson

    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var round: [Round] = []
    @State private var position = 0
    @State private var right = 0
    @State private var picked: String?

    struct Round { let pair: SoundLesson.Pair; let answer: String }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SpokenEnglish(lesson.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                InfoCard(title: LE("كيف تنطقه", "How to make it"), systemImage: "mouth.fill") {
                    ForEach(Array(lesson.howAr.enumerated()), id: \.offset) { number, step in SpokenEnglish("\(number + 1). \(step)") }
                    SpokenEnglish(LfE("تأكد: %@", "Check: %@", lesson.testAr)).font(.subheadline)
                }
                InfoCard(title: LE("اسمع الفرق", "Hear the difference"), systemImage: "ear.fill") {
                    ForEach(lesson.pairs) { pair in
                        Button { say(pair.a + ". " + pair.b) } label: {
                            SpokenEnglish("\(pair.a) (\(pair.aAr)) / \(pair.b) (\(pair.bAr))").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(LE("انقر مرتين لسماع الكلمتين", "Double-tap to hear both words"))
                    }
                }
                earTest
                InfoCard(title: LE("الآن قلها", "Now say it"), systemImage: "mic.fill") {
                    ForEach(lesson.words + lesson.sentences + [lesson.twister], id: \.self) { text in
                        NavigationLink { SpeechDrillView(text: text) } label: { SpokenEnglish(text).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("SoundLesson")
        .navigationTitle(lesson.titleAr)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if round.isEmpty { restart() } }
        .onDisappear { textToSpeech.stop() }
    }

    private var earTest: some View {
        InfoCard(title: LE("أي كلمة سمعت؟", "Which word did you hear?"), systemImage: "questionmark.circle.fill") {
            if round.indices.contains(position) {
                let item = round[position]
                Text(LfE("%@ من %@", "%@ of %@", "\(position + 1)", "\(round.count)")).font(.caption)
                Button(LE("شغّل الكلمة", "Play the word"), systemImage: "speaker.wave.2.fill") { say(item.answer) }.buttonStyle(.bordered)
                ForEach([item.pair.a, item.pair.b], id: \.self) { word in
                    Button { answer(word) } label: { SpokenEnglish(word).frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(.bordered)
                        .disabled(picked != nil)
                }
                if let picked {
                    Text(picked == item.answer ? LE("صحيح", "Correct") : LfE("كانت: %@", "It was: %@", item.answer))
                    Button(LE("التالي", "Next")) { next() }.buttonStyle(.borderedProminent)
                }
            } else if !round.isEmpty {
                Text(LfE("ميّزت %@ من %@", "You told apart %@ of %@", "\(right)", "\(round.count)")).font(.headline)
                Button(LE("أعد الاختبار", "Test again")) { restart() }
            }
        }
    }

    private func say(_ text: String) { textToSpeech.speak(text, accent: settings.accentVariant) }

    private func restart() {
        round = (lesson.pairs + lesson.pairs).shuffled().prefix(10).map { Round(pair: $0, answer: Bool.random() ? $0.a : $0.b) }
        position = 0
        right = 0
        picked = nil
    }

    private func answer(_ word: String) {
        picked = word
        let correct = word == round[position].answer
        if correct { right += 1 }
        FeedbackSoundEngine.shared.play(correct ? .correct : .incorrect)
        AccessibilityNotification.Announcement(correct ? LE("صحيح", "Correct") : LfE("كانت: %@", "It was: %@", round[position].answer)).post()
    }

    private func next() {
        picked = nil
        position += 1
        if round.indices.contains(position) { say(round[position].answer) } else {
            let score = Double(right) / Double(max(1, round.count))
            Task { await container.finishedLibrary(lesson.id, title: lesson.titleAr, domain: .listening, level: "A1", score: score, minutes: 4) }
        }
    }
}

/// Stress, tune and rhythm, and how real speech joins words together.
struct RhythmCourseView: View {
    @State private var stress: [StressLesson] = []
    @State private var fast: [FastSpeechLesson] = []

    var body: some View {
        List {
            Section(LE("النبر والنغمة", "Stress and tune")) {
                ForEach(stress) { lesson in
                    NavigationLink { StressLessonView(lesson: lesson) } label: { LibraryRow(title: lesson.title, detail: lesson.titleAr, icon: "waveform.path") }
                }
            }
            Section(LE("الكلام السريع المتصل", "Fast, joined speech")) {
                ForEach(fast) { lesson in
                    NavigationLink { FastSpeechView(lesson: lesson) } label: { LibraryRow(title: lesson.title, detail: lesson.titleAr, icon: "hare.fill") }
                }
            }
        }
        .diagnosticsScreen("Rhythm")
        .navigationTitle(LE("النبر والنغمة والكلام السريع", "Stress, tune and fast speech"))
        .task {
            stress = await LibraryStore.shared.stress()
            fast = await LibraryStore.shared.fastSpeech()
        }
    }
}

struct StressLessonView: View {
    let lesson: StressLesson
    @EnvironmentObject private var container: AppContainer
    @State private var finished = false

    var body: some View {
        List {
            Section { SpokenEnglish(lesson.introAr) }
            ForEach(lesson.items) { item in
                Section {
                    SpokenEnglish(item.stress).font(.title3.bold()).accessibilityLabel(Text(SpokenEnglish.attributed(item.text)))
                    Text(item.ar).foregroundStyle(.secondary)
                    SpokenEnglish(LfE("النغمة: %@", "Tune: %@", item.tune))
                    SpokenEnglish(item.tipAr)
                    ModelVoiceButtons(text: item.text)
                    NavigationLink(LE("قلها وقيّم نطقي", "Say it and check me")) { SpeechDrillView(text: item.text) }
                }
            }
            Section {
                Button(finished ? LE("أنهيت هذا الدرس", "You finished this lesson") : LE("أنهيت الدرس", "I finished the lesson"), systemImage: "checkmark.circle") {
                    finished = true
                    Task { await container.finishedRhythm(lesson.id, minutes: 6) }
                }
                .disabled(finished)
            } footer: { Text(LE("قل جملتين منه على الأقل قبل أن تنهيه.", "Say at least two of its sentences before you finish.")) }
        }
        .navigationTitle(lesson.titleAr)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FastSpeechView: View {
    let lesson: FastSpeechLesson
    @EnvironmentObject private var container: AppContainer
    @State private var heard = 0
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var shown: Set<String> = []
    @State private var typed: [String: String] = [:]

    var body: some View {
        List {
            Section { SpokenEnglish(lesson.introAr) }
            ForEach(lesson.items) { item in
                Section {
                    Button(LE("استمع إليها سريعة", "Hear it fast"), systemImage: "hare.fill") { textToSpeech.speak(item.full, accent: settings.accentVariant, rate: 0.56) }
                    if shown.contains(item.id) {
                        SpokenEnglish(item.full).font(.headline)
                        SpokenEnglish(LfE("تُسمع: %@", "Sounds like: %@", item.fast))
                        Text(item.ar).foregroundStyle(.secondary)
                        SpokenEnglish(item.tipAr)
                        Button(LE("استمع إليها ببطء", "Hear it slowly"), systemImage: "tortoise.fill") { textToSpeech.speak(item.full, accent: settings.accentVariant, rate: 0.32) }
                    } else {
                        TextField(LE("اكتب ما سمعت", "Type what you heard"), text: Binding(get: { typed[item.id] ?? "" }, set: { typed[item.id] = $0 }))
                            .environment(\.layoutDirection, .leftToRight)
                            .textInputAutocapitalization(.sentences)
                            .autocorrectionDisabled()
                            .onSubmit { reveal(item) }
                        Button(LE("تحقّق", "Check")) { reveal(item) }
                    }
                }
            }
        }
        .navigationTitle(lesson.titleAr)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { textToSpeech.stop() }
    }

    private func reveal(_ item: FastSpeechLesson.Item) {
        let answer = typed[item.id] ?? ""
        let right = StringSimilarity.normalized(answer) == StringSimilarity.normalized(item.full)
        guard shown.insert(item.id).inserted else { return }
        if right { heard += 1 }
        if shown.count == lesson.items.count {
            let score = Double(heard) / Double(max(1, lesson.items.count))
            Task { await container.finishedLibrary(lesson.id, title: lesson.titleAr, domain: .listening, level: container.session.selectedLevel.rawValue, score: score, minutes: 6) }
        }
        guard !answer.isEmpty else { return }
        FeedbackSoundEngine.shared.play(right ? .correct : .incorrect)
        AccessibilityNotification.Announcement(right ? LE("صحيح", "Correct") : LfE("الجملة: %@", "The sentence: %@", item.full)).post()
    }
}
