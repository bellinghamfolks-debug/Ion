import SwiftUI
import UIKit

// MARK: - Hub

/// Audio games: quick, lively practice that works fully by sound and touch.
struct AudioGamesView: View {
    @AppStorage("games.dailyChallengeDay") private var dailyDay = ""

    var body: some View {
        List {
            Section {
                Text(LE("ألعاب سريعة بالصوت واللمس، بكلماتك أنت، وبأصوات طبيعية. كل لعبة دقيقتان تقريبًا.",
                        "Quick games by sound and touch, with your own words and natural voices. About two minutes each."))
                    .foregroundStyle(.secondary)
            }
            Section(LE("تحدّي اليوم", "Today's challenge")) {
                NavigationLink { AudioGameView(kind: .daily) } label: {
                    gameRow(.daily, done: dailyDay == AudioGameView.today)
                }
            }
            Section(LE("الألعاب", "Games")) {
                ForEach(GameKind.allCases.filter { $0 != .daily }) { kind in
                    NavigationLink { AudioGameView(kind: kind) } label: { gameRow(kind, done: false) }
                }
            }
        }
        .navigationTitle(LE("ألعاب صوتية", "Audio games"))
    }

    private func gameRow(_ kind: GameKind, done: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: kind.icon).font(.title2).foregroundStyle(AppTheme.brand).frame(width: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title).font(.headline)
                Text(done ? LE("أنجزته اليوم", "Done today") : kind.detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

enum GameKind: String, CaseIterable, Identifiable {
    /// The daily challenge first; once it is done, another game each day.
    static func today(_ defaults: UserDefaults = .standard) -> GameKind {
        let day = AudioGameView.today
        guard defaults.string(forKey: "games.dailyChallengeDay") == day else { return .daily }
        let others = allCases.filter { $0 != .daily }
        return others[(Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0) % others.count]
    }

    case daily, catcher, bomb, accent, pairs, memory, quizShow
    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return LE("تحدّي اليوم", "Daily challenge")
        case .catcher: return LE("التقط الكلمة", "Word catcher")
        case .bomb: return LE("قنبلة المعاني", "Meaning bomb")
        case .accent: return LE("خمّن اللهجة", "Guess the accent")
        case .pairs: return LE("الأصوات المتشابهة", "Sound twins")
        case .memory: return LE("ذاكرة الأصوات", "Sound memory")
        case .quizShow: return LE("المسابقة الكبرى", "The big quiz show")
        }
    }

    var detail: String {
        switch self {
        case .daily: return LE("عشرة أسئلة جديدة كل يوم ومكافأة مفاجئة", "Ten new questions every day and a surprise reward")
        case .catcher: return LE("اسمع الكلمة واخترها قبل انتهاء الوقت", "Hear the word and pick it before time runs out")
        case .bomb: return LE("اختر المعنى قبل أن تنفجر القنبلة", "Pick the meaning before the bomb goes off")
        case .accent: return LE("أمريكية أم بريطانية؟", "American or British?")
        case .pairs: return LE("ship أم sheep؟ درّب أذنك على الأصوات الصعبة", "Ship or sheep? Train your ear on tricky sounds")
        case .memory: return LE("اسمع سلسلة كلمات وأعدها بالترتيب", "Hear a chain of words and repeat it in order")
        case .quizShow: return LE("مقدّم برامج يسألك، ومعك مساعدة واحدة", "A host asks the questions, and you get one lifeline")
        }
    }

    var icon: String {
        switch self {
        case .daily: return "gift.fill"
        case .catcher: return "hand.raised.fingers.spread.fill"
        case .bomb: return "flame.fill"
        case .accent: return "globe.europe.africa.fill"
        case .pairs: return "ear.fill"
        case .memory: return "brain.head.profile"
        case .quizShow: return "mic.fill"
        }
    }
}

// MARK: - Rounds

