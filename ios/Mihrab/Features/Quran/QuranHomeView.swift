import SwiftUI
import SwiftData
import PrayerKit

struct QuranHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Query(sort: \ReadingHistory.readAt, order: .reverse) private var history: [ReadingHistory]
    @Query(sort: \QuranBookmark.createdAt, order: .reverse) private var bookmarks: [QuranBookmark]
    @State private var segment = 0
    @State private var query = ""

    var body: some View {
        Group {
            switch model.content.state {
            case .idle, .installing:
                LoadingStateView()
            case .missingContent, .failed:
                ScrollView { ContentMissingNotice().padding() }
            case .ready:
                if let store = model.content.quran { list(store) }
            }
        }
        .mihrabScreen(.quran)
        .navigationTitle("tab.quran")
        .trackScreen("quran")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Plain buttons: navigation links inside a menu are not read or activated
                // reliably by VoiceOver.
                Menu {
                    Button { router.push(.translations) } label: { Label("quran.translations", systemImage: "globe") }
                    Button { router.push(.reciterDownloads) } label: { Label("quran.downloads", systemImage: "arrow.down.circle") }
                    Button { router.push(.quranSettings) } label: { Label("quran.settings", systemImage: "textformat.size") }
                    Button { router.push(.khatma) } label: { Label("khatma.title", systemImage: "flag.checkered") }
                    Button { router.push(.hifz) } label: { Label("hifz.title", systemImage: "brain.head.profile") }
                    Button { router.push(.mushafCamera) } label: { Label("scan.title", systemImage: "camera.viewfinder") }
                } label: { GlyphView(.more, size: 22) }
                .accessibilityLabel(Text("common.more"))
            }
        }
    }

    @ViewBuilder
    private func list(_ store: QuranStore) -> some View {
        List {
            if query.isEmpty {
                if let last = history.first, let surah = store.surahs.first(where: { $0.id == last.surah }) {
                    Section {
                        NavigationLink(value: Route.surah(last.surah, ayah: last.ayah)) {
                            ContinueReadingPanel(surah: surah, ayah: last.ayah, page: last.page)
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }
                Section {
                    Picker("quran.browse", selection: $segment) {
                        Text("quran.surahs").tag(0)
                        Text("quran.juz").tag(1)
                        Text("quran.pages").tag(2)
                        Text("quran.bookmarks").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
                switch segment {
                case 0:
                    ForEach(store.surahs) { surah in
                        NavigationLink(value: Route.surah(surah.id, ayah: nil)) { SurahRow(surah: surah) }
                            .mihrabRow()
                    }
                case 1:
                    ForEach(store.juzStarts()) { juz in
                        NavigationLink(value: Route.surah(juz.surah, ayah: juz.ayah)) {
                            HStack(spacing: 12) {
                                AyahRosette(number: juz.id, size: 34, tint: MihrabPalette.emeraldAdaptive, arabicDigits: L10n.isArabic)
                                Text(L10n.t("quran.juzNumber", juz.id)).font(Theme.headline)
                                Spacer()
                                Text(verbatim: "\(store.surahs.first { $0.id == juz.surah }?.localizedName ?? "") \(juz.ayah)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                case 2:
                    ForEach(1...store.pageCount, id: \.self) { page in
                        NavigationLink(value: Route.page(page)) {
                            HStack(spacing: 12) {
                                GlyphView(.quran, size: 18).foregroundStyle(MihrabPalette.emeraldAdaptive)
                                Text(L10n.t("quran.pageNumber", page))
                            }
                        }
                    }
                default:
                    if bookmarks.isEmpty {
                        Text("quran.noBookmarks").foregroundStyle(.secondary)
                    }
                    ForEach(bookmarks) { b in
                        NavigationLink(value: Route.surah(b.surah, ayah: b.ayah)) {
                            VStack(alignment: .leading) {
                                Text(verbatim: "\(store.surahs.first { $0.id == b.surah }?.localizedName ?? "") \(b.surah):\(b.ayah)")
                                if !b.note.isEmpty { Text(b.note).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            } else {
                if model.remote.isEnabled("assistant") {
                    Section {
                        Button { router.push(.meaningSearch(query)) } label: { MihrabRowLabel(title: L10n.t("meaning.searchFor", query), subtitle: L10n.t("meaning.subtitle"), systemImage: "sparkle.magnifyingglass") }
                    }
                }
                QuranSearchResults(store: store, query: query)
            }
        }
        .searchable(text: $query, prompt: Text("quran.searchPrompt"))
    }
}

struct SurahRow: View {
    let surah: Surah
    var body: some View {
        HStack(spacing: 14) {
            AyahRosette(number: surah.id, size: 38, tint: MihrabPalette.emeraldAdaptive, arabicDigits: L10n.isArabic)
            VStack(alignment: .leading, spacing: 3) {
                // In Arabic the name is set once, in calligraphy; in English the Arabic name sits opposite.
                Text(surah.localizedName)
                    .font(L10n.isArabic ? FontRegistry.calligraphy(size: 22) : Theme.headline)
                    .foregroundStyle(L10n.isArabic ? MihrabPalette.emeraldAdaptive : MihrabPalette.textPrimary)
                Text(L10n.t("quran.surahDetail", L10n.t(surah.isMeccan ? "quran.meccan" : "quran.medinan"), surah.ayahCount))
                    .font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }
            Spacer()
            if !L10n.isArabic {
                Text(surah.nameArabic).font(FontRegistry.calligraphy(size: 22)).foregroundStyle(MihrabPalette.emeraldAdaptive)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Where the reader left off, as an illuminated panel: emerald ground, girih, a mihrab arch and the surah in calligraphy.
struct ContinueReadingPanel: View {
    let surah: Surah
    let ayah: Int
    let page: Int

    var body: some View {
        ZStack {
            LinearGradient(colors: [MihrabPalette.emerald, Color(rgb: 0x0A3B30)], startPoint: .topLeading, endPoint: .bottomTrailing)
            GeometricPattern(cell: 34, lineWidth: 0.6, color: MihrabPalette.goldLight, opacity: 0.16)
            HStack(spacing: 16) {
                ZStack {
                    MihrabArch().fill(MihrabPalette.night.opacity(0.35))
                    MihrabArch().stroke(MihrabPalette.goldLeaf, lineWidth: 1.6)
                    GlyphView(.quran, size: 30).foregroundStyle(MihrabPalette.goldLight).offset(y: 8)
                }
                .frame(width: 64, height: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text("quran.continue").font(.caption.weight(.semibold)).textCase(.uppercase).latinTracking(1.1)
                        .foregroundStyle(MihrabPalette.goldLight)
                    Text(surah.nameArabic).font(FontRegistry.calligraphy(size: 30)).foregroundStyle(MihrabPalette.ivory)
                    Text(L10n.t("quran.positionDetail", surah.localizedName, ayah, page))
                        .font(.caption).foregroundStyle(MihrabPalette.ivory.opacity(0.8))
                }
                Spacer()
            }
            .padding(16)
        }
        .frame(height: 128)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.6), lineWidth: 0.8))
        .accessibilityElement(children: .combine)
    }
}

struct QuranSearchResults: View {
    let store: QuranStore
    let query: String
    @State private var results: [SearchHit] = []

    var body: some View {
        Group {
            if results.isEmpty {
                Text("quran.noResults").foregroundStyle(.secondary)
            } else {
                Section(L10n.t("quran.resultsCount", results.count)) {
                    ForEach(results) { hit in
                        NavigationLink(value: Route.surah(hit.ayah.surah, ayah: hit.ayah.number)) {
                            VStack(alignment: .trailing, spacing: 6) {
                                Text(hit.ayah.text).font(FontRegistry.quran(scale: 0.75)).multilineTextAlignment(.trailing)
                                    .accessibilityLabel(Text(verbatim: hit.ayah.spoken.isEmpty ? hit.ayah.text : hit.ayah.spoken))
                                    .environment(\.layoutDirection, .rightToLeft)
                                Text(verbatim: "\(hit.surahName) \(hit.ayah.reference)").font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            results = store.search(query)
        }
    }
}
