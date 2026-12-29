import SwiftUI
import SwiftData
import PrayerKit

struct MoreView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            PageSection("more.band.tools") {
                NavigationLink(value: Route.qibla) { MihrabListLabel("qibla.title", systemImage: "location.north.line") }
                NavigationLink(value: Route.hijriCalendar) { MihrabListLabel("calendar.title", systemImage: "calendar") }
                    .accessibilityIdentifier("more.calendar") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.ramadan) { MihrabListLabel("ramadan.title", systemImage: "moon.stars") }
                NavigationLink(value: Route.zakat) { MihrabListLabel("zakat.title", systemImage: "banknote") }
                    .accessibilityIdentifier("more.zakat") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.hajj) { MihrabListLabel("hajj.title", systemImage: "building.columns.fill") }
                    .accessibilityIdentifier("more.hajj") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.travel) { MihrabListLabel("travel.title", systemImage: "airplane") }
                if model.remote.isEnabled("assistant") {
                    NavigationLink(value: Route.assistant) { MihrabListLabel("assistant.title", systemImage: "sparkle.magnifyingglass") }
                        .accessibilityIdentifier("more.assistant") // l10n-ignore (UI test identifier)
                }
            }
            PageSection("more.band.new") {
                NavigationLink(value: Route.voiceCommands) { MihrabListLabel("voice.title", systemImage: "mic") }
                NavigationLink(value: Route.hadithCheck) { MihrabListLabel("hadithCheck.title", systemImage: "checkmark.seal") }
                NavigationLink(value: Route.groups) { MihrabListLabel("groups.title", systemImage: "person.3") }
                NavigationLink(value: Route.kids) { MihrabListLabel("kids.title", systemImage: "star") }
                    .accessibilityIdentifier("more.kids") // l10n-ignore (UI test identifier)
            }
            PageSection("settings.title") {
                NavigationLink(value: Route.settings) { MihrabListLabel("settings.title", systemImage: "gearshape") }
                    .accessibilityIdentifier("more.settings") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.notificationSettings) { MihrabListLabel("settings.notifications", systemImage: "bell") }
                    .accessibilityIdentifier("more.notifications") // l10n-ignore (UI test identifier)
                NavigationLink(value: Route.prayerSettings) { MihrabListLabel("settings.prayerCalculation", systemImage: "slider.horizontal.3") }
            }
            PageSection("more.band.about") {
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
            PageSection {
                NavigationLink(value: Route.about) { MihrabListLabel("about.title", systemImage: "info.circle") }
                    .accessibilityIdentifier("more.about") // l10n-ignore (UI test identifier)
                ContactDeveloperButton()
            } footer: {
                Text(L10n.t("about.version", Bundle.main.versionString))
            }
        }
        .mihrabScreen(.more)
        .screenTitle("tab.more")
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
    @AppStorage(ReduceMotion.key) private var stopMotion = false
    @AppStorage(SimpleHomeView.storageKey) private var simpleMode = false

    var body: some View {
        @Bindable var model = model
        List {
            PageSection("settings.general") {
                Picker("settings.language", tile: "globe", selection: $model.language) {
                    Text("settings.language.system").tag(AppLanguage.system)
                    ForEach(AppLanguage.allCases.filter { $0 != .system }) { lang in
                        Text(verbatim: lang.endonym).tag(lang)
                    }
                }
                .wrappingPickers()
                .onChange(of: model.language) { _, _ in restartNotice = true }
                if restartNotice { Text("settings.language.restart").font(.caption).foregroundStyle(MihrabPalette.textSecondary) }
                Picker("settings.theme", tile: "circle.lefthalf.filled", selection: $model.theme) {
                    ForEach(ThemePreference.allCases) { Text(L10n.t("theme.\($0.rawValue)")).tag($0) }
                }
                .wrappingPickers()
                Picker("settings.numerals", tile: "textformat.123", selection: $model.settings.numerals) {
                    ForEach(NumeralStyle.allCases) { Text(L10n.t("numerals.\($0.rawValue)")).tag($0) }
                }
                .wrappingPickers()
                Picker("settings.clock", tile: "clock", selection: $model.settings.use24HourClock) {
                    Text("settings.clock.system").tag(Bool?.none)
                    Text("settings.clock.12").tag(Bool?.some(false))
                    Text("settings.clock.24").tag(Bool?.some(true))
                }
                .wrappingPickers()
            }
            PageSection("settings.location") {
                LabeledContent { Text(model.settings.location?.name ?? L10n.t("common.notSet")) } label: { RowLabel("settings.currentLocation", "mappin.and.ellipse") }
                Button { showPicker = true } label: { Label("settings.changeLocation", systemImage: "map") }
                    .accessibilityIdentifier("settings.changeLocation") // l10n-ignore (UI test identifier)
                Toggle("settings.travelMode", tile: "location", isOn: $model.settings.travelMode)
                Text("settings.travelMode.footer").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }
            PageSection("settings.display") {
                Toggle("settings.showImsak", tile: "moon.haze", isOn: $model.settings.showImsak)
                Toggle("settings.showNight", tile: "moon.stars", isOn: $model.settings.showMidnightAndLastThird)
                Toggle("settings.liveActivity", tile: "platter.filled.top.iphone", isOn: $model.liveActivityEnabled)
            }
            PageSection {
                Toggle("simple.toggle", tile: "rectangle.grid.1x2", isOn: $simpleMode)
            } footer: { Text("simple.footer") }
            PageSection("settings.accessibility") {
                Toggle("settings.stopMotion", tile: "pause.circle", isOn: $stopMotion)
                Toggle("settings.haptics", tile: "iphone.radiowaves.left.and.right", isOn: $model.hapticsEnabled)
                Toggle("settings.sounds", tile: "speaker.wave.2", isOn: $appSounds)
                Toggle("settings.spokenCountdown", tile: "waveform", isOn: $model.spokenCountdown)
            }
            PageSection {
                Toggle("settings.worshipTracking", tile: "checklist", isOn: $model.worshipTrackingEnabled)
                Toggle("settings.iCloudSync", tile: "icloud", isOn: $iCloudSync)
                    .onChange(of: iCloudSync) { _, _ in restartNotice = true }
            } header: { Text("settings.data") } footer: { Text("settings.iCloudSync.footer") }
            PageSection {
                Toggle("settings.analytics", tile: "chart.bar", isOn: $analytics)
                    .onChange(of: analytics) { _, v in AnalyticsService.shared.isEnabled = v }
                NavigationLink(value: Route.privacy) { Label("legal.privacy.title", systemImage: "hand.raised") }
            } header: { Text("settings.privacy") } footer: { Text("settings.analytics.footer") }
            PageSection("settings.yourData") {
                Button { exportURL = DataExporter(context: context).export() } label: { Label("settings.export", systemImage: "square.and.arrow.up") }
                if let exportURL {
                    ShareLink(item: exportURL) { Label("settings.shareExport", systemImage: "doc") }
                }
                Button(role: .destructive) { confirmErase = true } label: { Label("settings.erase", systemImage: "trash") }
            }
            RestoreDefaultsSection()
        }
        .mihrabScreen(.more)
        .screenTitle("settings.title")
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

/// Puts every setting back to how the app first came; the location and the user's records stay.
struct RestoreDefaultsSection: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false

    var body: some View {
        PageSection {
            Button { confirming = true } label: { Label("settings.restoreDefaults", systemImage: "arrow.counterclockwise") }
                .accessibilityIdentifier("settings.restoreDefaults") // l10n-ignore (UI test identifier)
        } footer: { Text("settings.restoreDefaults.footer") }
        .alert("settings.restoreDefaults.confirm", isPresented: $confirming) {
            Button("settings.restoreDefaults.action", role: .destructive) {
                model.restoreDefaultSettings()
                if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(L10n.t("settings.restoreDefaults.done")) }
            }
            Button("common.cancel", role: .cancel) {}
        } message: { Text("settings.restoreDefaults.message") }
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
            var guides: [[String: String]] = []
            var hifz: [[String: String]] = []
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
        d.guides = ((try? context.fetch(FetchDescriptor<RoutineLog>())) ?? []).map { ["guide": $0.guide, "day": $0.dayKey, "items": $0.itemsRaw] }
        d.hifz = ((try? context.fetch(FetchDescriptor<HifzItem>())) ?? []).map {
            ["surah": "\($0.surah)", "from": "\($0.from)", "to": "\($0.to)", "due": iso.string(from: $0.dueAt), "repetitions": "\($0.repetitions)"]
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

/// The one place that names every source and licence in the app. Everywhere else the app
/// shows content without credit lines; the religious references under each dhikr stay.
struct SourcesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let installed = model.translations?.installed() ?? []
        List {
            PageSection { Text("sources.intro").font(.footnote) }

            PageSection("sources.section.quran") {
                ForEach(model.content.quran?.sources() ?? []) { s in
                    SourceRow(title: s.name, lines: [s.license, L10n.t("quran.versionLabel", s.version)], url: s.url)
                }
            }

            PageSection("sources.section.translations") {
                SourceRow(title: L10n.t("sources.quranEnc"), lines: [L10n.t("sources.quranEnc.detail")], url: "https://quranenc.com")
                ForEach(installed) { info in
                    SourceRow(title: info.title ?? info.key, lines: [L10n.t("quran.versionLabel", info.version ?? "-")], url: nil)
                }
            }

            PageSection("sources.section.hadith") {
                SourceRow(title: L10n.t("sources.hadeethEnc"), lines: [L10n.t("sources.hadeethEnc.detail")], url: "https://hadeethenc.com")
            }

            PageSection("sources.section.adhkar") {
                SourceRow(title: L10n.t("sources.hisn"), lines: [L10n.t("sources.hisn.detail")], url: nil)
            }

            PageSection("sources.section.recitations") {
                SourceRow(title: "EveryAyah.com", lines: [L10n.t("sources.recitations.detail")], url: "https://everyayah.com")
                SourceRow(title: "QuranicAudio.com", lines: [L10n.t("sources.recitations.mirror")], url: "https://quranicaudio.com")
                Text(model.repository.reciters.map(\.localizedName).joined(separator: "، "))
                    .font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }

            PageSection("sources.section.adhan") {
                SourceRow(title: L10n.t("sound.adhan.beautiful"), lines: ["Adam-synagda — CC0"],
                          url: "https://commons.wikimedia.org/wiki/File:Beautiful_adhan.ogg")
                SourceRow(title: L10n.t("sound.adhan.azeez"), lines: ["Aaqib Azeez — CC0"],
                          url: "https://commons.wikimedia.org/wiki/File:The_Adhan_-_Muslim_Call_to_Prayer_-_Aaqib_Azeez.mp3")
                SourceRow(title: L10n.t("sound.adhan.andrewler"), lines: ["Andrewler — CC BY-SA 4.0"],
                          url: "https://commons.wikimedia.org/wiki/File:Azan.ogg")
            }

            PageSection("sources.section.data") {
                SourceRow(title: L10n.t("sources.prayer.name"), lines: [L10n.t("sources.prayer.detail")], url: nil)
                SourceRow(title: L10n.t("sources.cities.name"), lines: ["GeoNames — CC BY 4.0"], url: "https://www.geonames.org")
                SourceRow(title: L10n.t("sources.prices.name"), lines: ["gold-api.com · exchangerate-api.com"], url: "https://gold-api.com")
            }

            PageSection("sources.section.type") {
                SourceRow(title: "Amiri Quran — Khaled Hosny", lines: ["SIL Open Font License 1.1"], url: "https://github.com/aliftype/amiri")
                SourceRow(title: "Reem Kufi — Khaled Hosny", lines: ["SIL Open Font License 1.1"], url: "https://github.com/aliftype/reem-kufi")
            }

            PageSection {
                ContactDeveloperButton(titleKey: "sources.reportError", systemImage: "exclamationmark.bubble", subjectKey: "contact.contentError")
            }
        }
        .mihrabScreen(.more)
        .screenTitle("sources.title")
    }
}

private struct SourceRow: View {
    let title: String
    let lines: [String]
    let url: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(.headline)
            ForEach(lines.filter { !$0.isEmpty }, id: \.self) { Text(verbatim: $0).font(.caption).foregroundStyle(MihrabPalette.textSecondary) }
            if let url, let u = URL(string: url) {
                Link(destination: u) { Text(verbatim: u.host() ?? url).font(.caption) }
            }
        }
        .accessibilityElement(children: .combine)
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
                    Text(a.publishedAt, style: .date).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                }
            }
        }
        .mihrabScreen(.more)
        .screenTitle("announcements.title")
        .refreshable { await model.remote.refresh() }
    }
}

struct HelpView: View {
    var body: some View {
        List {
            PageSection {
                ForEach(["help.q1", "help.q2", "help.q3", "help.q4", "help.q5", "help.q6"], id: \.self) { key in
                    DisclosureGroup { Text(LocalizedStringKey(key + ".a")).font(.callout).lineSpacing(4) } label: {
                        Text(LocalizedStringKey(key)).font(.body.weight(.medium)).padding(.vertical, 6)
                    }
                }
            }
        }
        .mihrabScreen(.more)
        .screenTitle("help.title")
    }
}
