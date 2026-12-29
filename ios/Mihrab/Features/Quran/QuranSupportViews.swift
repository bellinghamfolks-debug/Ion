import SwiftUI
import SwiftData
import PrayerKit

// MARK: - Reading settings

struct QuranSettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("quran.theme") private var themeRaw = ""

    var body: some View {
        @Bindable var model = model
        List {
            PageSection {
                Picker("quran.script", tile: "textformat", selection: $model.quranTextStyle) {
                    Text("quran.script.simple").tag(QuranTextStyle.simple)
                    Text("quran.script.uthmani").tag(QuranTextStyle.uthmani)
                }
                .wrappingPickers()
                VStack(alignment: .leading) {
                    // Buttons as well as the slider, for anyone who cannot drag; VoiceOver adjusts the slider.
                    Stepper("quran.fontSize", value: $model.quranFontScale, in: 0.8...2.2, step: 0.1).accessibilityHidden(true)
                    Slider(value: $model.quranFontScale, in: 0.8...2.2, step: 0.1) { Text("quran.fontSize") }
                    Text(verbatim: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
                        .font(FontRegistry.quran(scale: model.quranFontScale))
                        .arabicBlock()
                        .accessibilityHidden(true)
                }
            } header: { Text("quran.text") } footer: { Text("quran.script.footer") }
            PageSection("reader.theme") {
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
                                .clipShape(TileShape(notch: 7))
                                .overlay(TileShape(notch: 7)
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
            PageSection("quran.translationUnderAyah") {
                let installed = model.translations?.installed() ?? []
                Picker("quran.translation", tile: "globe", selection: $model.translationKey) {
                    Text("common.none").tag(String?.none)
                    ForEach(installed) { Text($0.title ?? $0.key).tag(String?.some($0.key)) }
                }
                .wrappingPickers()
                NavigationLink(value: Route.translations) { Text("quran.translations") }
            }
            PageSection("quran.recitation") {
                Picker("quran.reciter", tile: "person.wave.2", selection: $model.reciterID) {
                    ForEach(model.repository.reciters) { Text($0.localizedName).tag($0.id) }
                }
                .wrappingPickers()
                NavigationLink(value: Route.reciterDownloads) { Text("quran.downloads") }
            }
            PageSection("quran.dailyGoal") {
                Stepper(value: $model.dailyQuranGoalPages, in: 0...60) {
                    Text(model.dailyQuranGoalPages == 0 ? L10n.t("common.off") : L10n.t("quran.pagesPerDay", model.dailyQuranGoalPages))
                }
            }
        }
        .mihrabScreen(.quran)
        .screenTitle("quran.settings")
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
                PageSection("quran.installed") {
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
            PageSection {
                Picker("quran.language", tile: "globe", selection: $language) {
                    ForEach(languages, id: \.self) { code in
                        Text(verbatim: TimeText.locale(for: model.settings).localizedString(forLanguageCode: code) ?? code).tag(code)
                    }
                }
                .wrappingPickers()
                if loading { ProgressView().accessibilityLabel(Text("common.loading")) }
                if let error { Text(error).foregroundStyle(MihrabPalette.redAdaptive).font(.footnote) }
                if !loading, error == nil, available.isEmpty {
                    Text("quran.noneForLanguage").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                }
                ForEach(available.filter { info in !installed.contains { $0.key == info.key } }) { info in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.title ?? info.key)
                            if let d = info.description, !d.isEmpty { Text(d).font(.caption).foregroundStyle(MihrabPalette.textSecondary).lineLimit(2) }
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
        .screenTitle("quran.translations")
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
            PageSection {
                Picker("quran.reciter", tile: "person.wave.2", selection: $model.reciterID) {
                    ForEach(model.repository.reciters) { r in
                        Text(r.localizedName).tag(r.id)
                    }
                }
                .wrappingPickers()
                LabeledContent("quran.storageUsed", value: ByteCountFormatter.string(fromByteCount: used, countStyle: .file))
            }
            if let reciter = model.reciter, let store = model.content.quran {
                PageSection("quran.surahs") {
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
                    PageSection {
                        Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(MihrabPalette.redAdaptive)
                    }
                }
                PageSection {
                    Button("quran.deleteReciterDownloads", role: .destructive) {
                        model.downloads.delete(reciter); used = model.downloads.usedBytes()
                    }
                }
            }
        }
        .mihrabScreen(.quran)
        .offlineNotice("offline.downloads")
        .screenTitle("quran.downloads")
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
                PageSection { KhatmaRow(plan: plan) }
            }
            .onDelete { idx in idx.map { plans[$0] }.forEach(context.delete) }
        }
        .mihrabScreen(.quran)
        .screenTitle("khatma.title")
        .toolbar { Button { showNew = true } label: { Image(systemName: "plus") }.accessibilityLabel(Text("khatma.new")) }
        .sheet(isPresented: $showNew) { NewKhatmaSheet() }
    }
}

struct KhatmaRow: View {
    @Environment(AppModel.self) private var model
    @Bindable var plan: KhatmaPlan
    @State private var extending = false

    var body: some View {
        let pace = plan.pace(on: model.now, zone: model.timeZone)
        VStack(alignment: .leading, spacing: 12) {
            AdaptiveStack {
                Text(plan.title.isEmpty ? L10n.t("khatma.title") : plan.title).font(Theme.headline)
                Spacer()
                if pace.isComplete { Label("khatma.completed", systemImage: "checkmark.seal.fill").foregroundStyle(MihrabPalette.emeraldAdaptive) }
            }
            GoldProgressBar(value: min(1, max(0, plan.progress)), height: 8)
                .accessibilityElement()
                .accessibilityLabel(Text("khatma.progress"))
                .accessibilityValue(Text(TimeText.number(Int(plan.progress * 100), settings: model.settings) + "%"))
            if !pace.isComplete {
                KhatmaTodayText(plan: plan, pace: pace)
                NavigationLink(value: Route.page(min(plan.currentPage, plan.totalPages))) {
                    Text(L10n.t("khatma.continueFrom", min(plan.currentPage, plan.totalPages)))
                }
                .buttonStyle(GoldButtonStyle())
                Stepper(value: Binding(get: { plan.currentPage }, set: { plan.move(to: $0, zone: model.timeZone) }),
                        in: plan.startPage...(plan.totalPages + 1)) {
                    Text(L10n.t("khatma.nextPage", min(plan.currentPage, plan.totalPages)))
                }
                Button { extending = true } label: { Label("khatma.moveDeadline", systemImage: "calendar.badge.clock") }
                    .font(.subheadline)
                    .frame(minHeight: 44)
            }
        }
        .padding(.vertical, 6)
        .confirmationDialog("khatma.moveDeadline", isPresented: $extending, titleVisibility: .visible) {
            ForEach([7, 10, 15, 30], id: \.self) { days in
                let pages = KhatmaPlanner.pace(startPage: plan.startPage, totalPages: plan.totalPages, targetDays: days, dayIndex: 0,
                                               pageAtDayStart: plan.currentPage, currentPage: plan.currentPage).pagesToday
                Button(L10n.t("khatma.finishIn", days, pages)) { plan.extend(days: days, on: model.now, zone: model.timeZone) }
            }
        }
    }
}

/// Today's share in words: what is left of it, how it falls on the prayers ahead, and what
/// happens to missed pages.
struct KhatmaTodayText: View {
    @Environment(AppModel.self) private var model
    let plan: KhatmaPlan
    let pace: KhatmaPace

    /// Obligatory prayers still ahead today.
    private var prayersAhead: Int {
        guard let moment = model.moment else { return 0 }
        return Prayer.obligatory.filter { moment.today.time(for: $0) > model.now }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if pace.leftToday == 0 {
                Label("khatma.todayDone", systemImage: "checkmark.circle.fill").foregroundStyle(MihrabPalette.emeraldAdaptive)
                if pace.pagesPerDayAfterToday > 0 {
                    Text(L10n.t("khatma.fromTomorrow", pace.pagesPerDayAfterToday)).font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                }
            } else {
                Text(L10n.t("khatma.today", pace.leftToday, min(plan.currentPage, plan.totalPages), pace.lastPageToday)).font(.callout.weight(.medium))
                if prayersAhead > 1, pace.leftToday > prayersAhead {
                    let share = KhatmaPlanner.split(pace.leftToday, over: prayersAhead).first ?? 0
                    Text(L10n.t("khatma.perPrayer", share, prayersAhead)).font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                }
            }
            Text(pace.isOverdue ? L10n.t("khatma.overdue")
                 : pace.behind > 0 ? L10n.t("khatma.redistributed", pace.behind, pace.daysLeft)
                 : L10n.t("khatma.daysLeft", pace.daysLeft))
                .font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// The active khatma on the Home screen.
struct KhatmaTodayCard: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Query(filter: #Predicate<KhatmaPlan> { $0.completedAt == nil }, sort: \KhatmaPlan.startDate, order: .reverse) private var plans: [KhatmaPlan]

    var body: some View {
        if let plan = plans.first {
            let pace = plan.pace(on: model.now, zone: model.timeZone)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(key: "khatma.todayTitle", systemImage: "flag.checkered")
                    KhatmaTodayText(plan: plan, pace: pace)
                    if pace.leftToday > 0 {
                        Button { router.push(.page(min(plan.currentPage, plan.totalPages))) } label: {
                            Text(L10n.t("khatma.continueFrom", min(plan.currentPage, plan.totalPages)))
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                }
            }
        }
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
            List {
                TextField(name: "khatma.name", text: $title).accessibilityLabel(Text("khatma.name"))
                Stepper(value: $days, in: 3...365) { Text(L10n.t("khatma.days", days)) }
                Stepper(value: $startPage, in: 1...604) { Text(L10n.t("khatma.startPage", startPage)) }
                Toggle("khatma.ramadanPlan", tile: "moon.stars", isOn: $ramadan)
                    .onChange(of: ramadan) { _, on in
                        guard on else { return }
                        let h = model.hijriToday
                        let length = model.settings.hijriCalendar.daysInMonth(year: h.month > 9 ? h.year + 1 : h.year, month: 9)
                        days = h.isRamadan ? max(3, length - h.day + 1) : length
                    }
                PageSection {
                    let perDay = Int((Double(604 - startPage + 1) / Double(days)).rounded(.up))
                    Text(L10n.t("khatma.preview", perDay))
                    Text(L10n.t("khatma.preview.prayers", Int((Double(perDay) / 5).rounded(.up)))).foregroundStyle(MihrabPalette.textSecondary)
                }
            }
            .mihrabScreen(.quran)
            .screenTitle("khatma.new")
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
        .tint(.white)
    }
}
