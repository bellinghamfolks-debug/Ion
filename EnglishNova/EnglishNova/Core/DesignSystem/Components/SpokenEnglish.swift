import SwiftUI

/// English inside an Arabic interface.
///
/// VoiceOver reads it with an English voice, a braille display uses English braille, and it is laid out left to
/// right. Text that mixes both languages gives each part its own language, so neither is read with the wrong voice.
struct SpokenEnglish: View {
    private let text: String
    private var weight: Font.Weight?

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(Self.attributed(text))
            .fontWeight(weight)
            .environment(\.layoutDirection, Self.hasArabic(text) ? .rightToLeft : .leftToRight)
    }

    func fontWeight(_ weight: Font.Weight) -> SpokenEnglish {
        var copy = self
        copy.weight = weight
        return copy
    }

    static func hasArabic(_ text: String) -> Bool { text.unicodeScalars.contains { isArabic($0) } }

    private static func isArabic(_ scalar: Unicode.Scalar) -> Bool { (0x0600...0x06FF).contains(scalar.value) }
    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        (0x41...0x5A).contains(scalar.value) || (0x61...0x7A).contains(scalar.value) || (0xC0...0x24F).contains(scalar.value)
    }

    /// Runs of one language each. Digits, spaces and punctuation stay with the run they follow.
    static func runs(_ text: String) -> [(text: String, isArabic: Bool)] {
        var output: [(text: String, isArabic: Bool)] = []
        for character in text {
            let scalars = character.unicodeScalars
            let kind: Bool? = scalars.contains(where: isArabic) ? true : (scalars.contains(where: isLatin) ? false : nil)
            if let kind, let last = output.last, last.isArabic != kind, last.text.unicodeScalars.contains(where: { isArabic($0) || isLatin($0) }) {
                output.append((String(character), kind))
            } else if output.isEmpty {
                output.append((String(character), kind ?? false))
            } else {
                output[output.count - 1].text.append(character)
                if let kind { output[output.count - 1].isArabic = kind }
            }
        }
        return output
    }

    static func attributed(_ text: String) -> AttributedString {
        var result = AttributedString()
        for run in runs(text) {
            var part = AttributedString(run.text)
            part.languageIdentifier = run.isArabic ? "ar" : "en-US"
            result += part
        }
        return result
    }
}

/// A word with its meaning: double-tap hears it, and VoiceOver actions save it or hear its example.
struct WordRow: View {
    let english: String
    let arabic: String
    var example = ""

    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var saved = false

    var body: some View {
        Button { textToSpeech.speak(english, accent: settings.accentVariant) } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(AppTheme.brand).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    SpokenEnglish(english).fontWeight(.semibold)
                    if !arabic.isEmpty { Text(arabic).foregroundStyle(.secondary) }
                    if !example.isEmpty { SpokenEnglish(example).font(.subheadline) }
                }
                Spacer(minLength: 0)
                if saved { Image(systemName: "checkmark.circle.fill").foregroundStyle(AppTheme.success).accessibilityLabel(LE("محفوظة", "Saved")) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(LE("انقر مرتين لسماعها", "Double-tap to hear it"))
        .accessibilityAction(named: LE("احفظها في المراجعة", "Save to review")) { save() }
        .accessibilityAction(named: LE("اسمع المثال", "Hear the example")) {
            if !example.isEmpty { textToSpeech.speak(example, accent: settings.accentVariant) }
        }
        .contextMenu {
            Button(LE("احفظها في المراجعة", "Save to review"), systemImage: "plus.circle") { save() }
        }
    }

    private func save() {
        guard !arabic.isEmpty, !saved else { return }
        saved = true
        FeedbackSoundEngine.shared.play(.saved)
        AccessibilityNotification.Announcement(LE("حُفظت في المراجعة", "Saved to your review")).post()
        Task {
            await container.vocabularyRepository.add(words: [
                VocabularyWord(id: "saved-" + english.lowercased().replacingOccurrences(of: " ", with: "-"), english: english, arabic: arabic,
                               example: example, exampleArabic: "", partOfSpeech: "", phonetic: nil)
            ])
        }
    }
}
