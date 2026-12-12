import SwiftUI
import SwiftData
import PrayerKit

struct MoreView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    ZStack {
                        MihrabArch().fill(LinearGradient(colors: [Color(rgb: 0x14235C), MihrabPalette.night], startPoint: .top, endPoint: .bottom))
                        MihrabArch().stroke(MihrabPalette.goldLeaf, lineWidth: 1.6)
                        StarPolygon(points: 8, innerRatio: 0.765).fill(MihrabPalette.goldLeaf).frame(width: 20, height: 20).offset(y: 8)
                    }
                    .frame(width: 50, height: 66)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("app.name").font(FontRegistry.calligraphy(size: 28)).foregroundStyle(MihrabPalette.goldAdaptive)
                        Text("more.tagline").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
            Section {
                NavigationLink(value: Route.qibla) { MihrabListLabel("qibla.title", systemImage: "location.north.line") }
                NavigationLink(value: Route.hijriCalendar) { MihrabListLabel("calendar.title", systemImage: "calendar") }
                    .accessibilityIdentifier("more.calendar") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.ramadan) { MihrabListLabel("ramadan.title", systemImage: "moon.stars") }
                NavigationLink(value: Route.zakat) { MihrabListLabel("zakat.title", systemImage: "banknote") }
                    .accessibilityIdentifier("more.zakat") // l10n-ignore (UI test identifier)
                if model.remote.isEnabled("assistant") {
                    NavigationLink(value: Route.assistant) { MihrabListLabel("assistant.title", systemImage: "sparkles") }
                }
            }
            Section {
                NavigationLink(value: Route.settings) { MihrabListLabel("settings.title", systemImage: "gearshape") }
                    .accessibilityIdentifier("more.settings") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.notificationSettings) { MihrabListLabel("settings.notifications", systemImage: "bell") }
                    .accessibilityIdentifier("more.notifications") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.prayerSettings) { MihrabListLabel("settings.prayerCalculation", systemImage: "slider.horizontal.3") }
            }
            Section {
                NavigationLink(value: Route.announcements) {
                    MihrabListLabel("announcements.title", systemImage: "megaphone")
                        .badge(model.remote.announcements.count)
                }
                NavigationLink(value: Route.sources) { MihrabListLabel("sources.title", systemImage: "books.vertical") }
                NavigationLink(value: Route.privacy) { MihrabListLabel("legal.privacy.title", systemImage: "hand.raised") }
                NavigationLink(value: Route.terms) { MihrabListLabel("legal.terms.title", systemImage: "doc") }
                NavigationLink(value: Route.diagnostics) { MihrabListLabel("diag.title", systemImage: "checklist") }
                NavigationLink(value: Route.help) { MihrabListLabel("help.title", systemImage: "questionmark.circle") }
            }
            Section {
                NavigationLink(value: Route.about) { MihrabListLabel("about.title", systemImage: "info.circle") }
                    .accessibilityIdentifier("more.about") // l10n-ignore (UI test identifier)
                ContactDeveloperButton()
            } footer: {
                Text(L10n.t("about.version", Bundle.main.versionString))
            }
        }
        .mihrabScreen(.more)
        .navigationTitle("tab.more")
        .trackScreen("more")
    }
}

extension Bundle {
    var versionString: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "-"
        return "\(v) (\(b))"
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @AppStorage(WorshipSchema.syncPreferenceKey) private var iCloudSync = false
    @State private var analytics = AnalyticsService.shared.isEnabled
    @State private var confirmErase = false
    @State private var exportURL: URL?
    @State private var restartNotice = false
    @State private var showPicker = false
    @AppStorage("sounds.enabled") private var appSounds = true

