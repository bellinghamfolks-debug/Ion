import SwiftUI
import SwiftData
import PrayerKit

/// Worship centre: the misbaha first, then adhkar by time of day, duas, tools and private trackers.
struct WorshipView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                MisbahaHeroCard()

                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(key: "worship.adhkar", systemImage: "hands.sparkles")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(model.repository.adhkar.categories) { c in
                            Button { router.push(.adhkar(c.id)) } label: { AdhkarTile(category: c) }
                                .buttonStyle(TileButtonStyle())
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(key: "worship.duas", systemImage: "hand.raised")
                    VStack(spacing: 0) {
                        ForEach(Array(model.repository.duas.categories.enumerated()), id: \.element.id) { i, c in
                            Button { router.push(.duas(c.id)) } label: {
                                HStack {
                                    MihrabRowLabel(title: L10n.t(c.titleKey), systemImage: c.symbol, tint: MihrabPalette.turquoise)
                                    Spacer()
                                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                        .flipsForRightToLeftLayoutDirection(true)
                                }
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if i < model.repository.duas.categories.count - 1 { Divider().padding(.leading, 64) }
                        }
                    }
                    .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(key: "worship.tools", systemImage: "slider.horizontal.3")
                    HStack(spacing: 12) {
                        tool("khatma.title", symbol: "flag.checkered", route: .khatma)
                        tool("zakat.title", symbol: "banknote", route: .zakat)
                        if model.worshipTrackingEnabled {
                            tool("trackers.title", symbol: "checklist", route: .trackers)
                            tool("stats.title", symbol: "chart.bar", route: .stats)
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("trackers.enable", isOn: Binding(get: { model.worshipTrackingEnabled }, set: { model.worshipTrackingEnabled = $0 }))
                        Text("worship.trackingPrivacy").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
            }
            .padding()
        }
        .mihrabScreen(.worship)
        .navigationTitle("tab.worship")
        .trackScreen("worship")
    }

    private func tool(_ key: LocalizedStringKey, symbol: String, route: Route) -> some View {
        Button { Haptics.tap(); router.push(route) } label: {
            VStack(spacing: 8) {
                Medallion(systemName: symbol, tint: MihrabPalette.turquoise, size: 40)
                Text(key).font(.caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                    .foregroundStyle(MihrabPalette.textPrimary)
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(TileButtonStyle())
    }
}

/// The misbaha's door: a dark card with beads on their string, today's count and the current dhikr.
struct MisbahaHeroCard: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @AppStorage("misbaha.material") private var material: BeadMaterial = .amber
    @State private var drift: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let store = TasbeehStore.shared
        let preset = store.preset(store.selectedID) ?? DhikrPreset.all[0]
        Button { router.push(.tasbeeh) } label: {
            ZStack(alignment: .bottom) {
                SanctuaryBackground()
                MisbahaString(offset: drift, material: material)
                    .frame(height: 120)
                    .offset(y: 18)
                VStack(spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("tasbeeh.title").font(.caption.weight(.semibold)).textCase(.uppercase).latinTracking(1.2)
                                .foregroundStyle(MihrabPalette.goldLight)
                            Text(preset.arabic).font(FontRegistry.calligraphy(size: 26)).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        Spacer()
                        // One text so the count and its caption scale together with Dynamic Type.
                        (Text(verbatim: TimeText.number(store.today(), settings: model.settings)).font(Theme.display(30)).monospacedDigit()
                         + Text(verbatim: "\n")
                         + Text("misbaha.today").font(.caption2).foregroundColor(MihrabPalette.ivory.opacity(0.7)))
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    HStack {
                        Text("misbaha.start").font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.forward").font(.caption.weight(.bold)).flipsForRightToLeftLayoutDirection(true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(MihrabPalette.goldLeaf, in: Capsule())
                    .foregroundStyle(MihrabPalette.ink)
                    .padding(.bottom, 4)
                }
                .padding(18)
                .foregroundStyle(MihrabPalette.ivory)
            }
            .frame(minHeight: 240) // grows with larger text
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.5), lineWidth: 0.8))
            .shadow(color: MihrabPalette.night.opacity(0.35), radius: 16, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("tasbeeh.title"))
        .accessibilityValue(Text(L10n.t("misbaha.heroValue", preset.arabic, store.today())))
        .accessibilityAddTraits(.isButton)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { drift = 1.5 }
        }
    }
}

