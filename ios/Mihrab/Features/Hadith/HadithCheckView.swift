import SwiftUI
import PrayerKit

/// Paste a hadith that is going around and see whether it is in a trusted, licensed collection,
/// with its grade. Not finding it is said plainly to be no verdict on it.
struct HadithCheckView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var text = ""
    @State private var result: HadithCheck?
    @State private var error: String?
    @State private var loading = false
    @FocusState private var focused: Bool

    private struct Query: Encodable, Sendable { let text: String }

    var body: some View {
        List {
            PageSection {
                TextField("hadithCheck.prompt", text: $text, axis: .vertical).lineLimit(3...10).focused($focused)
                PasteButton(payloadType: String.self) { items in
                    let pasted = items.first ?? ""
                    Task { @MainActor in text = String(pasted.prefix(3000)); check() }
                }
                Button { check() } label: { Label("hadithCheck.check", systemImage: "checkmark.seal") }
                    .disabled(loading || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 8)
            } footer: { Text("hadithCheck.footer") }
            if loading { HStack(spacing: 12) { ProgressView(); Text("hadithCheck.checking") }.accessibilityElement(children: .combine) }
            if let error { Text(error).foregroundStyle(MihrabPalette.redAdaptive) }
            if let result {
                if result.matches.isEmpty {
                    PageSection("hadithCheck.result") {
                        Text(L10n.t("hadithCheck.notFound", result.size)).font(.body.weight(.medium))
                        Text("hadithCheck.notFoundMeaning").font(.callout).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
                ForEach(result.matches) { m in
                    PageSection {
                        Label(m.match == "same" ? "hadithCheck.same" : "hadithCheck.similar", systemImage: m.match == "same" ? "checkmark.seal.fill" : "text.magnifyingglass")
                            .font(.headline).foregroundStyle(m.match == "same" ? MihrabPalette.emeraldAdaptive : MihrabPalette.goldAdaptive)
                        Text(verbatim: m.text).lineSpacing(6).environment(\.layoutDirection, .rightToLeft)
                            .frame(maxWidth: .infinity, alignment: .trailing).multilineTextAlignment(.trailing).textSelection(.enabled)
                        LabeledContent("hadithCheck.grade", value: m.grade)
                        LabeledContent("hadithCheck.attribution", value: m.attribution)
                        if let url = URL(string: m.url) { Button { openURL(url) } label: { Label("hadithCheck.openSource", systemImage: "safari") } }
                    }
                }
                if !result.matches.isEmpty { PageSection { Text("hadithCheck.compare").font(.footnote).foregroundStyle(MihrabPalette.textSecondary) } }
            }
        }
        .mihrabScreen(.worship)
        .offlineNotice("offline.meaning")
        .navigationTitle("hadithCheck.title")
        .trackScreen("hadith_check")
    }

    private func check() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 8, !loading else { return }
        focused = false
        loading = true
        error = nil
        result = nil
        Task {
            do {
                let r = try await SmartAPI.post("v1/hadith/check", Query(text: String(t.prefix(3000))), as: HadithCheck.self)
                result = r
                AnalyticsService.shared.count("hadith_check")
                if UIAccessibility.isVoiceOverRunning {
                    SpeechService.shared.say(r.matches.first.map { L10n.t($0.match == "same" ? "hadithCheck.same" : "hadithCheck.similar") + ". " + $0.grade }
                                             ?? L10n.t("hadithCheck.notFound", r.size))
                }
            } catch { self.error = SmartAPI.message(for: error, otherwise: "hadithCheck.error") }
            loading = false
        }
    }
}
