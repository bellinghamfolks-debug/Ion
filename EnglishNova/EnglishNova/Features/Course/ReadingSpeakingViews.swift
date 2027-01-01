import SwiftUI

/// Sixty graded articles, each with questions about what the writer means and not only what is written.
struct ArticlesView: View {
    @State private var articles: [Article] = []

    var body: some View {
        CourseList(items: articles.map { CourseItem(id: $0.id, level: $0.level, title: $0.title, titleAr: $0.titleAr, detail: LfE("%@ د", "%@ min", "\($0.piece.minutes)")) }, icon: "doc.richtext", usesChecks: false) { id in
            if let article = articles.first(where: { $0.id == id }) { PieceView(piece: article.piece, domain: .reading) }
        }
        .diagnosticsScreen("Articles")
        .navigationTitle(LE("مقالات بمستواك", "Articles at your level"))
        .task { articles = await LibraryStore.shared.articles() }
    }
}

/// Forty conversations as people really have them: interruptions, second thoughts, things meant but not said.
struct SituationsView: View {
    @State private var pieces: [LibraryPiece] = []

    var body: some View {
        CourseList(items: pieces.map { CourseItem(id: $0.id, level: $0.level, title: $0.title, titleAr: $0.titleAr, detail: LfE("%@ د", "%@ min", "\($0.minutes)")) }, icon: "ear.and.waveform", usesChecks: false) { id in
            if let piece = pieces.first(where: { $0.id == id }) { PieceView(piece: piece, hearFirst: true) }
        }
        .diagnosticsScreen("Situations")
        .navigationTitle(LE("مواقف واقعية للاستماع", "Real-life listening"))
        .task { pieces = await LibraryStore.shared.situations() }
    }
}

// MARK: - Speaking missions

struct MissionsView: View {
    @State private var missions: [SpeakingMission] = []

    var body: some View {
        CourseList(items: missions.map { CourseItem(id: $0.id, level: $0.level, title: $0.title, titleAr: $0.titleAr) }, icon: "person.wave.2.fill", usesChecks: false) { id in
            if let mission = missions.first(where: { $0.id == id }) { MissionView(mission: mission) }
        }
        .diagnosticsScreen("Missions")
        .navigationTitle(LE("مهمات تكلّم", "Speaking missions"))
        .task { missions = await LibraryStore.shared.missions() }
    }
}

