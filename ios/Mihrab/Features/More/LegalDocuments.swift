import SwiftUI

/// The privacy policy and the terms of use. The wording lives in `content/data/legal/*.md` and is
/// built into `legal.json` by `content/data/build_legal.py`; it states what the app and its server
/// do, so the two change together. Arabic is the authoritative version; the other interface
/// languages show the English one.
enum LegalDocument: String, Identifiable {
    case privacy, terms
    var id: String { rawValue }

    struct Text: Decodable, Sendable {
        struct Article: Decodable, Sendable { let title: String; let clauses: [Clause] }
        struct Clause: Decodable, Sendable { let text: String; let items: [String] }
        let preamble: String
        let articles: [Article]
    }

    private struct Library: Decodable, Sendable {
        let effective: String
        let privacy, terms: [String: Text]
    }

    private static let library: Library? = {
        guard let url = Bundle.main.url(forResource: "legal", withExtension: "json", subdirectory: "Content")
                ?? Bundle.main.url(forResource: "legal", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Library.self, from: data)
    }()

    static var effective: String { library?.effective ?? "" }

    /// "28 December 2026", in the document's own language.
    static func effectiveText(arabic: Bool) -> String {
        let read = DateFormatter()
        read.locale = Locale(identifier: "en_US_POSIX") // l10n-ignore (date format)
        read.dateFormat = "yyyy-MM-dd" // l10n-ignore (date format)
        guard let date = read.date(from: effective) else { return effective }
        let write = DateFormatter()
        write.locale = Locale(identifier: arabic ? "ar_SA@calendar=gregorian;numbers=arab" : "en_GB") // l10n-ignore (locale names)
        write.dateStyle = .long
        return write.string(from: date)
    }

    var titleKey: LocalizedStringKey { self == .privacy ? "legal.privacy.title" : "legal.terms.title" }

    func text(arabic: Bool) -> Text? {
        (self == .privacy ? Self.library?.privacy : Self.library?.terms)?[arabic ? "ar" : "en"]
    }
}

/// A legal document set as one: a dated title, then numbered articles with numbered clauses and
/// lettered items. Every article is a heading, and a menu goes straight to any of them.
struct LegalDocumentView: View {
    let document: LegalDocument
    private let arabic = L10n.isArabic

    var body: some View {
        let text = document.text(arabic: arabic)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heading(preamble: text?.preamble ?? "")
                    ForEach(Array((text?.articles ?? []).enumerated()), id: \.offset) { index, article in
                        ArticleView(number: index + 1, article: article, arabic: arabic).id(index)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 24)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(Array((text?.articles ?? []).enumerated()), id: \.offset) { index, article in
                            Button("\(number(index + 1)). \(article.title)") { proxy.scrollTo(index, anchor: .top) }
                        }
                    } label: { Image(systemName: "list.number") }
                        .accessibilityLabel(Text("legal.articles"))
                }
            }
        }
        // The words are Arabic or English whatever the interface language is.
        .environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
        .background(MihrabPalette.surface.ignoresSafeArea())
        .mihrabScreen(.more)
        .navigationTitle(document.titleKey)
        .navigationBarTitleDisplayMode(.inline)
        .trackScreen("legal_\(document.rawValue)")
    }

    private func heading(preamble: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(document.titleKey).font(Theme.display(32)).foregroundStyle(MihrabPalette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(L10n.t("legal.effective", LegalDocument.effectiveText(arabic: arabic))).font(.subheadline).foregroundStyle(MihrabPalette.textSecondary)
            if !arabic && L10n.languageCode != "en" {
                Text("legal.englishNotice").font(.subheadline).foregroundStyle(MihrabPalette.textSecondary)
            }
            Text(preamble).font(.body).lineSpacing(5).foregroundStyle(MihrabPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.top, 8)
        }
        .padding(.bottom, 24)
    }

    private func number(_ n: Int) -> String { ArticleView.digits(n, arabic: arabic) }
}

private struct ArticleView: View {
    let number: Int
    let article: LegalDocument.Text.Article
    let arabic: Bool

    static func digits(_ n: Int, arabic: Bool) -> String {
        n.formatted(.number.grouping(.never).locale(Locale(identifier: arabic ? "ar@numbers=arab" : "en"))) // l10n-ignore (locale names)
    }

    private static let arabicLetters = ["أ", "ب", "ج", "د", "هـ", "و", "ز", "ح", "ط", "ي", "ك", "ل", "م", "ن"] // l10n-ignore (item letters)
    private static let latinLetters = "abcdefghijklmn".map(String.init) // l10n-ignore (item letters)

    private func letter(_ i: Int) -> String {
        let all = arabic ? Self.arabicLetters : Self.latinLetters
        return all[min(i, all.count - 1)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Rectangle().fill(MihrabPalette.hairline).frame(height: 1).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(arabic ? "المادة \(Self.digits(number, arabic: true))" : "Article \(number)") // l10n-ignore (the document's own language)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(MihrabPalette.textSecondary)
                Text(article.title).font(Theme.title).foregroundStyle(MihrabPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ForEach(Array(article.clauses.enumerated()), id: \.offset) { index, clause in
                VStack(alignment: .leading, spacing: 8) {
                    line("\(Self.digits(index + 1, arabic: arabic)).", clause.text)
                    ForEach(Array(clause.items.enumerated()), id: \.offset) { i, item in
                        line("\(letter(i)))", item).padding(.leading, 24)
                    }
                }
            }
        }
        .padding(.bottom, 28)
    }

    private func line(_ mark: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(mark).font(.body.weight(.semibold)).foregroundStyle(MihrabPalette.textSecondary)
                .frame(minWidth: 20, alignment: .leading)
            Text(text).font(.body).lineSpacing(5).foregroundStyle(MihrabPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}
