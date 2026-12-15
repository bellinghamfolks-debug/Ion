import SwiftUI
import PrayerKit

/// Optional assistant. Quranic citations are re-checked against the local verified text;
/// generated explanation is always labelled as generated and never presented as a source.
struct AssistantView: View {
    @Environment(AppModel.self) private var model
    @State private var question = ""
    @FocusState private var focused: Bool

    var body: some View {
        let assistant = model.assistant
        VStack(spacing: 0) {
            if !assistant.isAvailable || !model.remote.isEnabled("assistant") {
                MessageStateView(systemImage: "bubble.left.and.exclamationmark.bubble.right", title: "assistant.unavailable.title",
                                 message: "assistant.unavailable.body")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            Text("assistant.disclaimer")
                                .font(.footnote).foregroundStyle(.secondary)
                                .padding()
                                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                            ForEach(assistant.messages) { m in
                                MessageBubble(message: m).id(m.id)
                            }
                            if assistant.isLoading { ProgressView().frame(maxWidth: .infinity) }
                        }
                        .padding()
                    }
                    .onChange(of: assistant.messages.count) { _, _ in
                        if let last = assistant.messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                HStack {
                    TextField("assistant.placeholder", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.roundedBorder)
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit(send)
                    Button(action: send) {
                        ZStack {
                            StarPolygon(points: 8, innerRatio: 0.86).fill(MihrabPalette.goldLeaf)
                            Image(systemName: "arrow.up").font(.headline.weight(.bold)).foregroundStyle(MihrabPalette.ink)
                        }
                        .frame(width: 40, height: 40)
                    }
                        .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || assistant.isLoading
                                  || !Connectivity.shared.isOnline)
                        .accessibilityLabel(Text("assistant.send"))
                }
                .padding()
                .background(.bar)
                .overlay(alignment: .top) { Rectangle().fill(MihrabPalette.gold.opacity(0.35)).frame(height: 0.5) }
            }
        }
        .mihrabScreen(.more)
        .offlineNotice("offline.assistant")
        .navigationTitle("assistant.title")
        .trackScreen("assistant")
        .toolbar {
            if !assistant.messages.isEmpty {
                Button("assistant.clear") { assistant.clear() }
            }
        }
    }

    private func send() {
        let q = question
        question = ""
        Task { await model.assistant.ask(q) }
    }
}

private struct MessageBubble: View {
    @Environment(AppModel.self) private var model
    let message: AssistantMessage

    var body: some View {
        switch message.role {
        case .user:
            Text(message.text)
                .padding(12)
                .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .error:
            Label(message.text, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        case .assistant:
            VStack(alignment: .leading, spacing: 12) {
                if message.answer?.refused == true {
                    Label("assistant.referToScholar", systemImage: "person.fill.questionmark").font(.headline)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        GlyphView(.assistant, size: 14)
                        Text("assistant.generatedLabel")
                    }
                    .font(.caption.bold()).foregroundStyle(MihrabPalette.textSecondary)
                    Text(message.text)
                }
                .accessibilityElement(children: .combine)
                ForEach(message.answer?.citations ?? []) { c in CitationView(citation: c) }
                if let notice = message.answer?.notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(12)
            .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
        }
    }
}

private struct CitationView: View {
    @Environment(AppModel.self) private var model
    let citation: AssistantCitation

    var body: some View {
        let local = openingMatches ? localQuranText : nil
        let verified = citation.kind == "quran" ? local != nil : citation.verified
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(verified ? "assistant.verifiedSource" : "assistant.unverifiedSource",
                      systemImage: verified ? "checkmark.seal.fill" : "questionmark.diamond")
                    .font(.caption.bold())
                    .foregroundStyle(verified ? Color.green : .orange)
                Spacer()
                Text(verbatim: "\(citation.source) · \(citation.reference)").font(.caption).foregroundStyle(.secondary)
            }
            if let text = local ?? (verified ? citation.text : nil) {
                Text(text)
                    .font(citation.kind == "quran" ? FontRegistry.quran(scale: 0.75) : .body)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .rightToLeft)
            }
            if let g = citation.grade, !g.isEmpty { Text(L10n.t("assistant.grade", g)).font(.caption) }
            if citation.kind == "quran", let ref = parsedRef {
                NavigationLink(value: Route.surah(ref.surah, ayah: ref.from)) { Text("assistant.openInMushaf").font(.caption) }
            }
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(verified ? Color.green.opacity(0.4) : Color.orange.opacity(0.4)))
        .accessibilityElement(children: .combine)
    }

    /// "2:255" or "2:255-257".
    private var parsedRef: (surah: Int, from: Int, to: Int)? {
        let parts = citation.reference.split(separator: ":")
        guard parts.count == 2, let s = Int(parts[0]) else { return nil }
        let range = parts[1].split(separator: "-").compactMap { Int($0) }
        guard let a = range.first else { return nil }
        return (s, a, range.count > 1 ? range[1] : a)
    }

    /// The server sends the opening words the model gave for the reference. A reference whose
    /// verse does not start with those words is a wrong number, so its verse is not shown.
    private var openingMatches: Bool {
        guard citation.kind == "quran", let opening = citation.text, !opening.isEmpty else { return true }
        guard let ref = parsedRef, let ayah = model.content.quran?.ayah(surah: ref.surah, number: ref.from, style: .simple) else { return false }
        let words = ArabicNormalizer.normalize(opening).split(separator: " ").prefix(3)
        guard !words.isEmpty else { return true }
        let verse = ArabicNormalizer.normalize(ayah.text).split(separator: " ")
        // Uthmani spelling differs slightly from common spelling, so most (not all) words must match in order.
        let matched = zip(words, verse).filter { Self.close(String($0), String($1)) }.count
        return matched >= max(1, words.count - 1)
    }

    private static func close(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let x = a.replacingOccurrences(of: "ا", with: ""), y = b.replacingOccurrences(of: "ا", with: "")
        return x == y || x.hasPrefix(y) || y.hasPrefix(x)
    }

    /// The Quran text comes from the local verified database, not from the server.
    private var localQuranText: String? {
        guard citation.kind == "quran", let ref = parsedRef, let store = model.content.quran else { return nil }
        let s = ref.surah, a = ref.from, last = ref.to
        guard last >= a, last - a < 40 else { return nil }
        let ayahs = (a...last).compactMap { store.ayah(surah: s, number: $0) }
        guard ayahs.count == last - a + 1 else { return nil }
        return ayahs.map { "\($0.text) \(AyahRow.marker($0.number))" }.joined(separator: " ")
    }
}
