import SwiftUI
import SwiftData
import PrayerKit

/// A passage split into the words that are recited, each knowing its ayah.
struct RecitationPassage {
    struct Word: Identifiable { let id: Int; let text: String; let ayah: Int; let index: Int }
    let words: [Word]
    let ayahs: [Ayah]

    init(ayahs: [Ayah]) {
        self.ayahs = ayahs
        var out: [Word] = []
        for a in ayahs {
            var n = 0
            // Pause marks stand alone in the source; they stay with the word before them.
            for token in a.text.split(separator: " ").map(String.init) {
                if RecitationMatcher.words(token).isEmpty, let last = out.last, last.ayah == a.number {
                    out[out.count - 1] = Word(id: last.id, text: last.text + " " + token, ayah: last.ayah, index: last.index)
                } else {
                    out.append(Word(id: out.count, text: token, ayah: a.number, index: n))
                    n += 1
                }
            }
        }
        words = out
    }
}

/// Recite from memory and see each word appear as it is heard. Words left out or swapped are
/// marked for review. The app says plainly that vowel marks and tajwid are not checked.
struct RecitationCheckView: View {
    let surah: Int
    @State var from: Int
    @State var to: Int
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query private var items: [HifzItem]
    @State private var listener = SpeechListener()
    @State private var passage = RecitationPassage(ayahs: [])
    @State private var result = RecitationResult(words: [], extra: [])
    @State private var closed: [String] = []
    @State private var finished = false
    @State private var hidden = true
    @State private var flagged = 0

