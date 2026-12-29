import SwiftUI
import SwiftData
import PrayerKit

/// Reader for a surah (verse list) or a mushaf page. Each ayah is a separate accessibility
/// element so VoiceOver users can move verse by verse.
struct QuranReaderView: View {
    enum Start: Hashable { case surah(Int, ayah: Int?), page(Int) }

    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @State private var start: Start
    @State private var ayahs: [Ayah] = []
    @State private var translations: [Int: (text: String, footnotes: String?)] = [:]
    @State private var selected: Ayah?
    @State private var tafsirAyah: Ayah?
    @State private var visibleAyah: Ayah?
    @State private var openedAt = Date()
    @State private var pagesSeen = Set<Int>()
    @State private var showSettings = false
    @AppStorage("quran.theme") private var themeRaw = ""

    @Environment(\.colorScheme) private var systemScheme

    /// The chosen reading theme, or by default night in dark mode and ivory in light mode.
    private var theme: QuranTheme {
        QuranTheme(rawValue: themeRaw) ?? (model.quranNightMode || systemScheme == .dark ? .night : .ivory)
    }

    init(start: Start) { _start = State(initialValue: start) }

    var body: some View {
        Group {
            if let store = model.content.quran {
                reader(store)
            } else {
                ScrollView { ContentMissingNotice().padding() }
            }
        }
        .offlineNotice("offline.recitation")
        .navigationTitle(title)
        .trackScreen("reader")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "textformat.size") }
                    .accessibilityLabel(Text("quran.settings"))
                Button { playFromStart() } label: { Image(systemName: "play.circle") }
                    .accessibilityLabel(Text("quran.listen"))
                    .disabled(model.reciter == nil || ayahs.isEmpty)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.audio.current != nil {
                AudioMiniPlayer().padding(.horizontal).padding(.bottom, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $tafsirAyah) { ayah in TafsirSheet(ayah: ayah) }
        .sheet(isPresented: $showSettings) { NavigationStack { QuranSettingsView().routeDestinations() }.tint(.white).presentationDetents([.large]) }
        .confirmationDialog(Text(selected.map { L10n.t("quran.ayahActions", $0.reference) } ?? ""),
                            isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                            presenting: selected) { ayah in
            Button("quran.playFromHere") { play(from: ayah) }
            Button("quran.repeatAyah") { play(from: ayah, single: true, repeatEach: 3) }
            Button("recite.fromHere") {
                let last = model.content.quran?.surahs.first { $0.id == ayah.surah }?.ayahCount ?? ayah.number
                router.push(.recite(surah: ayah.surah, from: ayah.number, to: min(last, ayah.number + 9)))
            }
            Button("quran.addBookmark") { bookmark(ayah) }
            Button("quran.tafsirAndTranslation") { tafsirAyah = ayah }
            if model.remote.isEnabled("assistant") { Button("ask.title") { router.push(.askAyah(surah: ayah.surah, ayah: ayah.number)) } }
            Button("common.copy") { UIPasteboard.general.string = shareText(ayah) }
        }
        .preferredColorScheme(themeRaw.isEmpty ? nil : theme.scheme)
        .toolbarBackground(theme.paper.opacity(0.94), for: .navigationBar)
        .onAppear { openedAt = Date() }
        .onDisappear(perform: recordSession)
        .onChange(of: model.quranTextStyle) { _, _ in load() }
        .onChange(of: model.translationKey) { _, _ in load() }
    }

    private var title: String {
        guard let store = model.content.quran else { return "" }
        switch start {
        case .surah(let s, _): return store.surahs.first { $0.id == s }?.localizedName ?? ""
        case .page(let p): return L10n.t("quran.pageNumber", p)
        }
    }

    @ViewBuilder
    private func reader(_ store: QuranStore) -> some View {
        if case .page(let p) = start {
            MushafPager(page: Binding(get: { p }, set: { start = .page($0) }), pageCount: store.pageCount) { page in
                AnyView(MushafPageContent(page: page, theme: theme,
                                          onSelect: { selected = $0 },
                                          onVisible: { markVisible($0) },
                                          onTurn: { start = .page($0) })
                    .environment(model)
                    .environment(\.modelContext, context))
            }
            .background(MushafPaper(theme: theme))
            .task(id: start) { load() }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if case .surah(let s, _) = start, let surah = store.surahs.first(where: { $0.id == s }) {
                            IlluminatedSurahHeader(surah: surah, theme: theme)
                            if s != 1, s != 9 { BasmalaOrnament(theme: theme, scale: model.quranFontScale) }
                        }
                        ForEach(ayahs) { ayah in
                            AyahRow(ayah: ayah,
                                    translation: translations[ayah.id]?.text,
                                    isPlaying: model.audio.current == .init(surah: ayah.surah, ayah: ayah.number),
                                    theme: theme)
                                .id(ayah.id)
                                .contentShape(Rectangle())
                                .onTapGesture { selected = ayah }
                                .accessibilityAction(named: Text("quran.ayahActionsShort")) { selected = ayah }
                                .onAppear { markVisible(ayah) }
                        }
                        pager(store)
                    }
                    .padding(.vertical)
                }
                .background(MushafPaper(theme: theme))
                .task(id: start) {
                    load()
                    if case .surah(_, let a?) = start, let target = ayahs.first(where: { $0.number == a }) {
                        try? await Task.sleep(for: .milliseconds(150))
                        proxy.scrollTo(target.id, anchor: .top)
                    }
                }
                .onChange(of: model.audio.current) { _, track in
                    guard let track, let a = ayahs.first(where: { $0.surah == track.surah && $0.number == track.ayah }) else { return }
                    withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo(a.id, anchor: .center) }
                }
            }
        }
    }

    private var basmala: some View {
        Text(verbatim: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
            .font(FontRegistry.quran(scale: model.quranFontScale))
            .frame(maxWidth: .infinity)
            .padding()
            .accessibilityLabel(Text("quran.basmala"))
    }

    @ViewBuilder
    private func pager(_ store: QuranStore) -> some View {
        HStack {
            switch start {
            case .surah(let s, _):
                if s > 1 { Button { start = .surah(s - 1, ayah: nil) } label: { Label("quran.previousSurah", systemImage: "chevron.backward") } }
                Spacer()
                if s < 114 { Button { start = .surah(s + 1, ayah: nil) } label: { Label("quran.nextSurah", systemImage: "chevron.forward") } }
            case .page(let p):
                if p > 1 { Button { start = .page(p - 1) } label: { Label("quran.previousPage", systemImage: "chevron.backward") } }
                Spacer()
                if p < store.pageCount { Button { start = .page(p + 1) } label: { Label("quran.nextPage", systemImage: "chevron.forward") } }
            }
        }
        .buttonStyle(PillButtonStyle())
        .padding()
    }

    private func load() {
        guard let store = model.content.quran else { return }
        switch start {
        case .surah(let s, _): ayahs = store.ayahs(surah: s, style: model.quranTextStyle)
        case .page(let p): ayahs = store.ayahs(page: p, style: model.quranTextStyle)
        }
        translations = [:]
        if let key = model.translationKey, let t = model.translations {
            for s in Set(ayahs.map(\.surah)) {
                let byAyah = t.texts(key: key, surah: s)
                for a in ayahs where a.surah == s { if let v = byAyah[a.number] { translations[a.id] = v } }
            }
        }
        model.audio.surahNameProvider = { s in store.surahs.first { $0.id == s }?.localizedName ?? "\(s)" }
    }

    private func markVisible(_ ayah: Ayah) {
        visibleAyah = ayah
        pagesSeen.insert(ayah.page)
        UserDefaults.standard.set(ayah.surah, forKey: "quran.lastSurah")
        UserDefaults.standard.set(ayah.number, forKey: "quran.lastAyah")
        // Keep a single "continue reading" entry per surah, updated in place.
        let s = ayah.surah
        let existing = (try? context.fetch(FetchDescriptor<ReadingHistory>(predicate: #Predicate { $0.surah == s }))) ?? []
        if let h = existing.first {
            if ayah.number >= h.ayah || Date().timeIntervalSince(h.readAt) > 60 {
                h.ayah = ayah.number; h.page = ayah.page; h.readAt = Date()
            }
        } else {
            context.insert(ReadingHistory(surah: s, ayah: ayah.number, page: ayah.page))
        }
    }

    private func recordSession() {
        let seconds = Int(Date().timeIntervalSince(openedAt))
        guard model.worshipTrackingEnabled, seconds >= 20 else { return }
        let session = QuranSession(dayKey: DayKey.key(Date(), zone: model.timeZone),
                                   pagesRead: pagesSeen.count, ayahsRead: 0, seconds: seconds)
        context.insert(session)
        // Advance an active khatma over the pages read from its place on. Opening a page far
        // ahead (a search result, a bookmark) does not skip what lies between.
        let plans = (try? context.fetch(FetchDescriptor<KhatmaPlan>(predicate: #Predicate { $0.completedAt == nil }))) ?? []
        for plan in plans {
            var next = plan.currentPage
            while pagesSeen.contains(next) { next += 1 }
            if next > plan.currentPage { plan.move(to: next, zone: model.timeZone) }
        }
    }

    private func bookmark(_ ayah: Ayah) {
        context.insert(QuranBookmark(surah: ayah.surah, ayah: ayah.number))
        MisbahaFeedback.shared.done()
    }

    private func shareText(_ ayah: Ayah) -> String {
        let name = model.content.quran?.surahs.first { $0.id == ayah.surah }?.localizedName ?? ""
        return "\(ayah.text)\n— \(name) \(ayah.reference)"
    }

    private func playFromStart() {
        guard let first = ayahs.first else { return }
        play(from: first)
    }

    private func play(from ayah: Ayah, single: Bool = false, repeatEach: Int? = nil) {
        guard let reciter = model.reciter, let store = model.content.quran,
              let surah = store.surahs.first(where: { $0.id == ayah.surah }) else { return }
        if single {
            model.audio.play(surah: ayah.surah, from: ayah.number, to: ayah.number, reciter: reciter, repeatEach: repeatEach)
            return
        }
        if case .page = start {
            // The rest of the page, across surahs when the page holds more than one.
            let rest = ayahs.filter { ($0.surah, $0.number) >= (ayah.surah, ayah.number) }
            var segments: [(surah: Int, from: Int, to: Int)] = []
            for a in rest {
                if let lastSegment = segments.last, lastSegment.surah == a.surah {
                    segments[segments.count - 1].to = a.number
                } else {
                    segments.append((a.surah, a.number, a.number))
                }
            }
            model.audio.play(segments: segments, reciter: reciter)
            return
        }
        model.audio.play(surah: ayah.surah, from: ayah.number, to: surah.ayahCount, reciter: reciter)
    }
}

struct SurahHeader: View {
    let surah: Surah?
    var body: some View {
        if let surah {
            VStack(spacing: 4) {
                Text(surah.nameArabic).font(FontRegistry.quran(scale: 1.1))
                Text(verbatim: "\(surah.nameTransliterated) · \(surah.nameTranslated)").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Theme.accent.opacity(0.08), in: TileShape(notch: 7))
            .padding(.horizontal)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

struct AyahRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let ayah: Ayah
    let translation: String?
    let isPlaying: Bool
    var theme: QuranTheme = .ivory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            (Text(verbatim: ayah.text) + Text(verbatim: " " + Self.marker(ayah.number)).foregroundColor(theme.marker))
                .font(FontRegistry.quran(scale: model.quranFontScale))
                .foregroundStyle(theme.ink)
                .lineSpacing(14)
                .arabicBlock()
                .textSelection(.enabled)
            if let translation {
                Text(translation)
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(theme.secondaryInk)
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if ayah.sajda > 0 {
                HStack(spacing: 6) {
                    StarPolygon(points: 8, innerRatio: 0.6).fill(theme.marker).frame(width: 12, height: 12)
                    Text("quran.sajda").font(.caption.weight(.semibold))
                }
                .foregroundStyle(theme.marker)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background {
            if isPlaying {
                TileShape(notch: 10)
                    .fill(theme.marker.opacity(theme == .night ? 0.16 : 0.10))
                    .overlay(alignment: .trailing) {
                        LintelShape().fill(theme.marker).frame(width: 3).padding(.vertical, 10)
                    }
                    .padding(.horizontal, 8)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: isPlaying)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: L10n.t("quran.ayahNumber", ayah.number) + ". ")
                            + Text(arabicSpoken: ayah.spoken.isEmpty ? ayah.text : ayah.spoken)
                            + Text(verbatim: translation.map { ". \($0)" } ?? ""))
        .accessibilityHint(Text("quran.ayahHint"))
    }

    /// Ayah end marker using Arabic-Indic digits inside an ornate parenthesis.
    static func marker(_ n: Int) -> String {
        let digits = String(n).map { c -> Character in
            guard let d = c.wholeNumberValue else { return c }
            return Character(UnicodeScalar(0x0660 + d)!)
        }
        return "\u{FD3F}\(String(digits))\u{FD3E}"
    }
}

struct AudioMiniPlayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let audio = model.audio
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                if let c = audio.current {
                    Text(verbatim: "\(audio.surahNameProvider(c.surah)) \(c.surah):\(c.ayah)").font(.subheadline.bold())
                }
                Text(audio.reciter?.localizedName ?? "").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                if let e = audio.errorMessage { Text(e).font(.caption).foregroundStyle(MihrabPalette.redAdaptive) }
            }
            Spacer()
            Button { audio.previous() } label: { Image(systemName: "backward.fill") }
                .accessibilityLabel(Text("audio.previous"))
            Button { audio.togglePause() } label: { Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill").font(.title2) }
                .accessibilityLabel(Text(audio.isPlaying ? "audio.pause" : "audio.play"))
            Button { audio.next() } label: { Image(systemName: "forward.fill") }
                .accessibilityLabel(Text("audio.next"))
            Menu {
                Picker("audio.speed", selection: Binding(get: { audio.rate }, set: { audio.rate = $0 })) {
                    ForEach([Float(0.75), 1.0, 1.25, 1.5], id: \.self) { Text(verbatim: "\($0)×").tag($0) }
                }
                Picker("audio.verseRepeat", selection: Binding(get: { audio.verseRepeat }, set: { audio.verseRepeat = $0 })) {
                    ForEach([1, 2, 3, 5, 10], id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                Picker("audio.rangeRepeat", selection: Binding(get: { audio.rangeRepeat }, set: { audio.rangeRepeat = $0 })) {
                    ForEach([1, 2, 3, 5], id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                Picker("audio.sleepTimer", selection: Binding(
                    get: { audio.sleepAtSurahEnd ? -1 : audio.sleepTimerMinutes ?? 0 },
                    set: { v in
                        audio.sleepTimerMinutes = v > 0 ? v : nil
                        audio.sleepAtSurahEnd = v == -1
                    })) {
                    Text("audio.off").tag(0)
                    Text("audio.untilSurahEnd").tag(-1)
                    ForEach([10, 20, 30, 60], id: \.self) { Text(L10n.t("audio.minutes", $0)).tag($0) }
                }
                Button("audio.stop", role: .destructive) { audio.stop() }
            } label: { Image(systemName: "slider.horizontal.3") }
            .accessibilityLabel(Text("audio.options"))
        }
        .padding(12)
        .background(MihrabPalette.surfaceRaised, in: TileShape(notch: 14))
        .overlay(TileShape(notch: 14).strokeBorder(Pigment.green.fill, lineWidth: 1.5))
    }
}

/// Translation and tafsir for one ayah from downloaded QuranEnc editions (credited on the
/// Sources page), or fetched online until one is downloaded.
struct TafsirSheet: View {
    @Environment(AppModel.self) private var model
    @State private var connectivity = Connectivity.shared
    @Environment(\.dismiss) private var dismiss
    let ayah: Ayah
    @State private var online: TranslatedAyah?
    @State private var onlineFailed = false

    private var onlineKey: String { QuranEncService.defaultKey(for: L10n.languageCode) }
    private var onlineTitle: String {
        QuranEncService.arabicTafsirs.first { $0.key == onlineKey }?.title ?? L10n.t("quran.translation")
    }

    var body: some View {
        NavigationStack {
            List {
                PageSection {
                    Text(ayah.text).font(FontRegistry.quran(scale: 0.9))
                        .accessibilityLabel(Text(arabicSpoken: ayah.spoken.isEmpty ? ayah.text : ayah.spoken))
                        .arabicBlock()
                }
                let installed = model.translations?.installed() ?? []
                if !installed.contains(where: { $0.key == onlineKey }) {
                    // Shown online, so the meaning is there before anything is downloaded.
                    PageSection {
                        if let online {
                            Text(online.translation)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if let f = online.footnotes, !f.isEmpty { Text(f).font(.footnote).foregroundStyle(MihrabPalette.textSecondary) }
                        } else if onlineFailed {
                            Text("quran.tafsirOffline").foregroundStyle(MihrabPalette.textSecondary)
                        } else {
                            ProgressView().accessibilityLabel(Text("common.loading"))
                        }
                        NavigationLink { TranslationsView() } label: { Text("quran.getTranslations") }
                    } header: {
                        Text(verbatim: onlineTitle)
                    }
                }
                ForEach(installed) { info in
                    if let entry = model.translations?.text(key: info.key, surah: ayah.surah, ayah: ayah.number) {
                        PageSection {
                            Text(entry.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .environment(\.layoutDirection, info.isRightToLeft ? .rightToLeft : .leftToRight)
                            if let f = entry.footnotes, !f.isEmpty {
                                Text(f).font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                            }
                        } header: {
                            Text(info.title ?? info.key)
                        }
                    }
                }
            }
            .offlineNotice("offline.tafsir", active: !(model.translations?.isInstalled(onlineKey) ?? false))
            .navigationTitle(Text(verbatim: ayah.reference))
            .navigationBarTitleDisplayMode(.inline)
            .task(id: connectivity.isOnline) {
                // Tried again by itself when the connection comes back.
                guard online == nil, !(model.translations?.isInstalled(onlineKey) ?? false) else { return }
                onlineFailed = false
                do { online = try await QuranEncService().aya(key: onlineKey, sura: ayah.surah, aya: ayah.number) }
                catch { onlineFailed = true }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("common.done") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: "\(ayah.text)\n— \(ayah.reference)") { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel(Text("common.share"))
                }
            }
        }
        .tint(MihrabPalette.emeraldAdaptive)
    }
}


/// One mushaf page, used inside the page-curl pager.
struct MushafPageContent: View {
    let page: Int
    let theme: QuranTheme
    var onSelect: (Ayah) -> Void
    var onVisible: (Ayah) -> Void
    var onTurn: (Int) -> Void

    @Environment(AppModel.self) private var model
    @State private var ayahs: [Ayah] = []
    @State private var translations: [Int: String] = [:]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let first = ayahs.first {
                    HStack {
                        Text(L10n.t("reader.juz", TimeText.arabicDigits(first.juz))).font(.caption2.weight(.semibold))
                        Spacer()
                        Text(model.content.quran?.surahs.first { $0.id == first.surah }?.localizedName ?? "").font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(theme.secondaryInk)
                    .padding(.horizontal, 24).padding(.top, 14)
                }
                ForEach(ayahs) { ayah in
                    if ayah.number == 1, let surah = model.content.quran?.surahs.first(where: { $0.id == ayah.surah }) {
                        IlluminatedSurahHeader(surah: surah, theme: theme)
                        if ayah.surah != 1, ayah.surah != 9 { BasmalaOrnament(theme: theme, scale: model.quranFontScale) }
                    }
                    AyahRow(ayah: ayah, translation: translations[ayah.id],
                            isPlaying: model.audio.current == .init(surah: ayah.surah, ayah: ayah.number), theme: theme)
                        .contentShape(Rectangle())
                        .onTapGesture { onSelect(ayah) }
                        .accessibilityAction(named: Text("quran.ayahActionsShort")) { onSelect(ayah) }
                        .onAppear { onVisible(ayah) }
                }
                // Pages turn with a swipe, and with these buttons for anyone who cannot swipe.
                HStack {
                    turn(to: page - 1, "quran.previousPage", "chevron.backward")
                    Spacer()
                    ZStack {
                        StarPolygon(points: 8, innerRatio: 0.78).stroke(theme.marker, lineWidth: 1)
                        Text(verbatim: TimeText.arabicDigits(page)).font(.system(size: 12, weight: .semibold, design: .serif)).foregroundStyle(theme.marker)
                    }
                    .frame(width: 36, height: 36)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(L10n.t("quran.pageNumber", page)))
                    Spacer()
                    turn(to: page + 1, "quran.nextPage", "chevron.forward")
                }
                .padding(.horizontal, 12).padding(.vertical, 12)
            }
            .padding(.vertical, 8)
        }
        .background(MushafPaper(theme: theme))
        // Loaded with the page itself, so it is never seen empty.
        .onAppear { if ayahs.isEmpty { load() } }
        .onChange(of: page) { _, _ in load() }
        .onChange(of: model.quranTextStyle) { _, _ in load() }
        .onChange(of: model.translationKey) { _, _ in load() }
    }

    @ViewBuilder
    private func turn(to target: Int, _ name: LocalizedStringKey, _ symbol: String) -> some View {
        let exists = target >= 1 && target <= (model.content.quran?.pageCount ?? 604)
        Button { onTurn(target) } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(theme.marker)
                .frame(minWidth: 48, minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
        .opacity(exists ? 1 : 0).disabled(!exists).accessibilityHidden(!exists)
    }

    private func load() {
        guard let store = model.content.quran else { return }
        ayahs = store.ayahs(page: page, style: model.quranTextStyle)
        if let key = model.translationKey, let t = model.translations {
            var out: [Int: String] = [:]
            for s in Set(ayahs.map(\.surah)) {
                let byAyah = t.texts(key: key, surah: s)
                for a in ayahs where a.surah == s { if let v = byAyah[a.number] { out[a.id] = v.text } }
            }
            translations = out
        }
    }
}
