import Foundation

/// Makes the noun after a number agree with it. Arabic has five forms: "صفحة واحدة", "صفحتين",
/// "٣ صفحات", "١١ صفحة", "١٠٠ صفحة"; a fixed string can only be right for one of them.
public enum CountedNoun {
    private struct Forms { let one, two, few, many, hundred: String }

    /// Every spelling a string may use, with the forms it stands for. Longer phrases come first.
    private static let arabic: [(written: [String], forms: Forms)] = [
        (["أيام متتالية"], Forms(one: "يوم واحد", two: "يومين متتاليين", few: "أيام متتالية", many: "يومًا متتاليًا", hundred: "يوم متتالٍ")),
        (["أيام مكتملة"], Forms(one: "يوم واحد مكتمل", two: "يومين مكتملين", few: "أيام مكتملة", many: "يومًا مكتملًا", hundred: "يوم مكتمل")),
        (["صلوات باقية"], Forms(one: "صلاة واحدة باقية", two: "صلاتين باقيتين", few: "صلوات باقية", many: "صلاة باقية", hundred: "صلاة باقية")),
        (["صلاة مسجّلة"], Forms(one: "صلاة واحدة مسجّلة", two: "صلاتين مسجّلتين", few: "صلوات مسجّلة", many: "صلاة مسجّلة", hundred: "صلاة مسجّلة")),
        (["يومًا", "أيام", "يوم"], Forms(one: "يوم واحد", two: "يومين", few: "أيام", many: "يومًا", hundred: "يوم")),
        (["جزءًا", "أجزاء", "جزء"], Forms(one: "جزء واحد", two: "جزأين", few: "أجزاء", many: "جزءًا", hundred: "جزء")),
        (["كيلومترًا", "كيلومترات", "كيلومتر"], Forms(one: "كيلومتر واحد", two: "كيلومترين", few: "كيلومترات", many: "كيلومترًا", hundred: "كيلومتر")),
        (["حديثًا", "أحاديث"], Forms(one: "حديث واحد", two: "حديثين", few: "أحاديث", many: "حديثًا", hundred: "حديث")),
        (["ذكرًا", "أذكار"], Forms(one: "ذكر واحد", two: "ذكرين", few: "أذكار", many: "ذكرًا", hundred: "ذكر")),
        feminine("صفحة", "صفحتين", "صفحات"), feminine("آية", "آيتين", "آيات"), feminine("درجة", "درجتين", "درجات"),
        feminine("دقيقة", "دقيقتين", "دقائق"), feminine("ركعة", "ركعتين", "ركعات"), feminine("نتيجة", "نتيجتين", "نتائج"),
        feminine("كلمة", "كلمتين", "كلمات"), feminine("دورة", "دورتين", "دورات"), feminine("مرة", "مرتين", "مرات"),
        feminine("صلاة", "صلاتين", "صلوات"), feminine("نجمة", "نجمتين", "نجوم"),
    ]

    private static func feminine(_ one: String, _ two: String, _ few: String) -> (written: [String], forms: Forms) {
        ([few, one], Forms(one: one + " واحدة", two: two, few: few, many: one, hundred: one))
    }

    private static let lookup: [String: Forms] = {
        var d: [String: Forms] = [:]
        for entry in arabic { for w in entry.written { d[w] = entry.forms } }
        return d
    }()

    /// A whole number, a space, then one of the nouns as a whole word.
    private static let pattern: NSRegularExpression? = {
        let nouns = arabic.flatMap(\.written).map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        return try? NSRegularExpression(pattern: "(?<![0-9٠-٩.,:/٫٬])([0-9٠-٩]+(?:[,٬][0-9٠-٩]{3})*)[ \u{00A0}](\(nouns))(?![\\p{L}\\p{M}])")
    }()

    public static func arabic(_ text: String) -> String {
        guard let pattern else { return text }
        let ns = text as NSString
        var out = text
        for m in pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
            let number = ns.substring(with: m.range(at: 1))
            let digits = number.compactMap(\.wholeNumberValue).map(String.init).joined()
            guard let n = Int(digits), let forms = lookup[ns.substring(with: m.range(at: 2))], let r = Range(m.range, in: out) else { continue }
            let phrase: String
            switch (n, n % 100) {
            case (1, _): phrase = forms.one
            case (2, _): phrase = forms.two
            case (_, 3...10): phrase = "\(number) \(forms.few)"
            case (_, 11...99): phrase = "\(number) \(forms.many)"
            default: phrase = "\(number) \(forms.hundred)"
            }
            out.replaceSubrange(r, with: phrase)
        }
        return out
    }
}
