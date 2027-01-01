import Foundation

/// Names in a spoken sentence. Speech recognition writes a name as it pleases ("Sarah" for Sara, "rumor" for Omar), and that says nothing about how
/// the learner spoke. So a name is never marked, never counted as a mistake, and never a reason to call a sentence wrong.
enum SpokenNames {
    /// People of the course. Needed for a name at the beginning of a sentence, where every word has a capital.
    static let people: Set<String> = [
        "abdullah", "omar", "sara", "sarah", "lina", "ali", "sami", "karim", "nora", "clara", "maya", "khalid", "mona", "amal", "tariq", "layla", "leila", "huda", "ben", "jack",
        "elena", "ellen", "marcus", "daniel", "julian", "walter", "ingrid", "hannah", "rosa", "desmond", "paul", "tom", "alistair", "toby", "ruth", "pilar", "liam", "frank",
        "fiona", "lena", "joe", "imani", "helen", "salem", "edward", "peter", "mina", "salma", "ana", "dina", "sam", "noah", "iris", "owen", "dana", "milo", "eva", "henrik",
        "miriam", "marco", "nell", "yusuf", "leo", "yara", "ines", "milton", "joel", "rachel", "tara", "evelyn", "lily", "adam", "philippa", "victor", "faisal", "joan", "oscar",
        "idris", "farah", "muna", "chloe", "david", "mansoor", "ahmed", "mohammed", "fatima", "aisha", "hassan"
    ]
    /// Words with a capital that are worth saying well.
    private static let words: Set<String> = [
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "mondays", "tuesdays", "wednesdays", "thursdays", "fridays", "saturdays", "sundays",
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "english", "arabic", "french", "spanish", "german", "indian", "british", "american", "italian", "chinese", "japanese", "saudi", "egyptian", "mr", "mrs", "ms", "god", "internet"
    ]

    /// The names in `sentence`, in small letters.
    static func of(_ sentence: String) -> Set<String> {
        var names = Set<String>(), isFirst = true
        for raw in sentence.split(whereSeparator: \.isWhitespace) {
            let word = raw.trimmingCharacters(in: CharacterSet.letters.inverted), plain = word.lowercased().replacingOccurrences(of: "’", with: "'")
            guard let first = word.first else { continue }
            let bare = plain.hasSuffix("'s") ? String(plain.dropLast(2)) : plain
            let isCapital = first.isUppercase && bare != "i" && !bare.hasPrefix("i'") && !words.contains(bare)
            if people.contains(bare) && first.isUppercase || isCapital && !isFirst { names.insert(plain) }
            isFirst = raw.last.map { ".!?:".contains($0) } ?? false
        }
        return names
    }

    /// What was heard, with the names of `target` put right wherever something was said in their place.
    static func corrected(_ heard: String, for target: String) -> String {
        let names = of(target)
        return names.isEmpty ? heard : PronunciationAnalyzer.heard(heard, for: target, names: names).joined(separator: " ")
    }
}
