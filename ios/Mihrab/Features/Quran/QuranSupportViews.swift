import SwiftUI
import SwiftData
import PrayerKit

// MARK: - Reading settings

struct QuranSettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("quran.theme") private var themeRaw = ""

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Picker("quran.script", selection: $model.quranTextStyle) {
                    Text("quran.script.simple").tag(QuranTextStyle.simple)
                    Text("quran.script.uthmani").tag(QuranTextStyle.uthmani)
                }
                VStack(alignment: .leading) {
                    Text("quran.fontSize")
                    Slider(value: $model.quranFontScale, in: 0.8...2.2, step: 0.1) { Text("quran.fontSize") }
                    Text(verbatim: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
                        .font(FontRegistry.quran(scale: model.quranFontScale))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityHidden(true)
                }
            } header: { Text("quran.text") } footer: { Text("quran.script.footer") }
            Section("reader.theme") {
                HStack(spacing: 12) {
                    ForEach(QuranTheme.allCases) { t in
                        let selected = (QuranTheme(rawValue: themeRaw) ?? (model.quranNightMode ? .night : .ivory)) == t
                        Button {
                            themeRaw = t.rawValue
                            model.quranNightMode = t == .night
                            Haptics.tap()
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    MushafPaper(theme: t)
                                    Text(verbatim: "ٱلْحَمْدُ لِلَّهِ").font(FontRegistry.quran(scale: 0.55)).foregroundStyle(t.ink)
                                }
                                .frame(height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected ? MihrabPalette.gold : MihrabPalette.hairline, lineWidth: selected ? 2 : 0.75))
                                Text(t.titleKey).font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }
            Section("quran.translationUnderAyah") {
                let installed = model.translations?.installed() ?? []
                Picker("quran.translation", selection: $model.translationKey) {
                    Text("common.none").tag(String?.none)
                    ForEach(installed) { Text($0.title ?? $0.key).tag(String?.some($0.key)) }
                }
                NavigationLink(value: Route.translations) { Text("quran.translations") }
            }
            Section("quran.recitation") {
                Picker("quran.reciter", selection: $model.reciterID) {
                    ForEach(model.repository.reciters) { Text($0.localizedName).tag($0.id) }
                }
                NavigationLink(value: Route.reciterDownloads) { Text("quran.downloads") }
            }
            Section("quran.dailyGoal") {
                Stepper(value: $model.dailyQuranGoalPages, in: 0...60) {
                    Text(model.dailyQuranGoalPages == 0 ? L10n.t("common.off") : L10n.t("quran.pagesPerDay", model.dailyQuranGoalPages))
                }
            }
        }
        .mihrabScreen(.quran)
        .navigationTitle("quran.settings")
    }
}

// MARK: - Translations & tafsir (QuranEnc)

struct TranslationsView: View {
    @Environment(AppModel.self) private var model
    @State private var language = ["ar", "ur", "fa", "tr", "id", "bn"].contains(L10n.languageCode) ? L10n.languageCode : "en"
    @State private var available: [TranslationInfo] = []
    @State private var loading = false
    @State private var error: String?
    @State private var progress: [String: Double] = [:]
    @State private var installed: [TranslationInfo] = []

    private let languages = ["ar", "en", "ur", "fa", "id", "tr", "bn", "fr", "es", "de", "pt", "zh", "hi", "ta", "sw",
                             "ha", "am", "so", "uz", "ku", "ps", "bs", "sq", "ja", "vi", "th", "tl"]

