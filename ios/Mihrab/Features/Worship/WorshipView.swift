import SwiftUI
import SwiftData
import PrayerKit

/// Worship centre: the misbaha first, then adhkar by time of day, duas, tools and private trackers.
struct WorshipView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 26) {
                    MisbahaHeroCard()
                    SectionTitle(key: "worship.adhkar")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 150), spacing: 16)], spacing: 22) {
                        ForEach(model.repository.adhkar.categories) { c in
                            Button { router.push(.adhkar(c.id)) } label: { AdhkarTile(category: c) }.buttonStyle(PressedTileStyle())
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 24)

                StarCourse(ground: Pigment.turquoise.fill, stars: .white)
                TileWall(tiles: tools) { router.push($0) }
                StarCourse(ground: Pigment.turquoise.fill, stars: .white)

                SectionTitle(key: "worship.duas").padding(.horizontal, 16).padding(.top, 28).padding(.bottom, 14)
                VStack(spacing: 0) {
                    ForEach(model.repository.duas.categories) { c in
                        Button { router.push(.duas(c.id)) } label: {
                            HStack(spacing: 12) {
                                MihrabRowLabel(title: L10n.t(c.titleKey), systemImage: c.symbol)
                                Spacer(minLength: 0)
                                Text(TimeText.number(c.items.count, settings: model.settings)).font(.subheadline.monospacedDigit()).foregroundStyle(MihrabPalette.textSecondary)
                                Image(systemName: "chevron.forward").font(.footnote.weight(.bold)).foregroundStyle(MihrabPalette.textSecondary)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 7)
                            .background(MihrabPalette.surface)
                            .overlay(alignment: .bottom) { Rectangle().fill(MihrabPalette.hairline).frame(height: 1).padding(.leading, 68) }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressedTileStyle())
                        .accessibilityElement(children: .combine)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("trackers.enable", isOn: Binding(get: { model.worshipTrackingEnabled }, set: { model.worshipTrackingEnabled = $0 }))
                    Text("worship.trackingPrivacy").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                }
                .padding(.horizontal, 16).padding(.vertical, 24)
            }
        }
        .mihrabScreen(.worship)
        .navigationTitle("tab.worship")
        .trackScreen("worship")
    }

    private var tools: [WallTile] {
        var out = [WallTile(id: "khatma", title: L10n.t("khatma.title"), symbol: "flag.checkered", route: .khatma)]
        if model.worshipTrackingEnabled {
            out += [WallTile(id: "trackers", title: L10n.t("trackers.title"), symbol: "checklist", route: .trackers),
                    WallTile(id: "stats", title: L10n.t("stats.title"), symbol: "chart.bar", route: .stats)]
        }
        return out + [WallTile(id: "groups", title: L10n.t("groups.short"), symbol: "person.3", route: .groups),
                      WallTile(id: "hadith", title: L10n.t("hadithCheck.title"), symbol: "checkmark.seal", route: .hadithCheck),
                      WallTile(id: "kids", title: L10n.t("kids.title"), symbol: "star", route: .kids)]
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
                    .background(MihrabPalette.goldLeaf, in: LintelShape())
                    .foregroundStyle(MihrabPalette.ink)
                    .padding(.bottom, 4)
                }
                .padding(18)
                .foregroundStyle(MihrabPalette.ivory)
            }
            .frame(minHeight: 240) // grows with larger text
            .clipShape(TileShape(notch: 18))
            .overlay(TileShape(notch: 18).inset(by: 6).stroke(MihrabPalette.gold.opacity(0.8), lineWidth: 1.2))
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
/// A set of adhkar as a niche in the wall, open on the sky of its hour.
struct AdhkarTile: View {
    let category: DhikrCategory

    private var hour: Prayer {
        switch category.id {
        case "morning": return .sunrise
        case "evening": return .maghrib
        case "sleep": return .isha
        case "waking": return .fajr
        default: return .dhuhr
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SkyCanvas(sky: SkyModel.representative(hour), showsSkyline: true)
                .frame(height: 132)
                .clipShape(MihrabArch(crown: 0.42))
                .overlay(MihrabArch(crown: 0.42).stroke(MihrabPalette.gold, lineWidth: 2))
                .padding(8)
                .background { TileShape(notch: 12).fill(Pigment.turquoise.fill) }
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t(category.titleKey)).font(Theme.headline).foregroundStyle(MihrabPalette.textPrimary).multilineTextAlignment(.leading)
                Text(L10n.t("worship.itemsCount", category.items.count)).font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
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
                PageSection {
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
            if !L10n.isArabic, let m = item.meaningEn { Text(m).font(.subheadline).foregroundStyle(MihrabPalette.textSecondary) }
            HStack {
                Text(item.source).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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
                        LintelShape().fill(finished ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.turquoise.opacity(0.12)))
                    }
                    .overlay(LintelShape().strokeBorder(finished ? MihrabPalette.goldLight : MihrabPalette.turquoise.opacity(0.4), lineWidth: 0.8))
                    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: finished)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.t("adhkar.counterA11y", count, item.repeatCount)))
                .accessibilityHint(Text("adhkar.counterHint"))
            }
        }
        .padding()
        .background(MihrabPalette.surface, in: TileShape(notch: 14))
        .overlay(TileShape(notch: 14)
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

    private var arabicText: String { model.arabicText(of: item) }
    private var spokenText: String { model.spokenText(of: item) }
}

/// The words of a dhikr. Quranic verses come from the verified Quran database, never retyped.
extension AppModel {
    func verses(_ ref: QuranRef) -> [Ayah]? {
        guard let store = content.quran else { return nil }
        let found = (ref.from...ref.to).compactMap { store.ayah(surah: ref.surah, number: $0, style: quranTextStyle) }
        return found.count == ref.to - ref.from + 1 ? found : nil
    }

    func arabicText(of item: DhikrItem) -> String { words(of: item, spoken: false) }

    /// For VoiceOver: verses from the imla'i text (see `Ayah.spoken`).
    func spokenText(of item: DhikrItem) -> String { words(of: item, spoken: true) }

    func text(of ref: QuranRef, spoken: Bool) -> String? {
        verses(ref).map { found in
            spoken ? found.map(\.spoken).joined(separator: " ")
                   : found.map { "\($0.text) \(AyahRow.marker($0.number))" }.joined(separator: " ")
        }
    }

    private func words(of item: DhikrItem, spoken: Bool) -> String {
        if let parts = item.parts, !parts.isEmpty {
            return parts.map { part in
                guard let ref = part.quran else { return part.text ?? "" }
                guard let verses = text(of: ref, spoken: spoken) else { return L10n.t("adhkar.quranUnavailable", ref.surah, ref.from) }
                return spoken ? verses : "﴿" + verses + "﴾"
            }.joined(separator: " ")
        }
        if item.type == .quran, let ref = item.quran {
            return text(of: ref, spoken: spoken) ?? L10n.t("adhkar.quranUnavailable", ref.surah, ref.from)
        }
        return item.text ?? ""
    }
}
