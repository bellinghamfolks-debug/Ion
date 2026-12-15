import SwiftUI
import UIKit
import PrayerKit

/// Optional assistant. Quranic citations are re-checked against the local verified text;
/// generated explanation is always labelled as generated and never presented as a source.
///
/// The conversation is a plain (not lazy) stack that keeps itself at the bottom: the earlier
/// lazy list with an animated scroll to each new message could loop on layout and freeze the
/// app at the second question.
struct AssistantView: View {
    @Environment(AppModel.self) private var model
    @State private var question = ""
    @State private var scrolledID: UUID?
    @State private var confirmClear = false
    @FocusState private var typing: Bool
    @AccessibilityFocusState private var focusedMessage: UUID?

    var body: some View {
        let assistant = model.assistant
        Group {
            if !AssistantService.isStubbed && (!assistant.isAvailable || !model.remote.isEnabled("assistant")) {
                MessageStateView(systemImage: "bubble.left.and.exclamationmark.bubble.right", title: "assistant.unavailable.title",
                                 message: "assistant.unavailable.body")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if assistant.messages.isEmpty {
                            WelcomeCard(ask: ask)
                        } else {
                            DisclaimerLine()
                        }
                        ForEach(assistant.messages) { message in
                            MessageRow(message: message, ask: ask, isLast: message.id == assistant.messages.last?.id)
                                .id(message.id)
                                .accessibilityFocused($focusedMessage, equals: message.id)
                        }
                        if assistant.isLoading {
                            ThinkingRow { assistant.stop() }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                    .scrollTargetLayout()
                }
                .defaultScrollAnchor(.bottom)
                .scrollPosition(id: $scrolledID, anchor: .bottom)
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    InputBar(question: $question, typing: $typing, isLoading: assistant.isLoading,
                             send: { ask(question) }, stop: { assistant.stop() })
                }
            }
        }
        .background(MihrabPalette.canvas.ignoresSafeArea())
        .mihrabScreen(.more)
        .offlineNotice("offline.assistant")
        .navigationTitle("assistant.title")
        .navigationBarTitleDisplayMode(.inline)
        .trackScreen("assistant")
        .toolbar {
            if !assistant.messages.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { confirmClear = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel(Text("assistant.clear"))
                }
            }
        }
        .alert("assistant.clear.confirm", isPresented: $confirmClear) {
            Button("assistant.clear", role: .destructive) { assistant.clear() }
            Button("common.cancel", role: .cancel) {}
        }
        .onChange(of: assistant.messages.last?.id) { _, id in
            guard let id else { return }
            scrolledID = id
            guard let last = assistant.messages.last, last.role != .user else { return }
            if last.role == .assistant { MisbahaFeedback.shared.aligned() }
            // VoiceOver moves to the answer and reads it.
            if UIAccessibility.isVoiceOverRunning {
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    focusedMessage = id
                }
            }
        }
    }

    private func ask(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !model.assistant.isLoading else { return }
        question = ""
        model.assistant.send(q, quran: model.content.quran)
    }
}

// MARK: - Pieces

private struct WelcomeCard: View {
    let ask: (String) -> Void
    private let starters = ["assistant.starter.1", "assistant.starter.2", "assistant.starter.3", "assistant.starter.4"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                GlyphView(.assistant, size: 28)
                Text("assistant.welcome.title").font(.title3.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text("assistant.welcome.body").font(.callout).foregroundStyle(MihrabPalette.textSecondary)
            Text("assistant.try").font(.footnote.weight(.semibold)).foregroundStyle(MihrabPalette.textSecondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(starters, id: \.self) { key in
                SuggestionButton(text: L10n.t(key)) { ask(L10n.t(key)) }
            }
        }
        .padding(16)
        .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
    }
}

private struct DisclaimerLine: View {
    var body: some View {
        Label("assistant.disclaimer", systemImage: "info.circle")
            .font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SuggestionButton: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "sparkle").font(.caption).foregroundStyle(MihrabPalette.goldAdaptive)
                    .accessibilityHidden(true)
                Text(text).font(.subheadline).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(MihrabPalette.goldAdaptive.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(text))
        .accessibilityHint(Text("assistant.askHint"))
    }
}

private struct MessageRow: View {
    let message: AssistantMessage
    let ask: (String) -> Void
    let isLast: Bool

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 40)
                Text(message.text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(L10n.t("assistant.yourQuestion", message.text)))
        case .error:
            VStack(alignment: .leading, spacing: 8) {
                Label(message.text, systemImage: "exclamationmark.triangle").foregroundStyle(MihrabPalette.terracotta)
                if let retry = message.retry, isLast {
                    Button { ask(retry) } label: { Label("assistant.retry", systemImage: "arrow.clockwise") }
                        .buttonStyle(.bordered)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MihrabPalette.terracotta.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        case .assistant:
            AnswerCard(message: message, ask: ask, showFollowUps: isLast)
        }
    }
}