/// An adhkar category as a tile; morning and evening show their sky.
struct AdhkarTile: View {
    let category: DhikrCategory

    var body: some View {
        let prayer: Prayer? = category.id == "morning" ? .sunrise : category.id == "evening" ? .maghrib : category.id == "sleep" ? .isha : nil
        VStack(alignment: .leading, spacing: 8) {
            if let prayer {
                SkyCanvas(sky: SkyModel.representative(prayer), showsSkyline: true)
                    .frame(height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Medallion(systemName: category.symbol, tint: MihrabPalette.turquoise, size: 40)
                    .frame(height: 58)
            }
            Text(L10n.t(category.titleKey)).font(.subheadline.weight(.semibold)).foregroundStyle(MihrabPalette.textPrimary)
                .lineLimit(2).minimumScaleFactor(0.85)
            Text(L10n.t("worship.itemsCount", category.items.count)).font(.caption2).foregroundStyle(MihrabPalette.textSecondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A category of adhkar or duas with per-item counters that remember today's progress.
struct DhikrListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    let categoryID: String
    @State private var counts: [String: Int] = [:]

    var body: some View {
        let category = model.repository.category(categoryID)
        List {
            if let category {
                let done = category.items.filter { (counts[$0.id] ?? 0) >= $0.repeatCount }.count
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.t("adhkar.progress", done, category.items.count)).font(.subheadline.weight(.medium))
                        GoldProgressBar(value: Double(done) / Double(max(1, category.items.count)))
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(Color.clear)
                }
                ForEach(category.items) { item in
                    DhikrCard(item: item, count: counts[item.id] ?? 0) { increment(item) } reset: {
                        counts[item.id] = 0
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            } else {
                MessageStateView(systemImage: "exclamationmark.triangle", title: "common.notFound", message: "common.notFoundBody")
            }
        }
        .listStyle(.plain)
        .mihrabScreen(.worship)
        .navigationTitle(category.map { L10n.t($0.titleKey) } ?? "")
        .onAppear(perform: loadCounts)
    }

    private var tracker: PrayerTracker { PrayerTracker(context: context, zone: model.timeZone) }

    private func loadCounts() {
        guard let category = model.repository.category(categoryID) else { return }
        let key = DayKey.key(Date(), zone: model.timeZone)
        for item in category.items { counts[item.id] = tracker.dhikrCount(dayKey: key, id: item.id) }
    }

    private func increment(_ item: DhikrItem) {
        let current = counts[item.id] ?? 0
        guard current < item.repeatCount else { return }
        counts[item.id] = current + 1
        if model.worshipTrackingEnabled { tracker.addDhikr(id: item.id, count: 1) }
        if current + 1 == item.repeatCount { MisbahaFeedback.shared.done() } else { MisbahaFeedback.shared.tick() }
    }
}

struct DhikrCard: View {
    @Environment(AppModel.self) private var model
    let item: DhikrItem
    let count: Int
    let tap: () -> Void
    let reset: () -> Void

    var body: some View {
        let finished = count >= item.repeatCount
        VStack(alignment: .leading, spacing: 10) {
            if let note = item.localizedNote {
                // When to say it, how often, or how: read first, apart from the words of the dhikr.
                Text(verbatim: note)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(MihrabPalette.turquoise)
                    .multilineTextAlignment(L10n.isArabic ? .trailing : .leading)
                    .frame(maxWidth: .infinity, alignment: L10n.isArabic ? .trailing : .leading)
            }
            Text(arabicText)
                .accessibilityLabel(Text(verbatim: spokenText))
                .font(item.type == .quran ? FontRegistry.quran(scale: 0.85) : .title3)
                .lineSpacing(8)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .rightToLeft)
            if !L10n.isArabic, let m = item.meaningEn { Text(m).font(.subheadline).foregroundStyle(.secondary) }
            HStack {
                Text(item.source).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(action: tap) {
                    HStack(spacing: 8) {
                        if finished { GlyphView(.trackers, size: 16) }
                        Text(verbatim: "\(TimeText.number(count, settings: model.settings)) / \(TimeText.number(item.repeatCount, settings: model.settings))")
                            .font(.headline.monospacedDigit())
                            .contentTransition(.numericText(value: Double(count)))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .foregroundStyle(finished ? MihrabPalette.ink : MihrabPalette.turquoise)
                    .background {
                        Capsule().fill(finished ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.turquoise.opacity(0.12)))
                    }
                    .overlay(Capsule().strokeBorder(finished ? MihrabPalette.goldLight : MihrabPalette.turquoise.opacity(0.4), lineWidth: 0.8))
                    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: finished)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.t("adhkar.counterA11y", count, item.repeatCount)))
                .accessibilityHint(Text("adhkar.counterHint"))
            }
        }
        .padding()
        .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
            .strokeBorder(finished ? MihrabPalette.gold.opacity(0.7) : MihrabPalette.hairline, lineWidth: finished ? 1.2 : 0.75))
        .overlay(alignment: .topLeading) {
            RubElHizb().stroke(MihrabPalette.gold.opacity(0.3), lineWidth: 0.8).frame(width: 16, height: 16).padding(10).accessibilityHidden(true)
        }
        .opacity(finished ? 0.72 : 1)
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .contextMenu {
            Button("common.reset", action: reset)
            Button("common.copy") { UIPasteboard.general.string = arabicText }
        }
        .accessibilityElement(children: .contain)
    }