    init(surah: Int, from: Int, to: Int) {
        self.surah = surah
        _from = State(initialValue: from)
        _to = State(initialValue: to)
        _items = Query(filter: #Predicate<HifzItem> { $0.surah == surah })
    }

    private var ayahCount: Int { model.content.quran?.surahs.first { $0.id == surah }?.ayahCount ?? to }
    private var name: String { model.content.quran?.surahs.first { $0.id == surah }?.localizedName ?? "" }

    var body: some View {
        List {
            PageSection {
                Text(L10n.t("recite.passage", name, from, to)).font(Theme.headline)
                if !listener.isListening {
                    Stepper(value: $from, in: 1...to) { Text(L10n.t("recite.fromAyah", from)) }
                    Stepper(value: $to, in: from...min(ayahCount, from + 49)) { Text(L10n.t("recite.toAyah", to)) }
                }
                Toggle("recite.hide", systemImage: "eye.slash", isOn: $hidden)
            }
            PageSection {
                words
                if !passage.words.isEmpty, result.reached > 0 {
                    GoldProgressBar(value: Double(result.reached) / Double(passage.words.count), height: 6).accessibilityHidden(true)
                }
            }
            PageSection {
                Button { listener.isListening ? finish() : begin() } label: {
                    Label(listener.isListening ? "recite.stop" : finished ? "recite.again" : "recite.start",
                          systemImage: listener.isListening ? "stop.circle.fill" : "mic.circle.fill")
                        .font(.headline)
                }
                .accessibilityIdentifier("recite.toggle") // l10n-ignore (UI test identifier)
                if let problem = listener.problem { ListeningProblemView(problem: problem) }
                ListeningPrivacyNote(language: "ar-SA")
            } footer: { Text("recite.limits") }
            if finished { summary }
        }
        .mihrabScreen(.quran)
        .navigationTitle("recite.title")
        .navigationBarTitleDisplayMode(.inline)
        .trackScreen("recite")
        .task(id: "\(from)-\(to)") { load() }
        .onDisappear { listener.stop() }
        .accessibilityAction(.magicTap) { listener.isListening ? finish() : begin() }
    }

    // MARK: The words

    private var words: some View {
        var text = Text(verbatim: "")
        for w in passage.words {
            let state = result.words[safe: w.id] ?? .notReached
            var piece = Text(verbatim: w.text)
            switch state {
            case .correct: piece = piece.foregroundColor(MihrabPalette.textPrimary)
            case .different, .missing: piece = piece.foregroundColor(MihrabPalette.redAdaptive).underline()
            case .notReached:
                piece = hidden && !finished ? Text(verbatim: String(repeating: "ـ", count: 4)).foregroundColor(MihrabPalette.textSecondary.opacity(0.35))
                                            : piece.foregroundColor(MihrabPalette.textSecondary.opacity(0.7))
            }
            text = text + piece + Text(verbatim: " ")
            if passage.words[safe: w.id + 1]?.ayah != w.ayah {
                text = text + Text(verbatim: AyahRow.marker(w.ayah) + " ").foregroundColor(MihrabPalette.goldAdaptive)
            }
        }
        return text.font(FontRegistry.quran(scale: model.quranFontScale)).lineSpacing(14)
            .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
            .environment(\.layoutDirection, .rightToLeft)
            .accessibilityLabel(Text(spokenState))
    }

    /// For VoiceOver: how far the recitation has come, not the hidden words themselves.
    private var spokenState: String {
        if hidden && !finished {
            return result.reached == 0 ? L10n.t("recite.a11yHidden", passage.ayahs.count)
                                       : L10n.t("recite.a11yProgress", result.reached, passage.words.count, result.reviewIndices.count)
        }
        return passage.ayahs.map(\.spoken).joined(separator: " ")
    }

    // MARK: Summary

    @ViewBuilder
    private var summary: some View {
        let review = result.reviewIndices
        PageSection("recite.result") {
            Text(resultText).font(.body.weight(.medium))
            ForEach(review.prefix(12), id: \.self) { i in
                if let w = passage.words[safe: i] {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: w.text).font(FontRegistry.quran(scale: 0.9))
                        Text(note(for: i)).font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !review.isEmpty { Text("recite.maybeMisheard").font(.footnote).foregroundStyle(MihrabPalette.textSecondary) }
        }
        PageSection("hifz.title") {
            if let item = current {
                Text(L10n.t("hifz.nextReview", nextReview(item)))
            } else {
                Button { addToHifz() } label: { Label("hifz.addPassage", systemImage: "plus.circle") }
            }
        }
    }

    private var resultText: String {
        if result.reached == 0 { return L10n.t("recite.nothingHeard") }
        if result.reviewIndices.isEmpty { return L10n.t(result.isFinished ? "recite.perfect" : "recite.goodSoFar", result.reached) }
        return L10n.t("recite.toReview", result.reviewIndices.count, result.reached)
    }

    private func note(for i: Int) -> String {
        guard let w = passage.words[safe: i] else { return "" }
        if case .different(let heard) = result.words[i] { return L10n.t("recite.heardInstead", w.ayah, heard) }
        return L10n.t("recite.leftOut", w.ayah)
    }

    // MARK: Listening

    private func load() {
        guard let store = model.content.quran, !listener.isListening else { return }
        passage = RecitationPassage(ayahs: (from...max(from, to)).compactMap { store.ayah(surah: surah, number: $0, style: .simple) })
        result = RecitationResult(words: passage.words.map { _ in .notReached }, extra: [])
        finished = false
    }

    private func begin() {
        load()
        model.audio.stop()
        closed = []
        flagged = 0
        let hints = Array(Set(passage.words.map { ArabicNormalizer.normalize($0.text) })).prefix(100)
        Task {
            await listener.start(language: "ar-SA", hints: Array(hints)) { text, isFinal in heard(text, isFinal: isFinal) }
            if listener.isListening { MisbahaFeedback.shared.tick() }
        }
    }

    private func heard(_ text: String, isFinal: Bool) {
        let now = RecitationMatcher.words(text)
        result = RecitationMatcher.match(expected: passage.words.map(\.text), heard: closed + now)
        if isFinal { closed += now }
        let wrong = result.reviewIndices.count
        if wrong > flagged { Haptics.warning() }
        flagged = wrong
        if result.isFinished { finish() }
    }

    private func finish() {
        guard listener.isListening else { return }
        listener.stop()
        finished = true
        AnalyticsService.shared.count("recitation_check")
        let grade = HifzGrade(accuracy: result.isFinished ? result.accuracy : 0)
        if let item = current, result.reached > 0 {
            item.review(grade, weak: item.weak + weakPlaces)
            try? context.save()
        }
        if result.isFinished && result.reviewIndices.isEmpty { MisbahaFeedback.shared.goalComplete() } else { MisbahaFeedback.shared.done() }
        SpeechService.shared.say(resultText)
    }

    private var weakPlaces: [String] { result.reviewIndices.compactMap { passage.words[safe: $0] }.map { "\($0.ayah):\($0.index)" } }
    private var current: HifzItem? { items.first { $0.from == from && $0.to == to } }

    private func addToHifz() {
        let item = HifzItem(surah: surah, from: from, to: to)
        context.insert(item)
        if result.reached > 0 { item.review(HifzGrade(accuracy: result.isFinished ? result.accuracy : 0), weak: weakPlaces) }
        try? context.save()
        MisbahaFeedback.shared.done()
    }

    private func nextReview(_ item: HifzItem) -> String { HifzView.when(item, now: model.now) }
}

/// The passages being memorised, those due today first. What slips comes back sooner.
struct HifzView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(sort: \HifzItem.dueAt) private var items: [HifzItem]
    @State private var adding = false

    var body: some View {
        let due = items.filter { $0.isDue(at: model.now) }, later = items.filter { !$0.isDue(at: model.now) }
        List {
            if items.isEmpty {
                MessageStateView(systemImage: "book.closed", title: "hifz.emptyTitle", message: "hifz.emptyBody", actionTitle: "hifz.addPassage") { adding = true }
                    .listRowBackground(Color.clear)
            }
            if !due.isEmpty { PageSection(L10n.t("hifz.due", due.count)) { ForEach(due) { row($0) }.onDelete { delete(due, $0) } } }
            if !later.isEmpty { PageSection("hifz.later") { ForEach(later) { row($0) }.onDelete { delete(later, $0) } } }
            if !items.isEmpty { PageSection { Text("hifz.how").font(.footnote).foregroundStyle(MihrabPalette.textSecondary) } }
        }
        .mihrabScreen(.quran)
        .navigationTitle("hifz.title")
        .trackScreen("hifz")
        .toolbar { Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel(Text("hifz.addPassage")) }
        .sheet(isPresented: $adding) { NewHifzSheet() }
    }

    private func delete(_ list: [HifzItem], _ idx: IndexSet) { idx.map { list[$0] }.forEach(context.delete); try? context.save() }

    private func row(_ item: HifzItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: Route.recite(surah: item.surah, from: item.from, to: item.to)) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("recite.passage", model.content.quran?.surahs.first { $0.id == item.surah }?.localizedName ?? "\(item.surah)", item.from, item.to))
                        .font(.body.weight(.semibold))
                    Text(L10n.t("hifz.nextReview", Self.when(item, now: model.now))).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    if let weak = weakest(item) { Text(L10n.t("hifz.weakAyah", weak)).font(.caption).foregroundStyle(MihrabPalette.redAdaptive) }
                    GoldProgressBar(value: item.schedule.strength, height: 5).accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .combine)
            // Without the microphone: recite, then say how it went.
            Menu("hifz.grade") {
                Button("hifz.grade.forgot") { grade(item, .forgot) }
                Button("hifz.grade.hard") { grade(item, .hard) }
                Button("hifz.grade.good") { grade(item, .good) }
                Button("hifz.grade.easy") { grade(item, .easy) }
            }
            .font(.subheadline)
            .frame(minHeight: 44)
        }
    }

    private func grade(_ item: HifzItem, _ g: HifzGrade) {
        item.review(g, weak: g.rawValue >= HifzGrade.good.rawValue ? [] : item.weak)
        try? context.save()
        MisbahaFeedback.shared.done()
        if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(L10n.t("hifz.nextReview", Self.when(item, now: model.now))) }
    }

    /// The ayah that slipped most often.
    private func weakest(_ item: HifzItem) -> Int? {
        let ayahs = item.weak.compactMap { $0.split(separator: ":").first.flatMap { Int($0) } }
        return Dictionary(grouping: ayahs, by: { $0 }).filter { $0.value.count >= 2 }.max { $0.value.count < $1.value.count }?.key
    }

    static func when(_ item: HifzItem, now: Date) -> String {
        if item.isDue(at: now) { return L10n.t("common.today") }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: item.dueAt)).day ?? 0
        return days <= 0 ? L10n.t("common.today") : L10n.t("common.inDays", days)
    }
}

private struct NewHifzSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var surah = 78
    @State private var from = 1
    @State private var to = 5

    var body: some View {
        NavigationStack {
            List {
                Picker("quran.surahs", selection: $surah) {
                    ForEach(model.content.quran?.surahs ?? []) { Text(verbatim: "\($0.id). \($0.localizedName)").tag($0.id) }
                }
                .onChange(of: surah) { _, _ in from = 1; to = min(5, count) }
                Stepper(value: $from, in: 1...max(1, count)) { Text(L10n.t("recite.fromAyah", from)) }
                    .onChange(of: from) { _, v in to = min(max(to, v), v + 49) }
                Stepper(value: $to, in: from...max(from, min(count, from + 49))) { Text(L10n.t("recite.toAyah", to)) }
            }
            .mihrabScreen(.quran)
            .navigationTitle("hifz.addPassage")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { context.insert(HifzItem(surah: surah, from: from, to: to)); try? context.save(); dismiss() }
                }
            }
        }
    }

    private var count: Int { model.content.quran?.surahs.first { $0.id == surah }?.ayahCount ?? 7 }
}
