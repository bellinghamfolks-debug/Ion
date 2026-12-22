import Foundation

/// From A2 the course gradually moves instructions into English on purpose.
/// Learners can choose to keep every instruction in Arabic instead.
enum ArabicInstructionCopy {
    static let preferenceKey = "lesson.arabicInstructions"

    static var isEnabled: Bool {
        !Localizer.shared.isEnglish && UserDefaults.standard.bool(forKey: preferenceKey)
    }

    private static let exact: [String: String] = [
        "New word — listen and learn it from the example.": "كلمة جديدة: استمع إليها وتعلّمها من المثال.",
        "Listen and choose the word you hear.": "استمع ثم اختر الكلمة التي سمعتها.",
        "Lesson intro & key words": "تمهيد الدرس والكلمات الأساسية",
        "Say the sentence aloud, clearly.": "انطق الجملة بصوت واضح.",
        "Lesson review": "مراجعة الدرس",
        "Arrange the words to form the model sentence.": "رتّب الكلمات لتكوين الجملة النموذجية.",
        "Listen to the model sentence, then continue": "استمع إلى الجملة النموذجية ثم تابع",
        "Read the review, then finish the lesson": "اقرأ المراجعة ثم أنهِ الدرس",
        "Listen to the word, then continue": "استمع إلى الكلمة ثم تابع",
        "Listen to the model, then record yourself": "استمع إلى النموذج ثم سجّل صوتك",
        "Play the audio, then choose one": "شغّل الصوت ثم اختر إجابة واحدة",
        "Write the English translation, then check": "اكتب الترجمة الإنجليزية ثم اضغط تحقق",
        "Choose the correct meaning": "اختر المعنى الصحيح",
        "Tap the words in the correct order; you can undo the last one": "اختر الكلمات بالترتيب الصحيح، ويمكنك التراجع عن آخر كلمة",
        "Pick the word that fits the sentence": "اختر الكلمة المناسبة للجملة",
    ]

    /// The Arabic instruction for an English template, when there is one.
    static func arabic(for text: String) -> String? {
        if let match = exact[text] { return match }
        // What does “word” mean?
        if text.hasPrefix("What does “"), text.hasSuffix("” mean?") {
            let word = text.dropFirst("What does “".count).dropLast("” mean?".count)
            return "ما معنى «\(word)»؟"
        }
        return nil
    }
}