/// The same situation three times, each with less time. The first and last tries are assessed; the learner says which goals were reached.
struct MissionView: View {
    let mission: SpeakingMission
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @StateObject private var recorder = VoiceRecorder()
    @State private var round = 0
    @State private var busy = false
    @State private var first: FreeTalkReport?
    @State private var last: FreeTalkReport?
    @State private var problem: String?
    @State private var reached: Set<String> = []
    @State private var finished = false
    @AccessibilityFocusState private var heading: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CourseHeader(title: mission.title, titleAr: mission.titleAr, level: mission.level)
                SpokenEnglish(mission.situation)
                InfoCard(title: LE("أهدافك في هذا الموقف", "Your goals here"), systemImage: "target") {
                    ForEach(Array(mission.goals.enumerated()), id: \.offset) { number, goal in SpokenEnglish("\(number + 1). \(goal)") }
                }
                InfoCard(title: LE("عبارات تساعدك", "Phrases that help"), systemImage: "quote.bubble.fill") { ForEach(mission.phrases) { WordRow(english: $0.en, arabic: $0.ar) } }
                InfoCard(title: LE("يبدأ الطرف الآخر بقوله", "The other person starts"), systemImage: "bubble.left.fill") {
                    Button { textToSpeech.speak(mission.opening.en, accent: settings.accentVariant) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            SpokenEnglish(mission.opening.en).font(.title3.bold())
                            Text(mission.opening.ar).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(LE("انقر مرتين لسماعها", "Double-tap to hear it"))
                }
                if finished { result } else { roundCard }
                if let problem { Text(problem) }
                if round > 0 { model }
                InfoCard(title: LE("جرّبها مع مدرّسك", "Try it with your teacher"), systemImage: "phone.bubble.fill") {
                    Text(LE("يمثّل المدرّس الطرف الآخر في هذا الموقف نفسه.", "Your teacher plays the other person in this same situation."))
                    NavigationLink(LE("ابدأ التمثيل", "Start the role-play")) { LiveTutorCallView(customScenario: Self.scenario(mission)) }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("Mission")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { textToSpeech.stop() }
    }

    static func scenario(_ mission: SpeakingMission) -> String {
        "\(mission.title). The tutor plays this part: \(mission.role) The tutor opens with: \"\(mission.opening.en)\""
    }

    private var roundCard: some View {
        InfoCard(title: LfE("المحاولة %@ من 3: %@ ثانية", "Try %@ of 3: %@ seconds", "\(round + 1)", "\(mission.rounds[round])"), systemImage: "timer") {
            Text(roundAdvice).accessibilityFocused($heading)
            if let first, round > 0 { report(first) }
            RecordButton(recorder: recorder, limit: Double(mission.rounds[round]), isBusy: busy, startTitle: LE("ابدأ الكلام", "Start talking")) { recording in Task { await take(recording) } }
        }
    }

    private var roundAdvice: String {
        switch round {
        case 0: return LE("قل ما ستقوله في هذا الموقف حتى تصل إلى أهدافك الثلاثة. لا تكتبه أولًا.", "Say what you would say here until you reach all three goals. Don't write it first.")
        case 1: return LE("الموقف نفسه بوقت أقل. احذف ما لا يلزم، وصحّح ما جاء في الملاحظات. هذه المحاولة لك، ولا تُرسل.", "The same situation with less time. Drop what isn't needed and fix what the notes showed. This try is just for you and isn't sent.")
        default: return LE("المرة الأخيرة، بأقل وقت. تكلّم دون أن تنظر إلى العبارات.", "The last time, with the least time. Speak without looking at the phrases.")
        }
    }

    private func report(_ value: FreeTalkReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LfE("%@ كلمة في الدقيقة، والصمت %@٪", "%@ words a minute, %@% silent", "\(value.numbers.wordsPerMinute)", "\(value.numbers.silencePercent)")).font(.headline)
            ForEach(value.corrections, id: \.self) { item in
                VStack(alignment: .leading, spacing: 2) {
                    SpokenEnglish(LfE("قلت: %@", "You said: %@", item.said))
                    SpokenEnglish(LfE("الأفضل: %@", "Better: %@", item.better)).fontWeight(.semibold)
                    SpokenEnglish(item.why).font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var model: some View {
        DisclosureGroup(LE("كيف يمكن أن يُقال", "One way to say it")) {
            VStack(alignment: .leading, spacing: 8) { ForEach(mission.model) { WordRow(english: $0.en, arabic: $0.ar) } }.padding(.top, 8)
        }
    }

    private var result: some View {
        InfoCard(title: LE("ما الذي وصلت إليه؟", "What did you reach?"), systemImage: "flag.checkered", tint: AppTheme.success) {
            if let last {
                report(last)
                if let first {
                    let change = last.numbers.wordsPerMinute - first.numbers.wordsPerMinute
                    if change > 0 { Text(LfE("أسرع من محاولتك الأولى بـ %@ كلمة في الدقيقة.", "%@ words a minute faster than your first try.", "\(change)")) }
                }
            }
            Text(LE("علّم الأهداف التي حققتها فعلًا في محاولتك الأخيرة:", "Tick the goals you really reached in your last try:")).accessibilityFocused($heading)
            ForEach(mission.goals, id: \.self) { goal in
                Toggle(isOn: Binding(get: { reached.contains(goal) }, set: { if $0 { reached.insert(goal) } else { reached.remove(goal) } })) { SpokenEnglish(goal) }
            }
            PrimaryButton(title: LE("احفظ النتيجة", "Save the result"), systemImage: "checkmark") { save() }
            Button(LE("أعد المهمة من البداية", "Start the mission again")) { restart() }.buttonStyle(.bordered)
        }
    }

    private func take(_ recording: VoiceRecording) async {
        problem = nil
        if round != 1 {
            busy = true
            defer { busy = false }
            let topic = "\(mission.title): answering \"\(mission.opening.en)\""
            switch await LearningService.shared.freeTalk(recording, topic: String(topic.prefix(190)), level: CEFRLevel(rawValue: mission.level) ?? .a1) {
            case .success(let value):
                if round == 0 { first = value } else { last = value }
                for item in value.corrections {
                    await container.learningMemoryRepository.recordMistake(LearningMistake(
                        id: UUID().uuidString, category: LE("المحادثة", "Speaking"), source: mission.titleAr, prompt: mission.opening.en, learnerAnswer: item.said,
                        correction: item.better, explanationAr: item.why, createdAt: .now, reviewCount: 0, resolved: false))
                }
            // The mission goes on without the notes: the speaking is what counts.
            case .failure(let error): problem = LfE("تابع المهمة دون ملاحظات. %@", "Carry on without notes. %@", error.message)
            }
        }
        if round < 2 { round += 1 } else { finished = true }
        FeedbackSoundEngine.shared.play(.saved)
        Task { heading = true }
    }

    private func save() {
        // Goals are what a mission is for; speed only adds to them.
        let goals = Double(reached.count) / Double(max(1, mission.goals.count))
        let speed = last.map { min(1, Double($0.numbers.wordsPerMinute) / 110) }
        let score = speed.map { goals * 0.75 + $0 * 0.25 } ?? goals
        let minutes = 6 + mission.rounds.reduce(0, +) / 60
        AccessibilityNotification.Announcement(LE("حُفظت النتيجة", "Result saved")).post()
        Task { await container.finishedLibrary(mission.id, title: mission.titleAr, domain: .speaking, level: mission.level, score: score, minutes: minutes) }
    }

    private func restart() { (round, first, last, problem, reached, finished) = (0, nil, nil, nil, [], false) }
}

// MARK: - Sounds inside sentences

struct SoundDrillsView: View {
    @State private var drills: [SoundSentences] = []
    @State private var finished: Set<String> = []
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        List(drills) { drill in
            NavigationLink { SoundDrillView(drill: drill) } label: { LibraryRow(title: drill.title, detail: drill.titleAr, icon: "waveform.and.mic", done: finished.contains(drill.id)) }
        }
        .diagnosticsScreen("SoundDrills")
        .navigationTitle(LE("الأصوات الصعبة داخل الجمل", "Hard sounds in sentences"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { Task { drills = await LibraryStore.shared.drills(); finished = await container.finishedLibraryIDs() } }
    }
}

struct SoundDrillView: View {
    let drill: SoundSentences
    @EnvironmentObject private var container: AppContainer
    @State private var scores: [String: Int] = [:]
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SpokenEnglish(drill.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                SpokenEnglish(drill.titleAr).font(.headline).foregroundStyle(.secondary)
                SpokenEnglish(drill.adviceAr)
                Text(LE("اسمع الجملة وردّدها، ثم افتح «قيّم نطقي» لتعرف الصوت الذي يحتاج عملًا.", "Hear each sentence and repeat it, then open “Check my pronunciation” to find the sound that needs work."))
                ForEach(drill.sentences) { item in
                    InfoCard(title: LfE("الجملة %@", "Sentence %@", "\((drill.sentences.firstIndex(of: item) ?? 0) + 1)"), systemImage: "waveform") {
                        WordRow(english: item.en, arabic: item.ar)
                        NavigationLink { SpeechDrillView(text: item.en) { scores[item.en] = max($0, scores[item.en] ?? 0) } } label: {
                            Label(scores[item.en].map { LfE("قيّم نطقي: أفضل نتيجة %@", "Check my pronunciation: best %@", "\($0)") } ?? LE("قيّم نطقي", "Check my pronunciation"), systemImage: "mic.fill")
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                PrimaryButton(title: saved ? LE("حُفظ التدريب", "Practice saved") : LE("أنهيت التدريب", "I finished this practice"), systemImage: "checkmark", isDisabled: saved) { finish() }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("SoundDrill")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func finish() {
        saved = true
        // Repeating without an assessment is practice, not proof: it passes, and no more.
        let score = scores.isEmpty ? 0.7 : Double(scores.values.reduce(0, +)) / Double(scores.count) / 100
        Task { await container.finishedLibrary(drill.id, title: drill.titleAr, domain: .speaking, level: container.session.selectedLevel.rawValue, score: score, minutes: 8, measured: !scores.isEmpty) }
    }
}
