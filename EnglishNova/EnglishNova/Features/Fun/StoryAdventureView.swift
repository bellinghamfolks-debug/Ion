import SwiftUI

/// An interactive audio story: hear a scene in natural voices, then choose what happens next.
struct StoryAdventureView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @StateObject private var narrator = NarrationPlayer()
    @State private var theme: Theme = .mystery
    @State private var scenes: [LiveStoryScene] = []
    @State private var history: [(scene: String, choice: String)] = []
    @State private var loading = false
    @State private var problem: String?
    @State private var showText = false
    @State private var answerRevealed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if scenes.isEmpty && !loading {
                    start
                } else if let scene = scenes.last {
                    sceneView(scene)
                }
                if loading {
                    ProgressView(LE("تُكتب لك المشهد التالي…", "Writing your next scene…")).frame(maxWidth: .infinity)
                }
                if let problem {
                    Text(problem).foregroundStyle(.secondary)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Story")
        .navigationTitle(LE("قصة تفاعلية", "Interactive story"))
        .onDisappear { narrator.stop() }
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(LE("أنت بطل القصة", "You are the hero")).font(.largeTitle.bold())
            Text(LE("تسمع كل مشهد بأصوات طبيعية لكل شخصية، ثم تختار ماذا يحدث بعده. القصة تُكتب لك أنت، بمستواك وكلماتك، ولا تتكرر أبدًا.",
                    "Hear each scene with a natural voice for every character, then choose what happens next. The story is written for you, at your level and with your words, and never repeats."))
                .foregroundStyle(.secondary)
            Picker(LE("نوع القصة", "Story type"), selection: $theme) {
                ForEach(Theme.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            PrimaryButton(title: LE("ابدأ القصة", "Start the story"), systemImage: "book.fill") {
                Task { await next(choice: nil) }
            }
        }
    }

    @ViewBuilder
    private func sceneView(_ scene: LiveStoryScene) -> some View {
        if !scene.title.isEmpty {
            Text(scene.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
        }
        Text(LfE("المشهد %@", "Scene %@", "\(scenes.count)")).foregroundStyle(.secondary)

        HStack {
            Button {
                Task { await narrator.play(scene.lines.map(\.narration)) }
            } label: {
                Label(narrator.isPlaying ? LE("يُروى الآن", "Playing") : LE("استمع للمشهد", "Listen to the scene"),
                      systemImage: "play.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
            }
            .buttonStyle(.borderedProminent)
            if narrator.isPlaying {
                Button {
                    narrator.isPaused ? narrator.resume() : narrator.pause()
                } label: {
                    Label(narrator.isPaused ? LE("متابعة", "Resume") : LE("إيقاف مؤقت", "Pause"),
                          systemImage: narrator.isPaused ? "play.fill" : "pause.fill")
                        .frame(minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)
            }
        }

        DisclosureGroup(LE("نص المشهد", "Scene text"), isExpanded: $showText) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(scene.lines.enumerated()), id: \.offset) { _, line in
                    Text("\(line.speaker): \(line.text)")
                        .environment(\.layoutDirection, .leftToRight)
                }
            }
        }

        if !scene.question.questionEn.isEmpty {
            InfoCard(title: LE("هل فهمت؟", "Did you follow?"), systemImage: "questionmark.circle.fill") {
                Text(scene.question.questionEn).environment(\.layoutDirection, .leftToRight)
                Button(answerRevealed ? scene.question.answer : LE("أظهر الإجابة", "Show the answer")) { answerRevealed = true }
            }
        }

        if !scene.newWords.isEmpty {
            InfoCard(title: LE("كلمات من المشهد", "Words from the scene"), systemImage: "textformat.abc") {
                ForEach(scene.newWords, id: \.self) { word in
                    Button {
                        Task { await narrator.say(word.english, style: "word") }
                    } label: {
                        Label("\(word.english) — \(word.arabic)", systemImage: "speaker.wave.2.fill")
                    }
                }
                Button(LE("أضفها إلى دفتر المفردات", "Add them to my wordbook")) {
                    let words = scene.newWords.map {
                        VocabularyWord(id: "story-\($0.english.lowercased())", english: $0.english, arabic: $0.arabic,
                                       example: "", exampleArabic: "", partOfSpeech: "", phonetic: "")
                    }
                    Task { await container.vocabularyRepository.add(words: words) }
                    AccessibilityNotification.Announcement(LE("أُضيفت الكلمات", "Words added")).post()
                }
            }
        }

        if scene.ended {
            Text(LE("النهاية. أحسنت!", "The end. Well done!")).font(.title2.bold())
            PrimaryButton(title: LE("قصة جديدة", "A new story"), systemImage: "arrow.clockwise") {
                narrator.stop(); scenes = []; history = []
            }
        } else {
            Text(LE("ماذا تختار؟", "What do you choose?")).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            ForEach(scene.choices) { choice in
                Button {
                    Task { await next(choice: choice.textEn) }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(choice.textEn).font(.headline).environment(\.layoutDirection, .leftToRight)
                        if !choice.textAr.isEmpty && !Localizer.shared.isEnglish { Text(choice.textAr).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight, alignment: .leading)
                }
                .buttonStyle(.bordered)
                .disabled(loading)
                .accessibilityIdentifier("story.choice")
            }
        }
    }

    private func next(choice: String?) async {
        narrator.stop()
        if let choice, let last = scenes.last {
            history.append((scene: last.lines.map { "\($0.speaker): \($0.text)" }.joined(separator: "\n"), choice: choice))
        }
        loading = true
        problem = nil
        answerRevealed = false
        let words = await container.vocabularyRepository.allCards().suffix(12).map(\.word.english)
        let result = await FunService.shared.storyScene(theme: theme.rawValue, level: session.selectedLevel.rawValue,
                                                        history: history, words: Array(words))
        loading = false
        switch result {
        case .success(let scene):
            scenes.append(scene)
            if scene.ended { await container.practiced("story-adventure", title: LE("قصة تفاعلية", "Interactive story"), domain: .listening, score: nil, minutes: 10) }
            await narrator.play(scene.lines.map(\.narration))
        case .failure(let error):
            problem = CoachService.message(for: error)
        }
    }

    enum Theme: String, CaseIterable, Identifiable {
        case mystery, adventure, comedy, travel, scifi = "sci-fi", workplace, sport, history, everyday
        var id: String { rawValue }
        var title: String {
            switch self {
            case .mystery: return LE("لغز وتحقيق", "Mystery")
            case .adventure: return LE("مغامرة", "Adventure")
            case .comedy: return LE("كوميديا", "Comedy")
            case .travel: return LE("سفر", "Travel")
            case .scifi: return LE("خيال علمي", "Science fiction")
            case .workplace: return LE("في العمل", "At work")
            case .sport: return LE("رياضة", "Sport")
            case .history: return LE("تاريخ", "History")
            case .everyday: return LE("الحياة اليومية", "Everyday life")
            }
        }
    }
}