private struct AnswerCard: View {
    let message: AssistantMessage
    let ask: (String) -> Void
    let showFollowUps: Bool
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    GlyphView(.assistant, size: 14)
                    Text("assistant.generatedLabel")
                }
                .font(.caption.bold()).foregroundStyle(MihrabPalette.textSecondary)
                if message.refused {
                    Label("assistant.referToScholar", systemImage: "person.fill.questionmark").font(.subheadline.weight(.semibold))
                }
                Text(message.text)
                    .textSelection(.enabled)
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("assistant.answer") // l10n-ignore (UI test identifier)

            if !message.citations.isEmpty {
                Text("assistant.sources").font(.footnote.weight(.semibold)).foregroundStyle(MihrabPalette.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(message.citations) { CitationCard(citation: $0) }
            }
            if let notice = message.notice {
                Text(notice).font(.caption2).foregroundStyle(.secondary)
            }

            HStack(spacing: 18) {
                Button { SpeechService.shared.say(message.text) } label: { Image(systemName: "speaker.wave.2") }
                    .accessibilityLabel(Text("assistant.listen"))
                Button {
                    UIPasteboard.general.string = shareText
                    copied = true
                    if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(L10n.t("assistant.copied")) }
                } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                    .accessibilityLabel(Text("common.copy"))
                ShareLink(item: shareText) { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel(Text("common.share"))
                Spacer()
            }
            .font(.callout)
            .foregroundStyle(MihrabPalette.goldAdaptive)
            .frame(minHeight: 44)

            if showFollowUps && !message.followUps.isEmpty {
                Text("assistant.followUps").font(.footnote.weight(.semibold)).foregroundStyle(MihrabPalette.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(message.followUps, id: \.self) { q in SuggestionButton(text: q) { ask(q) } }
            }
        }
        .padding(14)
        .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
    }

    private var shareText: String {
        let verses = message.citations.compactMap { c in c.text.map { "\($0) — \(c.reference)" } }
        return ([message.text] + verses).joined(separator: "\n\n")
    }
}

private struct CitationCard: View {
    let citation: PreparedCitation

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(citation.verified ? "assistant.verifiedSource" : "assistant.unverifiedSource",
                      systemImage: citation.verified ? "checkmark.seal.fill" : "questionmark.diamond")
                    .font(.caption.bold())
                    .foregroundStyle(citation.verified ? MihrabPalette.emeraldAdaptive : .orange)
                Spacer()
                Text(verbatim: "\(citation.source) · \(citation.reference)").font(.caption).foregroundStyle(.secondary)
            }
            if let text = citation.text {
                Text(text)
                    .font(citation.kind == "quran" ? FontRegistry.quran(scale: 0.75) : .body)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .rightToLeft)
            }
            if let g = citation.grade, !g.isEmpty { Text(L10n.t("assistant.grade", g)).font(.caption) }
            if citation.verified, let surah = citation.surah, let ayah = citation.ayah {
                NavigationLink(value: Route.surah(surah, ayah: ayah)) { Text("assistant.openInMushaf").font(.caption.weight(.semibold)) }
            }
        }
        .padding(10)
        .background((citation.verified ? MihrabPalette.emeraldAdaptive : Color.orange).opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct ThinkingRow: View {
    let stop: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().accessibilityHidden(true)
            Text("assistant.thinking").font(.callout).foregroundStyle(MihrabPalette.textSecondary)
            Spacer()
            Button("assistant.stop", action: stop).buttonStyle(.bordered)
        }
        .padding(12)
        .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

private struct InputBar: View {
    @Binding var question: String
    var typing: FocusState<Bool>.Binding
    let isLoading: Bool
    let send: () -> Void
    let stop: () -> Void
    @State private var connectivity = Connectivity.shared

    private var canSend: Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isLoading && connectivity.isOnline
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("assistant.placeholder", text: $question, axis: .vertical)
                .lineLimit(1...5)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
                .focused(typing)
                .submitLabel(.send)
                .accessibilityIdentifier("assistant.input") // l10n-ignore (UI test identifier)
                .onSubmit { if canSend { send() } }
                .onChange(of: question) { _, value in
                    // Return on the keyboard sends instead of adding a line.
                    if value.hasSuffix("\n") {
                        question = String(value.dropLast())
                        if canSend { send() }
                    }
                }
            if isLoading {
                Button(action: stop) {
                    Image(systemName: "stop.fill").font(.headline)
                        .frame(width: 44, height: 44)
                        .background(MihrabPalette.terracotta.opacity(0.18), in: Circle())
                }
                .accessibilityLabel(Text("assistant.stop"))
            } else {
                Button(action: send) {
                    ZStack {
                        StarPolygon(points: 8, innerRatio: 0.86).fill(MihrabPalette.goldLeaf)
                        Image(systemName: "arrow.up").font(.headline.weight(.bold)).foregroundStyle(MihrabPalette.ink)
                    }
                    .frame(width: 44, height: 44)
                    .opacity(canSend ? 1 : 0.4)
                }
                .disabled(!canSend)
                .accessibilityLabel(Text("assistant.send"))
                .accessibilityIdentifier("assistant.sendButton") // l10n-ignore (UI test identifier)
            }
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .top) { Rectangle().fill(MihrabPalette.gold.opacity(0.35)).frame(height: 0.5) }
    }
}
