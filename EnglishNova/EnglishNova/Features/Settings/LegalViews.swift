import SwiftUI

private struct LegalDocumentView: View {
    let title: String
    let intro: String
    let sections: [LegalSection]

    var body: some View {
        List {
            Section {
                Text(intro)
                Text(LegalDocuments.updated).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.paragraphs, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                } header: {
                    Text(section.title).font(.headline).foregroundStyle(.primary).textCase(nil).accessibilityAddTraits(.isHeader)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyView: View {
    var body: some View { LegalDocumentView(title: L("سياسة الخصوصية"), intro: LegalDocuments.privacyIntro, sections: LegalDocuments.privacy) }
}

struct TermsOfUseView: View {
    var body: some View { LegalDocumentView(title: LE("الشروط والأحكام", "Terms and Conditions"), intro: LegalDocuments.termsIntro, sections: LegalDocuments.terms) }
}

struct AccessibilityStatementView: View {
    var body: some View { LegalDocumentView(title: L("بيان الوصولية"), intro: LegalDocuments.accessibilityIntro, sections: LegalDocuments.accessibility) }
}
