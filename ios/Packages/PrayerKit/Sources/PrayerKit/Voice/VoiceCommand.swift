import Foundation

/// What a spoken sentence asks for.
public enum VoiceCommand: Sendable, Equatable {
    case timeOf(Prayer)
    case nextPrayer
    case logPrayer(Prayer?)
    case daySummary
    case hijriDate
    case openQibla
    case openMisbaha
    case openAdhkar(String)
    case openSurah(Int)
    case playSurah(Int)
    case continueReading
    case stopAudio
    case help
}

/// Understands short commands in the app's seven languages, on the device, by their words.
public struct VoiceCommandParser: Sendable {
    /// Surah number → its names (any language).
    private let surahs: [(number: Int, name: String)]

    public init(surahNames: [Int: [String]]) {
        surahs = surahNames
            .flatMap { n, names in names.map { (number: n, name: Self.clean($0)) } }
            .filter { $0.name.count >= 1 }
            // Longer names first, so "المؤمنون" is not taken for a shorter one inside it.
            .sorted { ($0.name.count, $1.number) > ($1.name.count, $0.number) }
    }

    static let prayers: [(Prayer, [String])] = [
        (.fajr, ["الفجر", "فجر", "الصبح", "fajr", "subuh", "sabah", "imsak", "فجر", "بامداد", "ফজর"]),
        (.sunrise, ["الشروق", "شروق", "sunrise", "terbit", "syuruk", "gunes", "طلوع", "সূর্যোদয়"]),
        (.dhuhr, ["الظهر", "ظهر", "dhuhr", "zuhr", "dhuhur", "zuhur", "dzuhur", "ogle", "noon", "যোহর", "জোহর"]),
        (.asr, ["العصر", "عصر", "asr", "ashar", "ikindi", "আসর"]),
        (.maghrib, ["المغرب", "مغرب", "maghrib", "magrib", "aksam", "sunset", "মাগরিব"]),
        (.isha, ["العشاء", "عشاء", "عشا", "isha", "isya", "yatsi", "এশা", "ইশা"]),
    ]

    private static let words: [(String, [String])] = [
        ("log", ["صليت", "سجل", "اديت", "i prayed", "prayed", "log", "kildim", "kaydet", "sudah salat", "sudah shalat", "sudah sholat", "catat",
                 "پڑھ لی", "پڑھی", "ادا کی", "خواندم", "ثبت", "পড়েছি", "আদায় করেছি"]),
        ("summary", ["ملخص", "لخص", "يومي", "وش بقي", "ماذا بقي", "summary", "my day", "ozet", "ringkasan", "خلاصہ", "خلاصه", "সারাংশ", "সারসংক্ষেপ"]),
        ("hijri", ["هجري", "التاريخ", "كم اليوم", "hijri", "islamic date", "date today", "hicri", "tarih", "hijriah", "tanggal", "تاریخ", "ہجری", "হিজরি", "তারিখ"]),
        ("qibla", ["القبله", "قبله", "qibla", "kible", "kiblat", "কিবলা"]),
        ("misbaha", ["المسبحه", "مسبحه", "سبحه", "تسبيح", "اسبح", "tasbeeh", "tasbih", "misbaha", "tesbih", "تسبیح", "তাসবিহ"]),
        ("adhkar", ["اذكار", "الاذكار", "ذكر", "adhkar", "azkar", "zikir", "zikr", "dzikir", "remembrance", "اذکار", "জিকির", "যিকির"]),
        ("continue", ["اكمل القراءه", "اكمل القران", "اين وقفت", "وين وقفت", "تابع القراءه", "continue reading", "resume reading", "okumaya devam",
                      "lanjutkan", "جاری رکھ", "ادامه", "পড়া চালিয়ে"]),
        ("stop", ["توقف", "اوقف", "وقف", "قف", "stop", "pause", "dur", "durdur", "berhenti", "رک جاؤ", "بند کرو", "متوقف", "থামো", "থামাও"]),
        ("help", ["مساعده", "ماذا اقول", "وش اقول", "ساعدني", "help", "what can i say", "yardim", "bantuan", "مدد", "راهنما", "সাহায্য"]),
        ("play", ["شغل", "اسمعني", "سمعني", "تلاوه", "اقرا لي", "play", "listen", "recite", "cal", "dinlet", "putar", "dengarkan", "چلاؤ", "سناؤ", "پخش", "بخوان", "চালাও", "শোনাও"]),
        ("surah", ["سوره", "surah", "sura", "suresi", "surat", "সূরা", "সুরা"]),
        ("open", ["افتح", "open", "ac", "buka", "کھولو", "باز", "খোলো"]),
        ("next", ["القادمه", "الجايه", "التاليه", "كم باقي", "كم بقي", "متي الصلاه", "متي الاذان", "next", "how long", "sonraki", "siradaki",
                  "ne kadar kaldi", "berikutnya", "selanjutnya", "اگلی", "بعدی", "پরবর্তী", "পরবর্তী", "পরের"]),
        ("morning", ["الصباح", "صباح", "morning", "sabah", "pagi", "صبح", "সকাল"]),
        ("evening", ["المساء", "مساء", "evening", "aksam", "petang", "sore", "شام", "عصر", "সন্ধ্যা"]),
        ("sleep", ["النوم", "نوم", "sleep", "uyku", "tidur", "سونے", "خواب", "ঘুম"]),
        ("after", ["بعد الصلاه", "after prayer", "namazdan sonra", "setelah salat", "setelah shalat", "نماز کے بعد", "بعد از نماز", "নামাজের পর"]),
    ]

