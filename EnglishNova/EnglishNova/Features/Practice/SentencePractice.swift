import SwiftUI

/// Six sentences from the listening library, at the learner's level and different every time.
private enum SentenceRound {
    static let length = 6

    static func make(level: CEFRLevel, words: ClosedRange<Int>) async -> [LibraryLine] {
        let shown = level == .a0 ? "A1" : level.rawValue, store = LibraryStore.shared
        let lines = await (store.situations() + store.podcasts()).filter { $0.level == shown }.flatMap(\.lines)
        var seen = Set<String>()
        return Array(lines.filter { words.contains($0.text.split(separator: " ").count) && !$0.ar.isEmpty && seen.insert($0.text).inserted }.shuffled().prefix(length))
    }
}

private struct RoundResult: View {
    let right: Int
    let total: Int
    let again: () -> Void

    var body: some View {
        InfoCard(title: LfE("أصبت %@ من %@", "%@ of %@ right", "\(right)", "\(total)"), systemImage: "checkmark.seal.fill", tint: AppTheme.success) {
            Text(LE("حُفظت النتيجة، وما أخطأت فيه يعود إليك في أيامك.", "Your result is saved, and what you missed comes back in your days."))
            Button(LE("جمل أخرى", "Other sentences"), action: again).buttonStyle(.bordered)
        }
    }
}

/// Hear a sentence and write it.
struct ListeningLabView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var lines: [LibraryLine] = []
    @State private var index = 0
    @State private var answer = ""
    @State private var checked = false
    @State private var right = 0
    @AccessibilityFocusState private var result: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if lines.isEmpty {
                    ProgressView()
                } else if index >= lines.count {
                    RoundResult(right: right, total: lines.count) { Task { await start() } }
                } else {
                    let line = lines[index]
                    Text(LfE("الجملة %@ من %@", "Sentence %@ of %@", "\(index + 1)", "\(lines.count)")).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    Text(LE("استمع، ثم اكتب ما سمعته بالإنجليزية.", "Listen, then write what you heard in English.")).foregroundStyle(.secondary)
                    Button(LE("استمع", "Listen"), systemImage: "speaker.wave.2.fill") { say(line) }.buttonStyle(.borderedProminent).accessibilityIdentifier("listening.play")
                    TextField(LE("اكتب ما سمعت", "Write what you heard"), text: $answer, axis: .vertical)
                        .textFieldStyle(.roundedBorder).textInputAutocapitalization(.sentences).autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight).disabled(checked).accessibilityIdentifier("listening.answer")
                    if checked {
                        InfoCard(title: isRight(line) ? LE("صحيح", "Right") : LE("ليست كما قيلت", "Not quite what was said"), systemImage: isRight(line) ? "checkmark.circle.fill" : "ear.fill") {
                            SpokenEnglish(line.text).font(.headline)
                            Text(line.ar).foregroundStyle(.secondary)
                        }
                        .accessibilityFocused($result)
                    }
                    PrimaryButton(title: checked ? LE("التالية", "Next") : LE("تحقّق", "Check"), systemImage: checked ? "arrow.forward" : "checkmark",
                                  isDisabled: answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { checked ? next() : check(line) }
                        .accessibilityIdentifier("listening.go")
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("ListeningLab")
        .navigationTitle(L("تدريب الاستماع"))
        .task { if lines.isEmpty { await start() } }
        .onDisappear { textToSpeech.stop() }
    }

    private func isRight(_ line: LibraryLine) -> Bool { StringSimilarity.score(line.text, answer) >= 0.88 }
    private func say(_ line: LibraryLine) { textToSpeech.speak(line.text, accent: settings.accentVariant, rate: Float(settings.speechRate)) }

    private func start() async {
        lines = await SentenceRound.make(level: session.selectedLevel, words: 4...11)
        index = 0
        right = 0
        answer = ""
        checked = false
    }

    private func check(_ line: LibraryLine) {
        checked = true
        let good = isRight(line)
        if good { right += 1 } else {
            Task { await container.keep(L("الاستماع"), source: L("تدريب الاستماع"), prompt: line.ar, answer: answer, right: line.text, why: LE("سمعتها ناقصة أو مختلفة. اسمعها مرة أخرى ببطء.", "You heard it differently. Listen again slowly.")) }
        }
        FeedbackSoundEngine.shared.play(good ? .correct : .incorrect)
        result = true
    }

    private func next() {
        answer = ""
        checked = false
        index += 1
        if index < lines.count { say(lines[index]) } else {
            let score = Double(right) / Double(lines.count)
            Task { await container.practiced("listening", title: L("تدريب الاستماع"), domain: .listening, score: score, minutes: 6) }
        }
    }
}