    var body: some View {
        @Bindable var model = model
        Form {
            Section("settings.general") {
                Picker("settings.language", selection: $model.language) {
                    Text("settings.language.system").tag(AppLanguage.system)
                    ForEach(AppLanguage.allCases.filter { $0 != .system }) { lang in
                        Text(verbatim: lang.endonym).tag(lang)
                    }
                }
                .onChange(of: model.language) { _, _ in restartNotice = true }
                if restartNotice { Text("settings.language.restart").font(.caption).foregroundStyle(.secondary) }
                Picker("settings.theme", selection: $model.theme) {
                    ForEach(ThemePreference.allCases) { Text(L10n.t("theme.\($0.rawValue)")).tag($0) }
                }
                Picker("settings.numerals", selection: $model.settings.numerals) {
                    ForEach(NumeralStyle.allCases) { Text(L10n.t("numerals.\($0.rawValue)")).tag($0) }
                }
                Picker("settings.clock", selection: $model.settings.use24HourClock) {
                    Text("settings.clock.system").tag(Bool?.none)
                    Text("settings.clock.12").tag(Bool?.some(false))
                    Text("settings.clock.24").tag(Bool?.some(true))
                }
            }
            Section("settings.location") {
                LabeledContent("settings.currentLocation", value: model.settings.location?.name ?? L10n.t("common.notSet"))
                Button { showPicker = true } label: { Text("settings.changeLocation") }
                    .accessibilityIdentifier("settings.changeLocation") // l10n-ignore (UI test identifier)
                Toggle("settings.travelMode", isOn: $model.settings.travelMode)
                Text("settings.travelMode.footer").font(.caption).foregroundStyle(.secondary)
            }
            Section("settings.display") {
                Toggle("settings.showImsak", isOn: $model.settings.showImsak)
                Toggle("settings.showNight", isOn: $model.settings.showMidnightAndLastThird)
                Toggle("settings.liveActivity", isOn: $model.liveActivityEnabled)
            }
            Section("settings.accessibility") {
                Toggle("settings.haptics", isOn: $model.hapticsEnabled)
                Toggle("settings.sounds", isOn: $appSounds)
                Toggle("settings.spokenCountdown", isOn: $model.spokenCountdown)
                Text("settings.accessibility.footer").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("settings.worshipTracking", isOn: $model.worshipTrackingEnabled)
                Toggle("settings.iCloudSync", isOn: $iCloudSync)
                    .onChange(of: iCloudSync) { _, _ in restartNotice = true }
            } header: { Text("settings.data") } footer: { Text("settings.iCloudSync.footer") }
            Section {
                Toggle("settings.analytics", isOn: $analytics)
                    .onChange(of: analytics) { _, v in AnalyticsService.shared.isEnabled = v }
                NavigationLink(value: Route.privacy) { Text("legal.privacy.title") }
            } header: { Text("settings.privacy") } footer: { Text("settings.analytics.footer") }
            Section("settings.yourData") {
                Button { exportURL = DataExporter(context: context).export() } label: { Label("settings.export", systemImage: "square.and.arrow.up") }
                if let exportURL {
                    ShareLink(item: exportURL) { Label("settings.shareExport", systemImage: "doc") }
                }
                Button(role: .destructive) { confirmErase = true } label: { Label("settings.erase", systemImage: "trash") }
            }
        }
        .mihrabScreen(.more)
        .navigationTitle("settings.title")
        .sheet(isPresented: $showPicker) {
            LocationPickerView { model.settings.location = $0 }
        }
        .alert("settings.erase.confirm", isPresented: $confirmErase) {
            Button("settings.erase.action", role: .destructive) {
                model.eraseAllData(modelContext: ModelContextProvider(context: context))
            }
            Button("common.cancel", role: .cancel) {}
        } message: { Text("settings.erase.message") }
    }
}

/// Exports the user's private logs as JSON (data portability).
struct DataExporter {
    let context: ModelContext