    private static let cleaned: [String: [String]] = Dictionary(uniqueKeysWithValues: words.map { ($0.0, $0.1.map(clean)) })
    private static let cleanedPrayers: [(Prayer, [String])] = prayers.map { ($0.0, $0.1.map(clean)) }

    static func clean(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .replacingOccurrences(of: "ı", with: "i")
        // Bengali vowel signs are marks; folding may drop them, on both sides alike.
        let kept = folded.unicodeScalars.map { s -> Character in
            CharacterSet.letters.contains(s) || CharacterSet.decimalDigits.contains(s) || CharacterSet.nonBaseCharacters.contains(s)
                ? Character(s) : " "
        }
        // Urdu letters that Arabic writes differently (ظہر / ظهر، سورۃ، کے).
        let letters: [Character: Character] = ["ہ": "ه", "ھ": "ه", "ۃ": "ه", "ے": "ي", "ۂ": "ه"]
        return ArabicNormalizer.normalize(String(String(kept).precomposedStringWithCanonicalMapping.map { letters[$0] ?? $0 }))
    }

    public func parse(_ sentence: String) -> VoiceCommand? {
        let text = Self.clean(sentence)
        guard !text.isEmpty else { return nil }
        let padded = " " + text + " "
        // Longer words may carry an ending ("özeti", "সন্ধ্যার", "zikri").
        func says(_ group: String) -> Bool {
            (Self.cleaned[group] ?? []).contains { padded.contains(" " + $0 + " ") || ($0.contains(" ") && padded.contains(" " + $0)) || ($0.unicodeScalars.count >= 4 && !$0.contains(" ") && Self.hasWord(startingWith: $0, in: padded)) }
        }
        let prayer = Self.cleanedPrayers.first { _, names in names.contains { padded.contains(" " + $0 + " ") || padded.contains(" و" + $0 + " ") || padded.contains(" ل" + $0 + " ") } }?.0

        if says("help") { return .help }
        if says("log"), !says("open") { return .logPrayer(prayer == .sunrise ? nil : prayer) }
        if says("continue") { return .continueReading }
        if says("adhkar") {
            if says("after") { return .openAdhkar("afterPrayer") }
            if says("sleep") { return .openAdhkar("sleep") }
            if says("evening") { return .openAdhkar("evening") }
            return .openAdhkar("morning")
        }
        let wantsPlay = says("play")
        if says("surah") || wantsPlay || says("open") {
            if let n = surah(in: padded, needsWord: !says("surah")) { return wantsPlay ? .playSurah(n) : .openSurah(n) }
        }
        if says("qibla") { return .openQibla }
        if says("misbaha") { return .openMisbaha }
        if says("summary") { return .daySummary }
        if says("stop") { return .stopAudio }
        if says("next") { return prayer.map { .timeOf($0) } ?? .nextPrayer }
        if let prayer { return .timeOf(prayer) }
        if says("hijri") { return .hijriDate }
        return nil
    }

    /// Compared by code point: an ending may join the word's last letter into one character.
    private static func hasWord(startingWith start: String, in text: String) -> Bool {
        text.split(separator: " ").contains { Array($0.unicodeScalars).starts(with: Array(start.unicodeScalars)) }
    }

    private func surah(in padded: String, needsWord: Bool) -> Int? {
        for s in surahs where padded.contains(" " + s.name + " ") {
            // One-letter names (ق، ص) only after the word "surah".
            if s.name.count <= 2 && needsWord { continue }
            return s.number
        }
        let digits = padded.split(separator: " ").compactMap { word -> Int? in
            let western = word.unicodeScalars.map { s -> String in
                (0x0660...0x0669).contains(s.value) ? String(s.value - 0x0660) : (0x06F0...0x06F9).contains(s.value) ? String(s.value - 0x06F0)
                    : (0x09E6...0x09EF).contains(s.value) ? String(s.value - 0x09E6) : String(s)
            }.joined()
            return Int(western)
        }
        if !needsWord, let n = digits.first, (1...114).contains(n) { return n }
        return nil
    }
}