struct GameRound: Identifiable, Equatable {
    let id = UUID()
    var prompt: String          // what the learner is asked
    var spoken: [String]        // what is played (one or several words/sentences)
    var voice: String = "us-female"
    var style: String = "word"
    var choices: [String]
    var answer: String          // one choice, or the ordered words joined by " · " for memory
    var seconds: Double         // time limit (0 = none)
    var ordered = false         // memory game: pick choices in order
}

enum GameFactory {
    static let minimalPairs: [(String, String)] = [
        ("ship", "sheep"), ("live", "leave"), ("sit", "seat"), ("fill", "feel"), ("hit", "heat"),
        ("pen", "Ben"), ("pack", "back"), ("pin", "bin"), ("pear", "bear"), ("park", "bark"),
        ("very", "ferry"), ("van", "fan"), ("vine", "fine"), ("vote", "float"),
        ("chip", "ship"), ("chair", "share"), ("watch", "wash"), ("cheap", "sheep"),
        ("think", "sink"), ("three", "tree"), ("thin", "tin"), ("bath", "bat"),
        ("bed", "bid"), ("set", "sit"), ("full", "fool"), ("cup", "cap"), ("hat", "hut"),
    ]

    static let accentSentences = [
        "Could you pass me the water, please?", "I can't find my car keys anywhere.",
        "What time does the last train leave?", "My mother made a tomato salad.",
        "We're going to the park after work.", "Can I have a bottle of water?",
        "The schedule changed again this morning.", "I'll call you later tonight.",
        "She bought a new dress for the party.", "Is there a bank near here?",
    ]

    static func rounds(for kind: GameKind, words: [VocabularyWord], seed: UInt64) -> [GameRound] {
        var rng = SeededRandom(seed: seed)
        // The same word can appear in several lessons: keep one of each, otherwise a
        // round can show two identical choices (and the memory chain can't be finished).
        var seenWords = Set<String>()
        let unique = words.filter { word in
            let key = word.english.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty, !word.arabic.isEmpty else { return false }
            return seenWords.insert(key).inserted
        }
        let pool = unique.sorted { $0.english < $1.english }.shuffled(using: &rng)
        func others(_ word: VocabularyWord, _ key: KeyPath<VocabularyWord, String>, _ n: Int) -> [String] {
            // Sorted before shuffling so the daily challenge is the same for everyone each day.
            Array(Set(pool.filter { $0[keyPath: key] != word[keyPath: key] }.map { $0[keyPath: key] })).sorted().shuffled(using: &rng).prefix(n).map { $0 }
        }
        switch kind {
        case .catcher:
            return pool.prefix(10).enumerated().map { index, word in
                GameRound(prompt: LE("اختر الكلمة التي سمعتها", "Pick the word you heard"), spoken: [word.english],
                          choices: (others(word, \.english, 2) + [word.english]).shuffled(using: &rng),
                          answer: word.english, seconds: max(3.5, 7 - Double(index) * 0.35))
            }
        case .bomb:
            return pool.prefix(10).enumerated().map { index, word in
                GameRound(prompt: LfE("ما معنى %@؟", "What does %@ mean?", word.english), spoken: [word.english],
                          choices: (others(word, \.arabic, 2) + [word.arabic]).shuffled(using: &rng),
                          answer: word.arabic, seconds: max(4, 9 - Double(index) * 0.5))
            }
        case .accent:
            return accentSentences.shuffled(using: &rng).prefix(8).map { sentence in
                let british = Bool.random(using: &rng)
                let voice = (british ? "uk-" : "us-") + (Bool.random(using: &rng) ? "female" : "male")
                return GameRound(prompt: LE("هل اللهجة أمريكية أم بريطانية؟", "Is the accent American or British?"),
                                 spoken: [sentence], voice: voice, style: "normal",
                                 choices: [LE("أمريكية", "American"), LE("بريطانية", "British")],
                                 answer: british ? LE("بريطانية", "British") : LE("أمريكية", "American"), seconds: 0)
            }
        case .pairs:
            return minimalPairs.shuffled(using: &rng).prefix(10).map { pair in
                let target = Bool.random(using: &rng) ? pair.0 : pair.1
                return GameRound(prompt: LE("أي كلمة سمعت؟", "Which word did you hear?"), spoken: [target],
                                 voice: Bool.random(using: &rng) ? "us-female" : "us-male",
                                 choices: [pair.0, pair.1], answer: target, seconds: 0)
            }
        case .memory:
            return (0..<6).map { level in
                let count = 3 + level / 2
                let chain = Array(pool.shuffled(using: &rng).prefix(count).map(\.english))
                return GameRound(prompt: LE("اختر الكلمات بالترتيب الذي سمعته", "Pick the words in the order you heard them"),
                                 spoken: chain, choices: chain.shuffled(using: &rng),
                                 answer: chain.joined(separator: " · "), seconds: 0, ordered: true)
            }
        case .quizShow, .daily:
            var rounds: [GameRound] = []
            for (index, word) in pool.prefix(10).enumerated() {
                switch index % 3 {
                case 0:
                    rounds.append(GameRound(prompt: LfE("ما معنى %@؟", "What does %@ mean?", word.english), spoken: [word.english],
                                            choices: (others(word, \.arabic, 3) + [word.arabic]).shuffled(using: &rng),
                                            answer: word.arabic, seconds: 0))
                case 1:
                    rounds.append(GameRound(prompt: LfE("كيف تقول «%@» بالإنجليزية؟", "How do you say “%@” in English?", word.arabic),
                                            spoken: [], choices: (others(word, \.english, 3) + [word.english]).shuffled(using: &rng),
                                            answer: word.english, seconds: 0))
                default:
                    rounds.append(GameRound(prompt: LE("اسمع ثم اختر الكلمة", "Listen, then pick the word"), spoken: [word.english],
                                            choices: (others(word, \.english, 3) + [word.english]).shuffled(using: &rng),
                                            answer: word.english, seconds: 0))
                }
            }
            return rounds
        }
    }
}

struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}

// MARK: - Game screen

struct AudioGameView: View {
    let kind: GameKind

    static var today: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: .now)
    }

    /// Same number for the same day on every launch and device (Swift's hashValue is not stable).
    static func daySeed(_ day: String) -> UInt64 {
        day.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
    }

    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @AppStorage("games.dailyChallengeDay") private var dailyDay = ""
    @StateObject private var narrator = NarrationPlayer()
    @State private var rounds: [GameRound] = []
    @State private var index = 0
    @State private var score = 0
    @State private var combo = 0
    @State private var right = 0
    @State private var picked: [String] = []
    @State private var answered = false
    @State private var remaining: Double = 0
    @State private var timer: Timer?
    @State private var finished = false
    @State private var lifelineUsed = false
    @State private var hidden: Set<String> = []
    @State private var reward: String?

    var body: some View {
        VStack(spacing: 16) {
            if rounds.isEmpty {
                ProgressView(LE("تُجهَّز اللعبة…", "Getting the game ready…"))
            } else if finished {
                results
            } else {
                roundView(rounds[index])
            }
        }
        .padding(AppTheme.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .screenBackground()
        .navigationTitle(kind.title)
        .task { await prepare() }
        .onDisappear { timer?.invalidate(); narrator.stop() }
    }

    private func roundView(_ round: GameRound) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(LfE("الجولة %@ من %@", "Round %@ of %@", "\(index + 1)", "\(rounds.count)"))
                Spacer()
                Text(LfE("النقاط %@", "Points %@", "\(score)")).monospacedDigit()
            }
            .font(.headline)
            .accessibilityElement(children: .combine)

            if round.seconds > 0 && !answered {
                ProgressView(value: max(0, remaining), total: round.seconds)
                    .tint(remaining < round.seconds / 3 ? .red : AppTheme.brand)
                    .accessibilityLabel(LfE("الوقت المتبقي %@ ثوانٍ", "%@ seconds left", "\(Int(remaining.rounded(.up)))"))
            }
            Text(round.prompt).font(.title2.bold()).accessibilityAddTraits(.isHeader)

            if !round.spoken.isEmpty {
                Button {
                    Task { await playRound(round) }
                } label: {
                    Label(LE("اسمع مرة أخرى", "Hear it again"), systemImage: "speaker.wave.3.fill")
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)
            }

            if round.ordered && !picked.isEmpty {
                Text(picked.joined(separator: " · ")).font(.headline)
                    .accessibilityLabel(LfE("اخترت: %@", "Picked: %@", picked.joined(separator: ", ")))
            }

            ForEach(round.choices.filter { !hidden.contains($0) }, id: \.self) { choice in
                Button {
                    choose(choice, in: round)
                } label: {
                    HStack {
                        Text(choice).font(.title3)
                        Spacer()
                        if answered, choice == round.answer || (round.ordered && picked.contains(choice)) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(AppTheme.success)
                                .accessibilityLabel(LE("الإجابة الصحيحة", "Correct answer"))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)
                .disabled(answered || (round.ordered && picked.contains(choice)))
                .accessibilityIdentifier("game.choice")
            }

            if kind == .quizShow && !lifelineUsed && !answered {
                Button {
                    useLifeline(round)
                } label: {
                    Label(LE("حذف إجابتين خاطئتين (مرة واحدة)", "Remove two wrong answers (once)"), systemImage: "lifepreserver")
                }
            }

            if answered {
                PrimaryButton(title: index + 1 < rounds.count ? LE("الجولة التالية", "Next round") : LE("النتيجة", "Results"),
                              systemImage: "arrow.forward") { nextRound() }
            }
        }
        .task(id: index) { await startRound(round) }
    }

    private var results: some View {
        VStack(spacing: 16) {
            CelebrationView(systemImage: "trophy.fill", tint: AppTheme.brand, size: 80)
            Text(LfE("حصلت على %@ نقطة", "You scored %@ points", "\(score)")).font(.largeTitle.bold())
            if let reward {
                InfoCard(title: LE("مكافأة مفاجئة!", "Surprise reward!"), systemImage: "gift.fill") { Text(reward) }
            }
            PrimaryButton(title: LE("العب مرة أخرى", "Play again"), systemImage: "arrow.clockwise") {
                Task { await prepare(again: true) }
            }
        }
        .onAppear {
            FeedbackSoundEngine.shared.play(.milestone)
            AccessibilityNotification.Announcement(LfE("انتهت اللعبة. نقاطك %@", "Game over. You scored %@", "\(score)")).post()
        }
    }

    // MARK: Flow

    private func prepare(again: Bool = false) async {
        let started = Date()
        defer { DiagnosticsCenter.shared.measure("nav", "تجهيز لعبة", started: started, ["game": kind.rawValue]) }
        var words = await container.vocabularyRepository.allCards().map(\.word)
        // The course is already loaded (and cached off the main thread) by the repository.
        if words.count < 8, let catalog = try? await container.courseRepository.catalog() {
            let lessons = catalog.levels.first(where: { $0.level == session.selectedLevel })?.units.flatMap(\.lessons) ?? []
            words += lessons.prefix(6).flatMap(\.vocabulary)
        }
        let seed: UInt64 = kind == .daily && !again
            ? Self.daySeed(Self.today)
            : UInt64.random(in: 1...UInt64.max)
        rounds = GameFactory.rounds(for: kind, words: words, seed: seed)
        index = 0; score = 0; right = 0; combo = 0; finished = false; lifelineUsed = false; reward = nil
        resetRound()
    }

    private func resetRound() {
        picked = []; answered = false; hidden = []
    }

    private func startRound(_ round: GameRound) async {
        guard !finished else { return }
        if kind == .quizShow {
            let lines = ["Here is question \(index + 1)!", "Ready? Question \(index + 1).", "Let's see if you know this one."]
            await narrator.say(lines[index % lines.count], voice: "narrator", style: "story")
        }
        await playRound(round)
        guard round.seconds > 0 else { return }
        remaining = round.seconds
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            Task { @MainActor in
                guard !answered else { timer?.invalidate(); return }
                remaining -= 0.1
                if Int(remaining * 10) % 10 == 0 && remaining < 3 { FeedbackSoundEngine.shared.play(.info) }
                if remaining <= 0 {
                    timer?.invalidate()
                    timeUp(round)
                }
            }
        }
    }

    private func playRound(_ round: GameRound) async {
        for item in round.spoken {
            await narrator.say(item, voice: round.voice, style: round.style)
            if round.spoken.count > 1 { try? await Task.sleep(nanoseconds: 350_000_000) }
        }
    }

    private func choose(_ choice: String, in round: GameRound) {
        if round.ordered {
            picked.append(choice)
            guard picked.count == round.choices.count else { return }
            finish(round, correct: picked.joined(separator: " · ") == round.answer)
        } else {
            picked = [choice]
            finish(round, correct: choice == round.answer)
        }
    }

    private func finish(_ round: GameRound, correct: Bool) {
        answered = true
        timer?.invalidate()
        if correct {
            right += 1
            combo += 1
            let bonus = round.seconds > 0 ? Int(max(0, remaining) * 2) : 0
            score += 10 + bonus + (combo >= 3 ? 5 : 0)
            FeedbackSoundEngine.shared.play(combo >= 3 ? .streak : .correct)
            haptic(.success)
            AccessibilityNotification.Announcement(combo >= 3 ? LfE("صحيح! سلسلة %@", "Correct! Streak of %@", "\(combo)")
                                                              : LE("صحيح!", "Correct!")).post()
        } else {
            combo = 0
            FeedbackSoundEngine.shared.play(.incorrect)
            haptic(.error)
            AccessibilityNotification.Announcement(LfE("خطأ. الإجابة: %@", "Not quite. Answer: %@", round.answer)).post()
        }
    }

    private func timeUp(_ round: GameRound) {
        guard !answered else { return }
        combo = 0
        answered = true
        FeedbackSoundEngine.shared.play(kind == .bomb ? .failure : .incorrect)
        haptic(.warning)
        AccessibilityNotification.Announcement(LfE("انتهى الوقت. الإجابة: %@", "Time's up. Answer: %@", round.answer)).post()
    }

    private func useLifeline(_ round: GameRound) {
        lifelineUsed = true
        hidden = Set(round.choices.filter { $0 != round.answer }.prefix(2))
        AccessibilityNotification.Announcement(LE("حُذفت إجابتان خاطئتان", "Two wrong answers removed")).post()
    }

    private func nextRound() {
        if index + 1 < rounds.count {
            resetRound()
            index += 1
        } else {
            finished = true
            let result = Double(right) / Double(max(1, rounds.count)), name = kind.title, domain: AdvancedSkillDomain = [.bomb, .quizShow].contains(kind) ? .vocabulary : .listening
            Task {
                await session.award(points: score / 2)
                await container.practiced("games", title: name, domain: domain, score: result, minutes: 3)
            }
            if kind == .daily && dailyDay != Self.today {
                dailyDay = Self.today
                let bonus = max(20, score)
                reward = LfE("مكافأة تحدّي اليوم: %@ نقطة إضافية. عُد غدًا لتحدٍّ جديد!",
                             "Daily challenge reward: %@ bonus points. Come back tomorrow for a new one!", "\(bonus)")
                Task { await session.award(points: bonus) }
            }
        }
    }

    private func haptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard settings.hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }
}