    var body: some View {
        List {
            if !installed.isEmpty {
                Section("quran.installed") {
                    ForEach(installed) { info in
                        HStack {
                            Text(info.title ?? info.key)
                            Spacer()
                            if let remote = available.first(where: { $0.key == info.key }),
                               model.translations?.needsUpdate(installed: info, remote: remote) == true {
                                Button("quran.update") { download(remote) }.buttonStyle(.bordered)
                            }
                        }
                        .swipeActions {
                            Button("common.delete", role: .destructive) {
                                model.translations?.remove(info.key)
                                if model.translationKey == info.key { model.translationKey = nil }
                                refreshInstalled()
                            }
                        }
                    }
                }
            }
            Section {
                Picker("quran.language", selection: $language) {
                    ForEach(languages, id: \.self) { code in
                        Text(verbatim: TimeText.locale(for: model.settings).localizedString(forLanguageCode: code) ?? code).tag(code)
                    }
                }
                if loading { ProgressView().accessibilityLabel(Text("common.loading")) }
                if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                if !loading, error == nil, available.isEmpty {
                    Text("quran.noneForLanguage").font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(available.filter { info in !installed.contains { $0.key == info.key } }) { info in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.title ?? info.key)
                            if let d = info.description, !d.isEmpty { Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        }
                        Spacer()
                        if let p = progress[info.key] {
                            ProgressView(value: p).frame(width: 60)
                                .accessibilityValue(Text(TimeText.number(Int(p * 100), settings: model.settings) + "%"))
                        } else {
                            Button { download(info) } label: { Image(systemName: "arrow.down.circle") }
                                .accessibilityLabel(Text(L10n.t("quran.downloadNamed", info.title ?? info.key)))
                        }
                    }
                }
            } header: { Text("quran.available") }
        }
        .mihrabScreen(.quran)
        .offlineNotice("offline.translations")
        .navigationTitle("quran.translations")
        // Loaded again by itself when the connection comes back.
        .task(id: [language, Connectivity.shared.isOnline ? "1" : "0"]) { await loadList() } // l10n-ignore (task id)
        .onAppear(perform: refreshInstalled)
    }

    private func refreshInstalled() { installed = model.translations?.installed() ?? [] }

    private func loadList() async {
        loading = true; error = nil
        do { available = try await QuranEncService().list(language: language) }
        catch { self.error = Connectivity.message(for: error, otherwise: "error.network") }
        loading = false
    }

    private func download(_ info: TranslationInfo) {
        guard let store = model.translations, progress[info.key] == nil else { return }
        progress[info.key] = 0
        let kind = (info.key.contains("moyassar") || info.key.contains("mokhtasar")) ? "tafsir" : "translation"
        Task {
            do {
                try await store.download(info, kind: kind) { p in Task { @MainActor in progress[info.key] = p } }
                MisbahaFeedback.shared.done()
            } catch {
                self.error = Connectivity.isOffline(error) || !Connectivity.shared.isOnline
                    ? L10n.t("offline.error") : L10n.t("quran.downloadFailed", info.title ?? info.key)
                if UIAccessibility.isVoiceOverRunning, let message = self.error { SpeechService.shared.say(message) }
            }
            progress[info.key] = nil
            refreshInstalled()
        }
    }
}

// MARK: - Offline recitations

struct ReciterDownloadsView: View {
    @Environment(AppModel.self) private var model
    @State private var used: Int64 = 0

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                Picker("quran.reciter", selection: $model.reciterID) {
                    ForEach(model.repository.reciters) { r in
                        Text(r.localizedName).tag(r.id)
                    }
                }
                LabeledContent("quran.storageUsed", value: ByteCountFormatter.string(fromByteCount: used, countStyle: .file))
            }
            if let reciter = model.reciter, let store = model.content.quran {
                Section("quran.surahs") {
                    ForEach(store.surahs) { surah in
                        let key = DownloadService.key(reciter, surah.id)
                        HStack {
                            Text(verbatim: "\(surah.id). \(surah.localizedName)")
                            Spacer()
                            if let p = model.downloads.progress[key] {
                                ProgressView(value: p).frame(width: 70)
                                Button { model.downloads.cancel(reciter, surah: surah.id) } label: { Image(systemName: "xmark.circle") }
                                    .accessibilityLabel(Text("common.cancel"))
                            } else if model.downloads.isDownloaded(reciter, surah: surah.id, ayahCount: surah.ayahCount) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    .accessibilityLabel(Text("quran.downloaded"))
                            } else {
                                Button { model.downloads.download(reciter, surah: surah.id, ayahCount: surah.ayahCount) } label: {
                                    Image(systemName: "arrow.down.circle")
                                }
                                .accessibilityLabel(Text(L10n.t("quran.downloadNamed", surah.localizedName)))
                            }
                        }
                    }
                }
                if let failure = model.downloads.lastFailure {
                    Section {
                        Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(MihrabPalette.terracotta)
                    }
                }
                Section {
                    Button("quran.deleteReciterDownloads", role: .destructive) {
                        model.downloads.delete(reciter); used = model.downloads.usedBytes()
                    }
                }
            }
        }
        .mihrabScreen(.quran)
        .offlineNotice("offline.downloads")
        .navigationTitle("quran.downloads")
        .onAppear { used = model.downloads.usedBytes() }
        .onChange(of: model.downloads.progress.count) { _, _ in used = model.downloads.usedBytes() }
    }
}

