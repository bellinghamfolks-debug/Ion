import Foundation

/// Normalizes Arabic text for search so that a query typed without diacritics
/// matches Quran and Hadith text written with full diacritics.
///
/// The same rules are applied by `content/build_content.py` when the search
/// column of the content database is generated. Keep both in sync.
public enum ArabicNormalizer {

    /// Removes harakat, Quranic annotation marks and tatweel, and unifies letter variants.
    public static func normalize(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        var last: UInt32 = 0 // last letter kept, before mapping
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if v == 0x0670 {
                // A dagger alef is read as alef (ٱلْعَٰلَمِينَ = العالمين), except over ى, و or ي (مُوسَىٰ).
                if ![0x0649, 0x0648, 0x064A].contains(last) {
                    out.append(Unicode.Scalar(0x0627)!)
                    last = 0x0627
                }
                continue
            }
            let before = out.count
            defer { if out.count > before { last = v } } // only letters that were kept
            switch v {
            case 0x0610...0x061A, // Quranic honorifics and small marks
                 0x064B...0x065F, // harakat, shadda, sukun, etc.
                 0x06D6...0x06ED, // Quranic annotation signs and small letters
                 0x0640,          // tatweel
                 0x08D3...0x08FF: // extended Arabic marks
                continue
            case 0x0622, 0x0623, 0x0625, 0x0671, 0x0672, 0x0673: // آ أ إ ٱ and variants
                out.append(Unicode.Scalar(0x0627)!)               // ا
            case 0x0649:                                          // ى
                out.append(Unicode.Scalar(0x064A)!)               // ي
            case 0x0629:                                          // ة
                out.append(Unicode.Scalar(0x0647)!)               // ه
            case 0x0624:                                          // ؤ
                out.append(Unicode.Scalar(0x0648)!)               // و
            case 0x0626:                                          // ئ
                out.append(Unicode.Scalar(0x064A)!)               // ي
            case 0x0621:                                          // ء
                continue
            case 0x06CC:                                          // Farsi yeh
                out.append(Unicode.Scalar(0x064A)!)
            case 0x06A9:                                          // keheh
                out.append(Unicode.Scalar(0x0643)!)
            default:
                out.append(scalar)
            }
        }
        // Collapse whitespace.
        let s = String(out)
        return s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Converts Western digits to Arabic-Indic digits (for display when the user prefers them).
    public static func arabicIndicDigits(_ text: String) -> String {
        let map: [Character: Character] = ["0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
                                           "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"]
        return String(text.map { map[$0] ?? $0 })
    }
}