/// Put the words of a sentence in order, from its meaning.
struct SentenceBuilderView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var lines: [LibraryLine] = []
    @State private var index = 0
    @State private var words: [String] = []
    @State private var picked: [Int] = []
    @State private var right = 0
    @AccessibilityFocusState private var result: Bool

    private var isOver: Bool { !words.isEmpty && picked.count == words.count }
    private var built: String { picked.map { words[$0] }.joined(separator: " ") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if lines.isEmpty {
                    ProgressView()
                } else if index >= lines.count {
                    RoundResult(right: right, total: lines.count) { Task { await start() } }
                } else {
                    let line = lines[index]
                    Text(LfE("الجملة %@ من %@", "Sentence %@ of %@", "\(index + 1)", "\(lines.count)")).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    Text(line.ar).font(.headline)
                    SpokenEnglish(built.isEmpty ? LE("اختر الكلمة الأولى", "Choose the first word") : built).font(.title3)
                        .accessibilityLabel(LfE("جملتك حتى الآن: %@", "Your sentence so far: %@", built.isEmpty ? LE("فارغة", "empty") : built))
                    if isOver {
                        InfoCard(title: built == line.text ? LE("صحيح", "Right") : LE("الترتيب مختلف", "The order is different"), systemImage: built == line.text ? "checkmark.circle.fill" : "arrow.left.arrow.right") {
                            SpokenEnglish(line.text).font(.headline)
                        }
                        .accessibilityFocused($result)
                        PrimaryButton(title: LE("التالية", "Next"), systemImage: "arrow.forward") { next() }.accessibilityIdentifier("sentences.next")
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 10) {
                            ForEach(words.indices.filter { !picked.contains($0) }, id: \.self) { place in
                                Button { pick(place, line) } label: { SpokenEnglish(words[place]).frame(maxWidth: .infinity, minHeight: 48) }
                                    .buttonStyle(.bordered)
                                    .accessibilityIdentifier("sentences.word")
                            }
                        }
                        Button(LE("احذف آخر كلمة", "Remove the last word"), systemImage: "delete.left") {
                            picked.removeLast()
                            AccessibilityNotification.Announcement(built.isEmpty ? LE("جملتك فارغة", "Your sentence is empty") : built).post()
                        }
                        .disabled(picked.isEmpty)
                        .frame(minHeight: 44)
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("SentenceBuilder")
        .navigationTitle(LE("رتّب الجملة", "Build the sentence"))
        .task { if lines.isEmpty { await start() } }
    }

    private func start() async {
        lines = await SentenceRound.make(level: session.selectedLevel, words: 4...9)
        index = 0
        right = 0
        deal()
    }

    private func deal() {
        picked = []
        guard lines.indices.contains(index) else { words = []; return }
        let order = lines[index].text.split(separator: " ").map(String.init)
        words = order.shuffled()
        if words == order { words.reverse() }
    }

    private func pick(_ place: Int, _ line: LibraryLine) {
        picked.append(place)
        guard isOver else { return }
        let good = built == line.text
        if good { right += 1 } else {
            let answer = built
            Task { await container.keep(L("القواعد"), source: LE("رتّب الجملة", "Build the sentence"), prompt: line.ar, answer: answer, right: line.text, why: LE("انتبه إلى مكان كل كلمة في الجملة الإنجليزية.", "Notice where each word goes in the English sentence.")) }
        }
        FeedbackSoundEngine.shared.play(good ? .correct : .incorrect)
        result = true
    }

    private func next() {
        index += 1
        deal()
        guard index >= lines.count else { return }
        let score = Double(right) / Double(max(1, lines.count))
        Task { await container.practiced("sentences", title: LE("رتّب الجملة", "Build the sentence"), domain: .writing, score: score, minutes: 5) }
    }
}
