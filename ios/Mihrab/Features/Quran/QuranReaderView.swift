import SwiftUI
import SwiftData
import PrayerKit

/// Reader for a surah (verse list) or a mushaf page. Each ayah is a separate accessibility
/// element so VoiceOver users can move verse by verse.
struct QuranReaderView: View {
    enum Start: Hashable { case surah(Int, ayah: Int?), page(Int) }

    @Environment(AppModel.self) private var model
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

    init(start: Start) { _start = State(initialValue: start) }

    var body: some View {
        Group {
            if let store = model.content.quran {
                reader(store)
            } else {
                ScrollView { ContentMissingNotice().padding() }
            }
        }
        .navigationTitle(title)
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
            if model.audio.current != nil { AudioMiniPlayer().padding(.horizontal).padding(.bottom, 6) }
        }
        .sheet(item: $tafsirAyah) { ayah in TafsirSheet(ayah: ayah) }
        .sheet(isPresented: $showSettings) { NavigationStack { QuranSettingsView() }.presentationDetents([.medium, .large]) }
        .confirmationDialog(Text(selected.map { L10n.t("quran.ayahActions", $0.reference) } ?? ""),
                            isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                            presenting: selected) { ayah in
            Button("quran.playFromHere") { play(from: ayah) }
            Button("quran.repeatAyah") { play(from: ayah, single: true, repeatEach: 3) }
            Button("quran.addBookmark") { bookmark(ayah) }
            Button("quran.tafsirAndTranslation") { tafsirAyah = ayah }
            Button("common.copy") { UIPasteboard.general.string = shareText(ayah) }
        }
        .preferredColorScheme(model.quranNightMode ? .dark : nil)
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
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if case .surah(let s, _) = start, s != 1, s != 9 { basmala }
                    ForEach(ayahs) { ayah in
                        if case .page = start, ayah.number == 1 {
                            SurahHeader(surah: store.surahs.first { $0.id == ayah.surah })
                            if ayah.surah != 1, ayah.surah != 9 { basmala }
                        }
                        AyahRow(ayah: ayah,
                                translation: translations[ayah.id]?.text,
                                isPlaying: model.audio.current == .init(surah: ayah.surah, ayah: ayah.number))
                            .id(ayah.id)
                            .contentShape(Rectangle())
                            .onTapGesture { selected = ayah }
                            .accessibilityAction(named: Text("quran.ayahActionsShort")) { selected = ayah }
                            .onAppear { markVisible(ayah) }
                        Divider().padding(.horizontal)
                    }
                    pager(store)
                }
                .padding(.vertical)
            }
            .background(model.quranNightMode ? Color.black : Color(.systemBackground))
            .task(id: start) {
                load()
                if case .surah(_, let a?) = start, let target = ayahs.first(where: { $0.number == a }) {
                    try? await Task.sleep(for: .milliseconds(150))
                    proxy.scrollTo(target.id, anchor: .top)
                }
            }
            .onChange(of: model.audio.current) { _, track in
                guard let track, let a = ayahs.first(where: { $0.surah == track.surah && $0.number == track.ayah }) else { return }
                withAnimation { proxy.scrollTo(a.id, anchor: .center) }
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
        .buttonStyle(.bordered)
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
        // Advance an active khatma if the reader went past its current page.
        if let maxPage = pagesSeen.max() {
            let plans = (try? context.fetch(FetchDescriptor<KhatmaPlan>(predicate: #Predicate { $0.completedAt == nil }))) ?? []
            for plan in plans where maxPage >= plan.currentPage && maxPage <= plan.totalPages {
                plan.currentPage = maxPage + 1
                if plan.currentPage > plan.totalPages { plan.completedAt = Date() }
            }
        }
    }

    private func bookmark(_ ayah: Ayah) {
        context.insert(QuranBookmark(surah: ayah.surah, ayah: ayah.number))
        Haptics.success()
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
                Text(verbatim: "\(surah.nameTransliterated) · \(surah.nameTranslated)").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

struct AyahRow: View {
    @Environment(AppModel.self) private var model
    let ayah: Ayah
    let translation: String?
    let isPlaying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "\(ayah.text) \(Self.marker(ayah.number))")
                .font(FontRegistry.quran(scale: model.quranFontScale))
                .lineSpacing(12)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .rightToLeft)
                .textSelection(.enabled)
            if let translation {
                Text(translation)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if ayah.sajda > 0 {
                Label("quran.sajda", systemImage: "arrow.down.to.line").font(.caption).foregroundStyle(Theme.gold)
            }
        }
        .padding()
        .background(isPlaying ? Theme.accent.opacity(0.12) : .clear)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(L10n.t("quran.ayahNumber", ayah.number)). \(ayah.text)" + (translation.map { ". \($0)" } ?? "")))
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
                Text(audio.reciter?.localizedName ?? "").font(.caption).foregroundStyle(.secondary)
                if let e = audio.errorMessage { Text(e).font(.caption).foregroundStyle(.red) }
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
                Picker("audio.sleepTimer", selection: Binding(get: { audio.sleepTimerMinutes ?? 0 }, set: { audio.sleepTimerMinutes = $0 == 0 ? nil : $0 })) {
                    Text("audio.off").tag(0)
                    ForEach([10, 20, 30, 60], id: \.self) { Text(L10n.t("audio.minutes", $0)).tag($0) }
                }
                Button("audio.stop", role: .destructive) { audio.stop() }
            } label: { Image(systemName: "slider.horizontal.3") }
            .accessibilityLabel(Text("audio.options"))
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Translation and tafsir for one ayah from downloaded QuranEnc editions, with the
/// publisher credit QuranEnc's terms require.
struct TafsirSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ayah: Ayah

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(ayah.text).font(FontRegistry.quran(scale: 0.9))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .environment(\.layoutDirection, .rightToLeft)
                }
                let installed = model.translations?.installed() ?? []
                if installed.isEmpty {
                    Section {
                        Text("quran.noTranslations").foregroundStyle(.secondary)
                        NavigationLink { TranslationsView() } label: { Text("quran.getTranslations") }
                    }
                }
                ForEach(installed) { info in
                    if let entry = model.translations?.text(key: info.key, surah: ayah.surah, ayah: ayah.number) {
                        Section {
                            Text(entry.text)
                                .frame(maxWidth: .infinity, alignment: info.isRightToLeft ? .trailing : .leading)
                                .environment(\.layoutDirection, info.isRightToLeft ? .rightToLeft : .leftToRight)
                            if let f = entry.footnotes, !f.isEmpty {
                                Text(f).font(.footnote).foregroundStyle(.secondary)
                            }
                        } header: {
                            Text(info.title ?? info.key)
                        } footer: {
                            Text(L10n.t("quran.quranEncCredit", info.version ?? "-"))
                        }
                    }
                }
            }
            .navigationTitle(Text(verbatim: ayah.reference))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("common.done") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: "\(ayah.text)\n— \(ayah.reference)") { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel(Text("common.share"))
                }
            }
        }
    }
}
