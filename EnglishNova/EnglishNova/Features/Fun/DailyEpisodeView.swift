import SwiftUI

/// Today's personal audio episode: two hosts, a short scene with the learner's
/// own words, their recent mistakes fixed kindly, a fun fact and a quick quiz.
struct DailyEpisodeView: View {
    @EnvironmentObject private var container: AppContainer
    @StateObject private var narrator = NarrationPlayer()
    @State private var episode: DailyEpisode?
    @State private var loading = false
    @State private var problem: String?
    @State private var answers: [String: String] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("حلقتك اليومية", "Your daily episode")).font(.largeTitle.bold())
                Text(LE("بودكاست قصير يُكتب لك كل يوم من كلماتك وأخطائك، بأصوات طبيعية، وينتهي باختبار سريع.",
                        "A short podcast written for you every day from your words and mistakes, in natural voices, ending with a quick quiz."))
                    .foregroundStyle(.secondary)

                if loading {
                    ProgressView(LE("تُحضَّر حلقة اليوم…", "Preparing today's episode…")).frame(maxWidth: .infinity)
                } else if let episode {
                    player(episode)
                    quiz(episode)
                } else {
                    PrimaryButton(title: LE("حضّر حلقة اليوم", "Prepare today's episode"), systemImage: "headphones") {
                        Task { await load(refresh: false) }
                    }
                }
                if let problem { Text(problem).foregroundStyle(.secondary) }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Episode")
        .navigationTitle(LE("حلقتك اليومية", "Daily episode"))
        .onDisappear { narrator.stop() }
    }

    @ViewBuilder
    private func player(_ episode: DailyEpisode) -> some View {
        InfoCard(title: episode.title.isEmpty ? LE("حلقة اليوم", "Today's episode") : episode.title, systemImage: "headphones") {
            if let index = narrator.current {
                let line = episode.lines[index]
                Text("\(line.speaker): \(line.text)")
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
                Text(LfE("المقطع %@ من %@", "Part %@ of %@", "\(index + 1)", "\(episode.lines.count)"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button {
                    if narrator.isPlaying {
                        narrator.isPaused ? narrator.resume() : narrator.pause()
                    } else {
                        Task { await narrator.play(episode.lines.map(\.narration)) }
                    }
                } label: {
                    Label(narrator.isPlaying ? (narrator.isPaused ? LE("متابعة", "Resume") : LE("إيقاف مؤقت", "Pause"))
                                             : LE("تشغيل الحلقة", "Play the episode"),
                          systemImage: narrator.isPlaying && !narrator.isPaused ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.borderedProminent)
                if narrator.isPlaying, let index = narrator.current {
                    Button {
                        Task { await narrator.play(episode.lines.map(\.narration), from: max(0, index - 1)) }
                    } label: {
                        Label(LE("أعد المقطع", "Replay part"), systemImage: "gobackward")
                            .frame(minHeight: AppTheme.minimumTapHeight)
                    }
                    .buttonStyle(.bordered)
                    Button {
                        Task { await narrator.play(episode.lines.map(\.narration), from: min(episode.lines.count - 1, index + 1)) }
                    } label: {
                        Label(LE("التالي", "Next"), systemImage: "goforward")
                            .frame(minHeight: AppTheme.minimumTapHeight)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        DisclosureGroup(LE("نص الحلقة كاملًا", "Full episode text")) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(episode.lines.enumerated()), id: \.offset) { _, line in
                    Text("\(line.speaker): \(line.text)").environment(\.layoutDirection, .leftToRight)
                }
            }
        }
    }

    @ViewBuilder
    private func quiz(_ episode: DailyEpisode) -> some View {
        if !episode.quiz.isEmpty {
            Text(LE("اختبار سريع", "Quick quiz")).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(episode.quiz) { item in
                InfoCard(title: item.question, systemImage: "questionmark.circle.fill") {
                    ForEach(item.choices, id: \.self) { choice in
                        Button {
                            answers[item.id] = choice
                            let right = choice == item.answer
                            FeedbackSoundEngine.shared.play(right ? .correct : .incorrect)
                            AccessibilityNotification.Announcement(right ? LE("صحيح", "Correct")
                                                                         : LfE("الإجابة: %@", "Answer: %@", item.answer)).post()
                        } label: {
                            HStack {
                                Text(choice).environment(\.layoutDirection, .leftToRight)
                                Spacer()
                                if let picked = answers[item.id], picked == choice {
                                    Image(systemName: choice == item.answer ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        .accessibilityLabel(choice == item.answer ? LE("صحيح", "Correct") : LE("خطأ", "Wrong"))
                                }
                            }
                            .frame(minHeight: AppTheme.minimumTapHeight)
                        }
                        .buttonStyle(.bordered)
                        .disabled(answers[item.id] != nil)
                        .accessibilityIdentifier("episode.choice")
                    }
                }
            }
        }
    }

    private func load(refresh: Bool) async {
        loading = true
        problem = nil
        let words = await container.vocabularyRepository.allCards().suffix(20).map(\.word.english)
        let result = await FunService.shared.episode(words: Array(words), refresh: refresh)
        loading = false
        switch result {
        case .success(let value):
            episode = value
            await narrator.play(value.lines.map(\.narration))
        case .failure(let error):
            problem = CoachService.message(for: error)
        }
    }
}
