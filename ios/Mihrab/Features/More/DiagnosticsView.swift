import SwiftUI
import SwiftData

/// Diagnostics and support: a health check of everything that can go wrong (times, alerts,
/// location, content, server, crashes), a report the user can share as a file or send to the
/// developer with a reference number, and a note describing the problem.
struct DiagnosticsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @State private var center = DiagnosticsCenter()
    @State private var note = ""
    @State private var fileURL: URL?
    @State private var sending = false
    @State private var showDetails = false

    var body: some View {
        List {
            PageSection {
                HStack(spacing: 14) {
                    Medallion(systemName: "checklist", size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("diag.title").font(Theme.headline)
                        Text("diag.intro").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
                .padding(.vertical, 4)
            }

            PageSection("diag.health") {
                if center.isRunning && center.checks.isEmpty {
                    LoadingStateView(messageKey: "diag.running")
                }
                ForEach(center.checks) { check in
                    HStack(spacing: 12) {
                        Image(systemName: icon(check.level)).foregroundStyle(color(check.level)).font(.title3)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t(check.titleKey)).font(.body.weight(.medium))
                            Text(check.detail).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(Text(L10n.t(check.level == .ok ? "diag.level.ok" : check.level == .warning ? "diag.level.warning" : "diag.level.problem")))
                }
                Button { Task { await center.run(model: model, context: context) } } label: {
                    Label("diag.runAgain", systemImage: "arrow.clockwise")
                }
                .disabled(center.isRunning)
            }

            PageSection {
                TextField(name: "diag.notePlaceholder", text: $note, axis: .vertical).accessibilityLabel(Text("diag.notePlaceholder")).lineLimit(3...6)
            } header: { Text("diag.noteTitle") } footer: { Text("diag.noteFooter") }

            PageSection {
                Button {
                    Task { sending = true; await center.send(note: note); sending = false }
                } label: {
                    HStack {
                        Label("diag.send", systemImage: "paperplane")
                        Spacer()
                        if sending { ProgressView() }
                    }
                }
                .disabled(sending || center.report.isEmpty)
                if let id = center.lastSentID {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("diag.sentTitle").font(.headline).foregroundStyle(MihrabPalette.emeraldAdaptive)
                        HStack {
                            Text(verbatim: id).font(.system(.title2, design: .monospaced).weight(.semibold)).textSelection(.enabled)
                            Spacer()
                            Button { UIPasteboard.general.string = id; Haptics.success() } label: { Image(systemName: "doc.on.doc") }
                                .accessibilityLabel(Text("common.copy"))
                        }
                        Text("diag.sentBody").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    }
                    .padding(.vertical, 4)
                    ContactDeveloperButton(titleKey: "diag.emailAbout", systemImage: "envelope", subjectKey: "diag.title",
                                           extra: L10n.t("diag.reference", id))
                }
                if let error = center.sendError { Text(error).font(.caption).foregroundStyle(MihrabPalette.redAdaptive) }
                Button { fileURL = center.exportFile(note: note) } label: { Label("diag.export", systemImage: "doc.badge.arrow.up") }
                    .disabled(center.report.isEmpty)
                if let fileURL {
                    ShareLink(item: fileURL) { Label("diag.shareFile", systemImage: "square.and.arrow.up") }
                }
            } footer: { Text("diag.privacyFooter") }

            PageSection {
                DisclosureGroup(isExpanded: $showDetails) {
                    Text(prettyReport).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                } label: { Text("diag.showReport") }
            }
        }
        .mihrabScreen(.more)
        .offlineNotice("offline.diagnostics")
        .screenTitle("diag.title")
        .task { if center.report.isEmpty { await center.run(model: model, context: context) } }
        .trackScreen("diagnostics")
    }

    private var prettyReport: String {
        guard let data = try? JSONSerialization.data(withJSONObject: center.report, options: [.prettyPrinted, .sortedKeys]) else { return "" }
        let text = String(decoding: data, as: UTF8.self)
        return text.count > 20_000 ? String(text.prefix(20_000)) + "\n…" : text
    }

    private func icon(_ level: HealthCheck.Level) -> String {
        switch level { case .ok: return "checkmark.circle.fill"; case .warning: return "exclamationmark.triangle.fill"; case .problem: return "xmark.octagon.fill" }
    }

    private func color(_ level: HealthCheck.Level) -> Color {
        switch level { case .ok: return MihrabPalette.emeraldAdaptive; case .warning: return MihrabPalette.goldAdaptive; case .problem: return MihrabPalette.redAdaptive }
    }
}