    private func verses(_ ref: QuranRef) -> [Ayah]? {
        guard let store = model.content.quran else { return nil }
        let found = (ref.from...ref.to).compactMap { store.ayah(surah: ref.surah, number: $0, style: model.quranTextStyle) }
        return found.count == ref.to - ref.from + 1 ? found : nil
    }

    /// A dhikr made of said words and verses: the verses come from the verified Quran database.
    private func composed(_ parts: [DhikrPart], spoken: Bool) -> String {
        parts.map { part in
            if let ref = part.quran {
                guard let found = verses(ref) else { return L10n.t("adhkar.quranUnavailable", ref.surah, ref.from) }
                return spoken ? found.map(\.spoken).joined(separator: " ")
                              : "﴿" + found.map { "\($0.text) \(AyahRow.marker($0.number))" }.joined(separator: " ") + "﴾"
            }
            return part.text ?? ""
        }.joined(separator: " ")
    }

    /// Quranic adhkar are read from the verified Quran database, never retyped.
    private var arabicText: String {
        if let parts = item.parts, !parts.isEmpty { return composed(parts, spoken: false) }
        if item.type == .quran, let ref = item.quran, let store = model.content.quran {
            let verses = (ref.from...ref.to).compactMap { store.ayah(surah: ref.surah, number: $0, style: model.quranTextStyle) }
            if verses.count == ref.to - ref.from + 1 {
                return verses.map { "\($0.text) \(AyahRow.marker($0.number))" }.joined(separator: " ")
            }
            return L10n.t("adhkar.quranUnavailable", ref.surah, ref.from)
        }
        return item.text ?? ""
    }

    /// For VoiceOver: Quranic adhkar from the imla'i text (see `Ayah.spoken`).
    private var spokenText: String {
        if let parts = item.parts, !parts.isEmpty { return composed(parts, spoken: true) }
        if item.type == .quran, let ref = item.quran, let store = model.content.quran {
            let verses = (ref.from...ref.to).compactMap { store.ayah(surah: ref.surah, number: $0, style: model.quranTextStyle) }
            if verses.count == ref.to - ref.from + 1 { return verses.map(\.spoken).joined(separator: " ") }
        }
        return arabicText
    }
}
