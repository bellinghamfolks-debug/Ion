import SwiftUI

/// Questions people ask, grouped, searchable, each with the page it is about.
///
/// Answers name buttons and pages as `{key}`, filled from the app's own texts, so a renamed
/// button is never called by its old name here. `check_localization.py` checks every name.
struct HelpView: View {
    struct Topic: Identifiable, Hashable {
        let id: String
        var route: Route?
        /// The name of the page `route` opens, and its icon.
        var page = ""
        var symbol = ""

        var question: String { L10n.t("help.\(id)") }
        var answer: String { HelpView.fill(L10n.t("help.\(id).a")) }
    }

    struct Group: Identifiable {
        let id: String
        let topics: [Topic]
    }

    static let groups: [Group] = [
        Group(id: "help.section.times", topics: [
            Topic(id: "times", route: .prayerSettings, page: "prayer.settings", symbol: "slider.horizontal.3"),
            Topic(id: "alarm", route: .notificationSettings, page: "notifications.title", symbol: "bell"),
            Topic(id: "adhan", route: .notificationSettings, page: "notifications.title", symbol: "bell"),
            Topic(id: "stopped", route: .diagnostics, page: "diag.title", symbol: "checklist"),
            Topic(id: "ramadan", route: .ramadan, page: "ramadan.title", symbol: "moon.stars"),
            Topic(id: "travel", route: .travel, page: "travel.title", symbol: "airplane"),
        ]),
        Group(id: "qibla.title", topics: [
            Topic(id: "compass", route: .qibla, page: "qibla.title", symbol: "location.north.line"),
            Topic(id: "tone", route: .qibla, page: "qibla.title", symbol: "location.north.line"),
        ]),
        Group(id: "tab.quran", topics: [
            Topic(id: "ayah"),
            Topic(id: "listen", route: .reciterDownloads, page: "quran.downloads", symbol: "arrow.down.circle"),
            Topic(id: "meaning", route: .meaningSearch(""), page: "meaning.title", symbol: "sparkle.magnifyingglass"),
            Topic(id: "hifz", route: .hifz, page: "hifz.title", symbol: "brain.head.profile"),
            Topic(id: "khatma", route: .khatma, page: "khatma.title", symbol: "flag.checkered"),
            Topic(id: "scan", route: .mushafCamera, page: "scan.title", symbol: "camera.viewfinder"),
        ]),
        Group(id: "tab.worship", topics: [
            Topic(id: "log", route: .trackers, page: "trackers.title", symbol: "checklist"),
            Topic(id: "count", route: .tasbeeh, page: "tasbeeh.title", symbol: "circle.dotted"),
            Topic(id: "hajj", route: .hajj, page: "hajj.title", symbol: "building.columns.fill"),
            Topic(id: "groups", route: .groups, page: "groups.title", symbol: "person.3"),
            Topic(id: "hadith", route: .hadithCheck, page: "hadithCheck.title", symbol: "checkmark.seal"),
        ]),
        Group(id: "help.section.ease", topics: [
            Topic(id: "voice", route: .voiceCommands, page: "voice.title", symbol: "mic"),
            Topic(id: "gestures"),
            Topic(id: "outside"),
            Topic(id: "simple", route: .settings, page: "settings.title", symbol: "gearshape"),
        ]),
        Group(id: "help.section.data", topics: [
            Topic(id: "offline"),
            Topic(id: "data", route: .privacy, page: "legal.privacy.title", symbol: "hand.raised"),
            Topic(id: "erase", route: .settings, page: "settings.title", symbol: "gearshape"),
            Topic(id: "ai", route: .assistant, page: "assistant.title", symbol: "sparkle.magnifyingglass"),
            Topic(id: "problem", route: .diagnostics, page: "diag.title", symbol: "checklist"),
        ]),
    ]

    /// Puts the app's current names in place of `{key}`.
    static func fill(_ text: String) -> String {
        var out = "", rest = Substring(text)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            out += rest[..<open] + L10n.t(String(rest[rest.index(after: open)..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return out + rest
    }

    @Environment(AppModel.self) private var model
    @State private var query = ""

    private var shown: [Group] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return Self.groups }
        return Self.groups.compactMap { g in
            let hits = g.topics.filter { $0.question.localizedStandardContains(q) || $0.answer.localizedStandardContains(q) }
            return hits.isEmpty ? nil : Group(id: g.id, topics: hits)
        }
    }

    var body: some View {
        List {
            PageSection { SearchField(prompt: "help.search", text: $query) }
            ForEach(shown) { group in
                PageSection(LocalizedStringKey(group.id)) { ForEach(group.topics) { row($0) } }
            }
            if shown.isEmpty {
                PageSection { Text("help.noResults").foregroundStyle(MihrabPalette.textSecondary) }
            }
            PageSection("help.section.contact") {
                ContactDeveloperButton()
                NavigationLink(value: Route.diagnostics) { MihrabListLabel("contact.reportProblem", systemImage: "stethoscope") }
            }
        }
        .mihrabScreen(.more)
        .screenTitle("help.title")
        .trackScreen("help")
    }

    private func row(_ topic: Topic) -> some View {
        DisclosureGroup {
            Text(verbatim: topic.answer).font(.callout).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            if let route = topic.route, route != .assistant || model.remote.isEnabled("assistant") {
                NavigationLink(value: route) { MihrabListLabel(LocalizedStringKey(topic.page), systemImage: topic.symbol) }
            }
        } label: {
            Text(verbatim: topic.question).font(.body.weight(.medium)).foregroundStyle(MihrabPalette.textPrimary).padding(.vertical, 6)
        }
        .accessibilityIdentifier("help.topic.\(topic.id)") // l10n-ignore (UI test identifier)
    }
}
