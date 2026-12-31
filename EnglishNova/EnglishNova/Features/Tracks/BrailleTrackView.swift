import SwiftUI

/// English braille for people who read Arabic braille: each letter by its dots, then common wordsigns.
struct BrailleTrackView: View {
    struct Sign: Identifiable {
        let text: String
        let dots: String
        var id: String { text }
        /// The Unicode braille cells, which a braille display shows exactly as dots.
        var cells: String {
            String(String.UnicodeScalarView(dots.split(separator: " ").compactMap { cell in
                UnicodeScalar(UInt32(0x2800 + cell.compactMap(\.wholeNumberValue).reduce(0) { $0 | (1 << ($1 - 1)) }))
            }))
        }
    }

    /// Letters in the order they build on each other: the second line adds dot 3, the third adds dots 3 and 6.
    static let letters: [Sign] = {
        let base = ["1", "12", "14", "145", "15", "124", "1245", "125", "24", "245"]
        let first = zip("abcdefghij", base).map { Sign(text: String($0), dots: $1) }
        let second = zip("klmnopqrst", base).map { Sign(text: String($0), dots: String(($1 + "3").sorted())) }
        let third = zip("uvxyz", base).map { Sign(text: String($0), dots: $1 + "36").sorted }
        return first + second + third + [Sign(text: "w", dots: "2456")]
    }()

    /// One letter standing alone for a whole word, plus five whole-word signs (Unified English Braille).
    static let words: [Sign] = [
        ("but", "12"), ("can", "14"), ("do", "145"), ("every", "15"), ("from", "124"), ("go", "1245"), ("have", "125"), ("just", "245"),
        ("knowledge", "13"), ("like", "123"), ("more", "134"), ("not", "1345"), ("people", "1234"), ("quite", "12345"), ("rather", "1235"),
        ("so", "234"), ("that", "2345"), ("us", "136"), ("very", "1236"), ("will", "2456"), ("it", "1346"), ("you", "13456"), ("as", "1356"),
        ("and", "12346"), ("for", "123456"), ("of", "12356"), ("the", "2346"), ("with", "23456")
    ].map { Sign(text: $0.0, dots: $0.1) }

    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var question: Sign?
    @State private var choices: [Sign] = []
    @State private var streak = 0
    @State private var usesWords = false

    var body: some View {
        List {
            Section {
                Text(LE("تعرض هذه الصفحة النقاط نفسها على السطر الإلكتروني. إن كان جهازك يترجم النص إلى برايل مختصر فاختر الإنجليزية الموحدة من إعدادات برايل في VoiceOver.",
                        "This page sends the exact dots to a braille display. If your display contracts text, choose Unified English in VoiceOver's braille settings."))
            }
            Section(LE("اختبر نفسك", "Test yourself")) {
                Toggle(LE("اختبرني في اختصارات الكلمات", "Quiz me on wordsigns"), isOn: $usesWords).onChange(of: usesWords) { _, _ in next() }
                if let question {
                    Text(LfE("النقاط %@", "Dots %@", spoken(question))).font(.title2.bold())
                    Text(question.cells).font(.largeTitle).accessibilityLabel(LE("الرمز على السطر الإلكتروني", "The sign on your display")).accessibilityValue(question.cells)
                    ForEach(choices) { choice in Button { answer(choice) } label: { SpokenEnglish(choice.text).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) } }
                    Text(LfE("إجابات صحيحة متتالية: %@", "Correct in a row: %@", "\(streak)"))
                }
            }
            Section(LE("الحروف", "Letters")) { ForEach(Self.letters) { row($0) } }
            Section(LE("كلمات برمز واحد", "Words in one cell")) { ForEach(Self.words) { row($0) } }
        }
        .diagnosticsScreen("Braille")
        .navigationTitle(LE("القراءة بنقاط برايل الإنجليزية", "English braille"))
        .onAppear { if question == nil { next() } }
    }

    private func spoken(_ sign: Sign) -> String { sign.dots.map(String.init).joined(separator: LE(" و", ", ")) }

    private func row(_ sign: Sign) -> some View {
        Button { textToSpeech.speak(sign.text, accent: settings.accentVariant) } label: {
            HStack {
                SpokenEnglish(sign.text).fontWeight(.bold)
                Spacer()
                Text(LfE("النقاط %@", "Dots %@", spoken(sign)))
                Text(sign.cells).font(.title2).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func next() {
        let pool = usesWords ? Self.words : Self.letters
        question = pool.filter { $0.text != question?.text }.randomElement()
        guard let question else { return }
        choices = ([question] + pool.filter { $0.text != question.text }.shuffled().prefix(3)).shuffled()
    }

    private func answer(_ choice: Sign) {
        guard let question else { return }
        let right = choice.text == question.text
        streak = right ? streak + 1 : 0
        FeedbackSoundEngine.shared.play(right ? .correct : .incorrect)
        AccessibilityNotification.Announcement(right ? LE("صحيح", "Correct") : LfE("هذا هو %@", "That is %@", question.text)).post()
        if streak == 10 {
            Task { await container.finishedLibrary(usesWords ? "braille-words" : "braille-letters", title: LE("برايل الإنجليزية", "English braille"), domain: .reading, level: "A0", score: 1, minutes: 4) }
        }
        next()
    }
}

private extension BrailleTrackView.Sign {
    var sorted: BrailleTrackView.Sign { .init(text: text, dots: String(dots.sorted())) }
}
