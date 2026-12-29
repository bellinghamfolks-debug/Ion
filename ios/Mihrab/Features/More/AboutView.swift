import SwiftUI
import UIKit

/// How people reach the developer.
@MainActor
enum Support {
    static let email = "ubdallahalrashdee@gmail.com"

    /// A mail draft with the app version, iOS version, device model and language filled in
    /// below the message, so the developer can tell which build a question is about.
    static func mailURL(subjectKey: String, extra: String? = nil) -> URL? {
        let subject = "\(L10n.t("app.name")) — \(L10n.t(subjectKey))"
        var lines = ["", "", "———", "\(L10n.t("contact.appInfo"))",
                     "\(L10n.t("app.name")) \(Bundle.main.versionString)",
                     "iOS \(UIDevice.current.systemVersion) · \(AnalyticsService.deviceModel)",
                     Bundle.main.preferredLocalizations.first ?? "-"]
        if let extra { lines.append(extra) }
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = email
        c.queryItems = [URLQueryItem(name: "subject", value: subject),
                        URLQueryItem(name: "body", value: lines.joined(separator: "\n"))]
        return c.url
    }
}

/// Opens a mail draft to the developer; without a mail app it copies the address instead.
struct ContactDeveloperButton: View {
    var titleKey: LocalizedStringKey = "contact.title"
    var systemImage = "envelope"
    var subjectKey = "contact.subject"
    var extra: String? = nil
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    var body: some View {
        Button {
            AnalyticsService.shared.count("contact_developer")
            guard let url = Support.mailURL(subjectKey: subjectKey, extra: extra) else { copy(); return }
            openURL(url) { accepted in if !accepted { copy() } }
        } label: {
            MihrabListLabel(titleKey, systemImage: systemImage)
        }
        .contextMenu {
            Button { copy() } label: { Label("contact.copyEmail", systemImage: "doc.on.doc") }
        }
        .alert("contact.copied", isPresented: $copied) {
            Button("common.done", role: .cancel) {}
        } message: {
            Text(verbatim: Support.email)
        }
    }

    private func copy() {
        UIPasteboard.general.string = Support.email
        Haptics.success()
        copied = true
    }
}

/// About Mihrab: what the app is, what it offers, the principles it keeps, and how to reach
/// the developer.
struct AboutView: View {
    @Environment(\.colorScheme) private var scheme

    private let features: [(String, LocalizedStringKey)] = [
        ("clock", "about.feature.times"),
        ("location.north.line", "about.feature.qibla"), // l10n-ignore (SF Symbol name)
        ("book", "about.feature.quran"),
        ("camera.viewfinder", "about.feature.recite"), // l10n-ignore (SF Symbol name)
        ("circle.hexagongrid", "about.feature.adhkar"), // l10n-ignore (SF Symbol name)
        ("moon.stars", "about.feature.calendar"), // l10n-ignore (SF Symbol name)
        ("building.columns.fill", "about.feature.hajj"), // l10n-ignore (SF Symbol name)
        ("banknote", "about.feature.zakat"),
        ("sparkle.magnifyingglass", "about.feature.assistant"), // l10n-ignore (SF Symbol name)
        ("mic", "about.feature.voice"),
        ("person.3", "about.feature.together"), // l10n-ignore (SF Symbol name)
        ("applewatch", "about.feature.widgets"),
        ("globe", "about.feature.languages"),
    ]

    private let principles: [(String, LocalizedStringKey)] = [
        ("gift", "about.principle.free"),
        ("nosign", "about.principle.noAds"),
        ("lock.shield", "about.principle.privacy"), // l10n-ignore (SF Symbol name)
        ("wifi.slash", "about.principle.offline"), // l10n-ignore (SF Symbol name)
        ("checkmark.seal", "about.principle.sources"), // l10n-ignore (SF Symbol name)
        ("accessibility", "about.principle.accessible"),
    ]

    var body: some View {
        List {
            PageSection {
                VStack(spacing: 10) {
                    ZStack {
                        MihrabArch().fill(LinearGradient(colors: [Color(rgb: 0x14235C), MihrabPalette.night], startPoint: .top, endPoint: .bottom))
                        MihrabArch().stroke(MihrabPalette.goldLeaf, lineWidth: 1.8)
                        StarPolygon(points: 8, innerRatio: 0.765).fill(MihrabPalette.goldLeaf).frame(width: 28, height: 28).offset(y: 12)
                    }
                    .frame(width: 72, height: 96)
                    .accessibilityHidden(true)
                    Text("app.name").font(Theme.display(46, weight: .bold)).foregroundStyle(MihrabPalette.goldAdaptive)
                    Text("more.tagline").font(.subheadline).foregroundStyle(MihrabPalette.textSecondary).multilineTextAlignment(.center)
                    Text(L10n.t("about.version", Bundle.main.versionString)).font(.caption.monospacedDigit()).foregroundStyle(MihrabPalette.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }

            PageSection {
                Text("about.body").font(.body).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            } header: { Text("about.title") }

            PageSection("about.features") {
                ForEach(features, id: \.0) { item in
                    Label { Text(item.1).fixedSize(horizontal: false, vertical: true) } icon: {
                        Image(systemName: item.0)
                    }
                }
            }

            PageSection("about.principles") {
                ForEach(principles, id: \.0) { item in
                    Label { Text(item.1).fixedSize(horizontal: false, vertical: true) } icon: {
                        Image(systemName: item.0)
                    }
                }
            }

            PageSection {
                ContactDeveloperButton()
                ContactDeveloperButton(titleKey: "contact.suggest", systemImage: "lightbulb", subjectKey: "contact.suggest")
                ContactDeveloperButton(titleKey: "contact.contentError", systemImage: "exclamationmark.bubble", subjectKey: "contact.contentError")
                NavigationLink(value: Route.diagnostics) { MihrabListLabel("contact.reportProblem", systemImage: "stethoscope") }
                LabeledContent {
                    Text(verbatim: Support.email).font(.footnote).textSelection(.enabled)
                } label: { Text("contact.email") }
            } header: { Text("contact.section") } footer: { Text("contact.footer") }

            PageSection {
                NavigationLink(value: Route.privacy) { MihrabListLabel("legal.privacy.title", systemImage: "hand.raised") }
                NavigationLink(value: Route.terms) { MihrabListLabel("legal.terms.title", systemImage: "doc") }
                NavigationLink(value: Route.sources) { MihrabListLabel("sources.title", systemImage: "books.vertical") }
            }

            PageSection {
                Text("about.dua")
                    .font(FontRegistry.calligraphy(size: 20, relativeTo: .title3))
                    .foregroundStyle(MihrabPalette.goldAdaptive)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
        }
        .mihrabScreen(.more)
        .screenTitle("about.title", inline: true)
        .trackScreen("about")
    }
}
