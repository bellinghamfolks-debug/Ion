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
        .navigationTitle("tab.quran")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    NavigationLink { TranslationsView() } label: { Label("quran.translations", systemImage: "globe") }
                    NavigationLink { ReciterDownloadsView() } label: { Label("quran.downloads", systemImage: "arrow.down.circle") }
                    NavigationLink { QuranSettingsView() } label: { Label("quran.settings", systemImage: "textformat.size") }
                    NavigationLink(value: Route.khatma) { Label("khatma.title", systemImage: "flag.checkered") }
                } label: { Image(systemName: "ellipsis.circle") }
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
                            Label {
                                VStack(alignment: .leading) {
                                    Text("quran.continue").font(.headline)
                                    Text(L10n.t("quran.positionDetail", surah.localizedName, last.ayah, last.page))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "bookmark.fill").foregroundStyle(Theme.accent) }
                        }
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
                    }
                case 1:
                    ForEach(store.juzStarts()) { juz in
                        NavigationLink(value: Route.surah(juz.surah, ayah: juz.ayah)) {
                            HStack {
                                Text(L10n.t("quran.juzNumber", juz.id)).font(.headline)
                                Spacer()
                                Text(verbatim: "\(store.surahs.first { $0.id == juz.surah }?.localizedName ?? "") \(juz.ayah)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                case 2:
                    ForEach(1...store.pageCount, id: \.self) { page in
                        NavigationLink(value: Route.page(page)) { Text(L10n.t("quran.pageNumber", page)) }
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
                QuranSearchResults(store: store, query: query)
            }
        }
        .searchable(text: $query, prompt: Text("quran.searchPrompt"))
    }
}

struct SurahRow: View {
    let surah: Surah
    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(surah.id)")
                .font(.footnote.monospacedDigit().bold())
                .frame(width: 34, height: 34)
                .background(Theme.accent.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(surah.localizedName).font(.headline)
                Text(L10n.t("quran.surahDetail", L10n.t(surah.isMeccan ? "quran.meccan" : "quran.medinan"), surah.ayahCount))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(surah.nameArabic).font(FontRegistry.quran(scale: 0.8)).accessibilityHidden(L10n.isArabic)
        }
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