// MARK: - Khatma planner

struct KhatmaView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(sort: \KhatmaPlan.startDate, order: .reverse) private var plans: [KhatmaPlan]
    @State private var showNew = false

    var body: some View {
        List {
            if plans.isEmpty {
                MessageStateView(systemImage: "flag.checkered", title: "khatma.emptyTitle", message: "khatma.emptyBody",
                                 actionTitle: "khatma.new") { showNew = true }
                    .listRowBackground(Color.clear)
            }
            ForEach(plans) { plan in
                Section { KhatmaRow(plan: plan) }
            }
            .onDelete { idx in idx.map { plans[$0] }.forEach(context.delete) }
        }
        .mihrabScreen(.quran)
        .navigationTitle("khatma.title")
        .toolbar { Button { showNew = true } label: { Image(systemName: "plus") }.accessibilityLabel(Text("khatma.new")) }
        .sheet(isPresented: $showNew) { NewKhatmaSheet() }
    }
}

struct KhatmaRow: View {
    @Environment(AppModel.self) private var model
    @Bindable var plan: KhatmaPlan

    var body: some View {
        let expected = plan.expectedPage(on: Date())
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(plan.title.isEmpty ? L10n.t("khatma.title") : plan.title).font(.headline)
                Spacer()
                if plan.completedAt != nil { Label("khatma.completed", systemImage: "checkmark.seal.fill").foregroundStyle(.green) }
            }
            ProgressView(value: min(1, max(0, plan.progress)))
                .accessibilityValue(Text(TimeText.number(Int(plan.progress * 100), settings: model.settings) + "%"))
            Text(L10n.t("khatma.status", min(plan.currentPage, plan.totalPages), plan.totalPages, plan.pagesPerDay))
                .font(.subheadline)
            if plan.completedAt == nil {
                Text(plan.currentPage >= expected ? L10n.t("khatma.onTrack") : L10n.t("khatma.behind", expected - plan.currentPage))
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    NavigationLink(value: Route.page(min(plan.currentPage, plan.totalPages))) { Text("khatma.continue") }
                        .buttonStyle(.borderedProminent)
                    Stepper(value: $plan.currentPage, in: plan.startPage...(plan.totalPages + 1)) {
                        Text("khatma.adjustPage")
                    }
                    .onChange(of: plan.currentPage) { _, v in if v > plan.totalPages { plan.completedAt = Date() } else { plan.completedAt = nil } }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct NewKhatmaSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var days = 30
    @State private var startPage = 1
    @State private var ramadan = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("khatma.name", text: $title)
                Stepper(value: $days, in: 3...365) { Text(L10n.t("khatma.days", days)) }
                Stepper(value: $startPage, in: 1...604) { Text(L10n.t("khatma.startPage", startPage)) }
                Toggle("khatma.ramadanPlan", isOn: $ramadan)
                    .onChange(of: ramadan) { _, on in if on { days = model.hijriToday.month == 9 ? max(3, 30 - model.hijriToday.day + 1) : 30 } }
                Section {
                    let perDay = Int((Double(604 - startPage + 1) / Double(days)).rounded(.up))
                    Text(L10n.t("khatma.preview", perDay))
                    Text(L10n.t("khatma.preview.prayers", Int((Double(perDay) / 5).rounded(.up)))).foregroundStyle(.secondary)
                }
            }
            .mihrabScreen(.quran)
            .navigationTitle("khatma.new")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") {
                        context.insert(KhatmaPlan(title: title, targetDays: days, startPage: startPage, isRamadanPlan: ramadan))
                        dismiss()
                    }
                }
            }
        }
    }
}