    func export() -> URL? {
        struct Dump: Encodable {
            var prayers: [[String: String]] = []
            var voluntary: [[String: String]] = []
            var fasts: [[String: String]] = []
            var quranSessions: [[String: String]] = []
            var bookmarks: [[String: String]] = []
            var khatmas: [[String: String]] = []
            var dhikr: [[String: String]] = []
            var exportedAt = ISO8601DateFormatter().string(from: Date())
        }
        var d = Dump()
        let iso = ISO8601DateFormatter()
        d.prayers = ((try? context.fetch(FetchDescriptor<PrayerLog>())) ?? []).map {
            ["day": $0.dayKey, "prayer": $0.prayer, "status": $0.statusRaw, "congregation": "\($0.inCongregation)"]
        }
        d.voluntary = ((try? context.fetch(FetchDescriptor<VoluntaryLog>())) ?? []).map {
            ["day": $0.dayKey, "kind": $0.kindRaw, "rakahs": "\($0.rakahs)"]
        }
        d.fasts = ((try? context.fetch(FetchDescriptor<FastLog>())) ?? []).map {
            ["day": $0.dayKey, "kind": $0.kindRaw, "completed": "\($0.completed)"]
        }
        d.quranSessions = ((try? context.fetch(FetchDescriptor<QuranSession>())) ?? []).map {
            ["day": $0.dayKey, "pages": "\($0.pagesRead)", "seconds": "\($0.seconds)"]
        }
        d.bookmarks = ((try? context.fetch(FetchDescriptor<QuranBookmark>())) ?? []).map {
            ["surah": "\($0.surah)", "ayah": "\($0.ayah)", "note": $0.note, "created": iso.string(from: $0.createdAt)]
        }
        d.khatmas = ((try? context.fetch(FetchDescriptor<KhatmaPlan>())) ?? []).map {
            ["title": $0.title, "start": iso.string(from: $0.startDate), "days": "\($0.targetDays)", "currentPage": "\($0.currentPage)"]
        }
        d.dhikr = ((try? context.fetch(FetchDescriptor<DhikrLog>())) ?? []).map {
            ["day": $0.dayKey, "id": $0.dhikrID, "count": "\($0.count)"]
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(d) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mihrab-export.json")
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }
}

struct SourcesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section { Text("sources.intro").font(.footnote) }
            if let sources = model.content.quran?.sources(), !sources.isEmpty {
                Section("sources.database") {
                    ForEach(sources) { s in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.name).font(.headline)
                            Text(L10n.t("sources.versionRetrieved", s.version, s.retrievedAt)).font(.caption).foregroundStyle(.secondary)
                            Text(s.license).font(.caption)
                            if let url = URL(string: s.url) { Link(s.url, destination: url).font(.caption) }
                        }
                    }
                }
            }
            Section("sources.other") {
                SourceRow(name: "sources.adhkar.name", detail: "sources.adhkar.detail")
                SourceRow(name: "sources.translations.name", detail: "sources.translations.detail", url: "https://quranenc.com")
                SourceRow(name: "sources.hadith.name", detail: "sources.hadith.detail", url: "https://hadeethenc.com")
                SourceRow(name: "sources.recitations.name", detail: "sources.recitations.detail")
                SourceRow(name: "sources.adhan.name", detail: "sources.adhan.detail", url: "https://commons.wikimedia.org/wiki/Category:Adhan")
                SourceRow(name: "sources.font.name", detail: "sources.font.detail")
                SourceRow(name: "sources.prayer.name", detail: "sources.prayer.detail")
                SourceRow(name: "sources.cities.name", detail: "sources.cities.detail")
            }
            Section {
                Text(L10n.t("sources.contentVersion", model.content.quran?.metadata("content_version") ?? "-")).font(.caption)
                ContactDeveloperButton(titleKey: "sources.reportError", systemImage: "exclamationmark.bubble", subjectKey: "contact.contentError")
            }
        }
        .mihrabScreen(.more)
        .navigationTitle("sources.title")
    }
}

private struct SourceRow: View {
    let name: LocalizedStringKey
    let detail: LocalizedStringKey
    var url: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.headline)
            Text(detail).font(.caption).foregroundStyle(.secondary)
            if let url, let u = URL(string: url) { Link(url, destination: u).font(.caption) }
        }
    }
}

struct AnnouncementsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        List {
            if model.remote.announcements.isEmpty {
                MessageStateView(systemImage: "megaphone", title: "announcements.empty", message: "announcements.emptyBody")
            }
            ForEach(model.remote.announcements) { a in
                VStack(alignment: .leading, spacing: 6) {
                    Text(a.title).font(.headline)
                    Text(a.body)
                    Text(a.publishedAt, style: .date).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .mihrabScreen(.more)
        .navigationTitle("announcements.title")
        .refreshable { await model.remote.refresh() }
    }
}

struct HelpView: View {
    var body: some View {
        List {
            ForEach(["help.q1", "help.q2", "help.q3", "help.q4", "help.q5", "help.q6"], id: \.self) { key in
                DisclosureGroup(LocalizedStringKey(key)) { Text(LocalizedStringKey(key + ".a")).font(.callout) }
            }
        }
        .mihrabScreen(.more)
        .navigationTitle("help.title")
    }
}
