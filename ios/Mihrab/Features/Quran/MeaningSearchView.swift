import SwiftUI
import PrayerKit

/// Search the Quran by what the ayahs speak of: "patience in illness", in any language.
struct MeaningSearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query: String
    @State private var hits: [MeaningHit]?
    @State private var error: String?
    @State private var loading = false
    @State private var asked = ""
    @FocusState private var focused: Bool
    @AccessibilityFocusState private var resultsFocused: Bool

    init(initial: String) { _query = State(initialValue: initial) }

    var body: some View {
        List {
            PageSection {
                TextField("meaning.prompt", text: $query, axis: .vertical)
                    .focused($focused).submitLabel(.search).lineLimit(1...3)
                    .onChange(of: query) { _, v in if v.contains("\n") { query = v.replacingOccurrences(of: "\n", with: " "); search() } }
                Button { search() } label: { Label("meaning.search", systemImage: "sparkle.magnifyingglass") }
                    .disabled(loading || query.trimmingCharacters(in: .whitespaces).count < 2)
            } footer: { Text("meaning.footer") }
            if loading {
                HStack(spacing: 12) { ProgressView(); Text("meaning.searching") }.accessibilityElement(children: .combine)
            } else if let error {
                VStack(alignment: .leading, spacing: 10) {
                    Text(error)
                    Button("common.retry") { search() }.buttonStyle(PillButtonStyle())
                }
            } else if let hits {
                if hits.isEmpty { Text("meaning.none").foregroundStyle(MihrabPalette.textSecondary) }
                else {
                    PageSection {
                        ForEach(hits) { hit in
                            NavigationLink(value: Route.surah(hit.surah, ayah: hit.from)) {
                                VStack(alignment: .leading, spacing: 8) {
                                    if !hit.topic.isEmpty { Text(verbatim: hit.topic).font(.subheadline.weight(.semibold)).foregroundStyle(MihrabPalette.goldAdaptive) }
                                    Text(verbatim: hit.text).font(FontRegistry.quran(scale: 0.8)).lineSpacing(8)
                                        .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                                        .environment(\.layoutDirection, .rightToLeft)
                                        .accessibilityLabel(Text(verbatim: hit.spoken))
                                    Text(verbatim: "\(hit.surahName) \(hit.surah):\(hit.from)" + (hit.to > hit.from ? "-\(hit.to)" : ""))
                                        .font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                                }
                            }
                        }
                    } header: {
                        Text(L10n.t("quran.resultsCount", hits.count)).accessibilityFocused($resultsFocused)
                    } footer: { Text("meaning.order") }
                }
            } else {
                PageSection("meaning.examples") {
                    ForEach(["meaning.example1", "meaning.example2", "meaning.example3", "meaning.example4"], id: \.self) { key in
                        Button { query = L10n.t(key); search() } label: { Text(LocalizedStringKey(key)) }
                    }
                }
            }
        }
        .mihrabScreen(.quran)
        .offlineNotice("offline.meaning")
        .navigationTitle("meaning.title")
        .trackScreen("meaning")
        .task { if !query.isEmpty { search() } else { focused = true } }
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2, !loading, let store = model.content.quran else { return }
        focused = false
        loading = true
        error = nil
        asked = q
        Task {
            do {
                let found = try await MeaningSearch.run(q, store: store, style: model.quranTextStyle)
                hits = found
                if UIAccessibility.isVoiceOverRunning {
                    SpeechService.shared.say(found.isEmpty ? L10n.t("meaning.none") : L10n.t("quran.resultsCount", found.count))
                    resultsFocused = true
                }
            } catch { self.error = SmartAPI.message(for: error, otherwise: "meaning.error") }
            loading = false
        }
    }
}

/// A question on one ayah, answered only from the approved tafsirs, with their own words quoted.
struct AskAyahView: View {
    @Environment(AppModel.self) private var model
    let surah: Int
    let ayah: Int
    @State private var question = ""
    @State private var answer: AyahAnswer?
    @State private var error: String?
    @State private var loading = false
    @FocusState private var focused: Bool

    private struct Inquiry: Encodable, Sendable { let surah: Int; let ayah: Int; let question: String; let language: String }

    var body: some View {
        List {
            if let a = model.content.quran?.ayah(surah: surah, number: ayah, style: model.quranTextStyle) {
                PageSection {
                    Text(verbatim: "\(a.text) \(AyahRow.marker(a.number))").font(FontRegistry.quran(scale: 0.9)).lineSpacing(10)
                        .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                        .environment(\.layoutDirection, .rightToLeft)
                        .accessibilityLabel(Text(verbatim: a.spoken))
                }
            }
            PageSection {
                TextField("ask.prompt", text: $question, axis: .vertical).focused($focused).lineLimit(1...5)
                Button { ask() } label: { Label("ask.send", systemImage: "arrow.up.circle.fill") }
                    .disabled(loading || question.trimmingCharacters(in: .whitespaces).count < 3)
                if answer == nil, !loading {
                    ForEach(["ask.example1", "ask.example2", "ask.example3"], id: \.self) { key in
                        Button { question = L10n.t(key); ask() } label: { Text(LocalizedStringKey(key)).font(.subheadline) }
                    }
                }
            } footer: { Text("ask.footer") }
            if loading { HStack(spacing: 12) { ProgressView(); Text("ask.reading") }.accessibilityElement(children: .combine) }
            if let error { Text(error).foregroundStyle(MihrabPalette.redAdaptive) }
            if let answer {
                PageSection("ask.answer") {
                    Text(answer.answered ? answer.answer : L10n.t("ask.notFound")).textSelection(.enabled)
                    ForEach(answer.quotes, id: \.self) { q in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: "«\(q.text)»").font(.callout).environment(\.layoutDirection, .rightToLeft)
                                .frame(maxWidth: .infinity, alignment: .trailing).multilineTextAlignment(.trailing)
                            SourceLine(text: "\(q.title) \(surah):\(q.aya)")
                        }
                    }
                }
                ForEach(answer.tafsirs) { t in
                    PageSection {
                        DisclosureGroup {
                            Text(verbatim: t.text).environment(\.layoutDirection, .rightToLeft)
                                .frame(maxWidth: .infinity, alignment: .trailing).multilineTextAlignment(.trailing)
                        } label: { Text(verbatim: t.title) }
                    }
                }
            }
        }
        .mihrabScreen(.quran)
        .offlineNotice("offline.meaning")
        .navigationTitle("ask.title")
        .navigationBarTitleDisplayMode(.inline)
        .trackScreen("ask_ayah")
    }

    private func ask() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 3, !loading else { return }
        focused = false
        loading = true
        error = nil
        Task {
            do {
                let result = try await SmartAPI.post("v1/quran/ask", Inquiry(surah: surah, ayah: ayah, question: String(q.prefix(400)), language: L10n.languageCode), as: AyahAnswer.self)
                answer = result
                AnalyticsService.shared.count("ask_ayah")
                if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(result.answered ? result.answer : L10n.t("ask.notFound")) }
            } catch { self.error = SmartAPI.message(for: error, otherwise: "meaning.error") }
            loading = false
        }
    }
}
