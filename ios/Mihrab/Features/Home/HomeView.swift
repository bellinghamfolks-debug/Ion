import SwiftUI
import SwiftData
import PrayerKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let moment = model.moment {
                    NextPrayerHero(moment: moment)
                    PrayerStrip(moment: moment)
                        .padding(.horizontal)
                        .offset(y: -44)
                        .padding(.bottom, -44)
                } else {
                    StaticSkyHeader()
                }
                VStack(spacing: Theme.spacing) {
                    if model.remote.needsUpdate { UpdateBanner() }
                    if let a = model.remote.announcements.first { AnnouncementBanner(announcement: a) }
                    if model.settings.location == nil {
                        Card {
                            MessageStateView(systemImage: "location.slash", title: "home.noLocation.title",
                                             message: "home.noLocation.body", actionTitle: "home.noLocation.action") {
                                router.push(.settings)
                            }
                        }
                    } else if let moment = model.moment {
                        if moment.hijri.isRamadan { RamadanDashboardCard(moment: moment) }
                        TravelHomeCard()
                        QuickAccessGrid()
                        KhatmaTodayCard()
                        WorshipProgressCard()
                        AdhkarReminderCard(moment: moment)
                        DailyAyahCard()
                        DailyHadithCard()
                        InsightsCard()
                        UpcomingOccasionCard()
                        TodayScheduleCard(moment: moment)
                    } else if model.polarNotice {
                        Card {
                            MessageStateView(systemImage: "sun.max.trianglebadge.exclamationmark", title: "home.polar.title",
                                             message: "home.polar.body", actionTitle: "home.polar.action") {
                                router.push(.prayerSettings)
                            }
                        }
                    }
                }
                .padding()
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(OrnateBackground(section: .home))
        .navigationTitle("tab.home")
        .trackScreen("home")
        .toolbarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) { Text("") }
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.push(.settings) } label: { GlyphView(.settings, size: 22) }
                    .foregroundStyle(model.currentSky.foreground)
                    .accessibilityLabel(Text("settings.title"))
            }
        }
    }
}

/// The sky with the skyline when there is no location yet (still, representative of the hour).
struct StaticSkyHeader: View {
    var body: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let prayer: Prayer = hour < 5 ? .isha : hour < 7 ? .fajr : hour < 12 ? .sunrise : hour < 15 ? .dhuhr : hour < 18 ? .asr : hour < 20 ? .maghrib : .isha
        SkyEnvironmentView(sky: SkyModel.representative(prayer))
            .frame(height: 300)
            .overlay(alignment: .bottom) {
                Text("app.name").font(FontRegistry.calligraphy(size: 44)).foregroundStyle(.white).padding(.bottom, 70)
                    .accessibilityAddTraits(.isHeader)
            }
    }
}

/// The prayer environment: the live sky over a mosque skyline, with the next prayer and its countdown.
struct NextPrayerHero: View {
    let moment: PrayerMoment
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let sky = model.currentSky
        let fg = sky.foreground
        VStack(spacing: 6) {
            AdaptiveStack(alignment: .top) {
                HStack(spacing: 6) {
                    GlyphView(.location, size: 15)
                    Text(model.settings.location?.name ?? "").font(.subheadline.weight(.medium))
                }
                Spacer()
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                    Text(TimeText.hijri(moment.hijri, settings: model.settings)).font(.subheadline.weight(.semibold))
                    Text(TimeText.gregorianDate(model.now, zone: moment.timeZone, settings: model.settings, style: .medium))
                        .font(.caption).opacity(0.85)
                }
            }
            .accessibilityElement(children: .combine)
            .padding(.top, 108) // clear of the status bar and the floating settings button

            Spacer(minLength: 8)

            VStack(spacing: 4) {
                Text(moment.current.map { L10n.t("home.currentPrayer", $0.localizedName) } ?? " ")
                    .font(.footnote.weight(.medium)).textCase(.uppercase).latinTracking(1.2).opacity(0.85)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text(L10n.t("home.nextPrayer", moment.next.localizedName))
                    .font(FontRegistry.calligraphy(size: 34, relativeTo: .largeTitle))
                    .multilineTextAlignment(.center)
                    // The Quran font's tall letters reach past the line box; give them room.
                    .padding(.vertical, 10)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                CountdownText(target: moment.nextTime)
                HStack(spacing: 8) {
                    GlyphView(moment.next.glyph, size: 18)
                    Text(TimeText.time(moment.nextTime, zone: moment.timeZone, settings: model.settings))
                        .font(.headline.monospacedDigit())
                }
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(.ultraThinMaterial.opacity(0.7), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.6))
            }
            .accessibilityElement(children: .combine)

            // The sky itself shows the sun's place; the bar shows the time between the two prayers.
            GoldProgressBar(value: moment.progress(at: model.now), height: 4, tint: MihrabPalette.goldLight)
                .padding(.horizontal, 60)
                .accessibilityLabel(Text("home.periodProgress"))

            if model.spokenCountdown || UIAccessibility.isVoiceOverRunning {
                Button {
                    SpeechService.shared.say(L10n.t("home.spoken", moment.next.localizedName,
                                                    TimeText.spokenDuration(moment.nextTime.timeIntervalSince(model.now))))
                } label: {
                    Label("home.speakCountdown", systemImage: "speaker.wave.2")
                }
                .buttonStyle(PillButtonStyle())
                Button {
                    SpeechService.shared.say(DaySummary.text(settings: model.settings, now: model.now, context: context, tracking: model.worshipTrackingEnabled))
                } label: { Label("day.title", systemImage: "text.bubble") }
                .buttonStyle(PillButtonStyle())
            }
            Spacer(minLength: 64)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 500)
        .background {
            GeometryReader { geo in
                let pull = max(0, geo.frame(in: .scrollView).minY)
                ZStack(alignment: .top) {
                    SkyEnvironmentView(sky: sky)
                        .frame(height: geo.size.height + pull)
                        .offset(y: -pull)
                    // A soft scrim keeps the text legible on bright skies without hiding them.
                    LinearGradient(colors: [.black.opacity(sky.prefersLightContent ? 0.28 : 0.0), .clear],
                                   startPoint: .top, endPoint: .center)
                        .frame(height: geo.size.height * 0.6)
                        .offset(y: -pull)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.2), value: moment.next)
    }
}

/// Today's six times as medallions in a raised strip; the next prayer is set in gold.
struct PrayerStrip: View {
    let moment: PrayerMoment
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isNext: (Prayer) -> Bool = { $0 == moment.next && moment.nextTime == moment.today.time(for: $0) }
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    ForEach(Prayer.allCases) { prayer in
                        HStack {
                            GlyphView(prayer.glyph, size: 22)
                            Text(prayer.localizedName).font(.headline)
                            Spacer()
                            Text(TimeText.time(moment.today.time(for: prayer), zone: moment.timeZone, settings: model.settings)).monospacedDigit()
                        }
                        .foregroundStyle(isNext(prayer) ? Theme.accent : MihrabPalette.textPrimary)
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(Prayer.allCases) { prayer in
                        let next = isNext(prayer)
                        VStack(spacing: 6) {
                            GlyphView(prayer.glyph, size: 22, weight: next ? 1.25 : 1)
                            Text(prayer.localizedName).font(.caption2.weight(next ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.7)
                            Text(TimeText.time(moment.today.time(for: prayer), zone: moment.timeZone, settings: model.settings))
                                .font(.caption.monospacedDigit().weight(next ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(next ? MihrabPalette.ink : MihrabPalette.textPrimary)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background {
                            if next {
                                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MihrabPalette.goldLeaf)
                                    .shadow(color: MihrabPalette.gold.opacity(0.5), radius: 6, y: 2)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(next ? .isSelected : [])
                    }
                }
            }
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .fill(MihrabPalette.surfaceRaised)
                .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        }
        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
    }
}

struct TodayScheduleCard: View {
    let moment: PrayerMoment
    @Environment(AppModel.self) private var model

    var body: some View {
        if (model.settings.showImsak && moment.hijri.isRamadan) || model.settings.showMidnightAndLastThird || moment.today.usedHighLatitudeEstimate {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(key: "home.todaySchedule", systemImage: "clock")
                    if model.settings.showImsak && moment.hijri.isRamadan {
                        row(name: L10n.t("prayer.imsak"), time: moment.today.imsak, glyph: .imsak)
                    }
                    if model.settings.showMidnightAndLastThird {
                        row(name: L10n.t("prayer.midnight"), time: moment.today.midnight, glyph: .midnight)
                        row(name: L10n.t("prayer.lastThird"), time: moment.today.lastThird, glyph: .lastThird)
                    }
                    if moment.today.usedHighLatitudeEstimate {
                        Label("home.highLatitudeNote", systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func row(name: String, time: Date, glyph: MihrabGlyph) -> some View {
        AdaptiveStack {
            GlyphView(glyph, size: 20).foregroundStyle(Theme.accent)
            Text(name)
            Spacer()
            Text(TimeText.time(time, zone: moment.timeZone, settings: model.settings)).monospacedDigit()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct RamadanDashboardCard: View {
    let moment: PrayerMoment
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    var body: some View {
        let fastingNow = model.now >= moment.today.fajr && model.now < moment.today.maghrib
        Card {
            VStack(alignment: .leading, spacing: 12) {
                AdaptiveStack {
                    SectionTitle(key: "ramadan.title", systemImage: "moon.stars")
                    Spacer()
                    Text(L10n.t("ramadan.day", moment.hijri.day)).font(.subheadline.weight(.semibold))
                }
                AdaptiveStack(spacing: 16) {
                    VStack(alignment: .leading) {
                        Text(fastingNow ? "ramadan.untilIftar" : "ramadan.untilSuhoorEnds").font(.caption).foregroundStyle(.secondary)
                        CountdownText(target: fastingNow ? moment.today.maghrib : (model.now < moment.today.fajr ? moment.today.fajr : moment.tomorrow.fajr),
                                      font: .title2.monospacedDigit().bold())
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.t("ramadan.iftarAt", TimeText.time(moment.today.maghrib, zone: moment.timeZone, settings: model.settings)))
                        Text(L10n.t("ramadan.imsakAt", TimeText.time(moment.tomorrow.imsak, zone: moment.timeZone, settings: model.settings)))
                    }
                    .font(.footnote)
                }
                if IslamicOccasions.isOddNightOfLastTen(hijri: model.settings.hijriCalendar.hijriDate(for: model.today.adding(days: 1))) {
                    Label("ramadan.oddNightTonight", systemImage: "sparkles").font(.callout).foregroundStyle(Theme.gold)
                }
                Button("ramadan.open") { router.push(.ramadan) }.buttonStyle(PillButtonStyle())
            }
        }
    }
}

struct WorshipProgressCard: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Query private var allLogs: [PrayerLog]

    var body: some View {
        if model.worshipTrackingEnabled {
            let tracker = PrayerTracker(context: context, zone: model.timeZone)
            let key = DayKey.key(model.now, zone: model.timeZone)
            let prayed = allLogs.filter { $0.dayKey == key && $0.status.counts }.count
            let pages = tracker.quranPages(dayKey: key)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(key: "home.todayProgress", systemImage: "chart.bar")
                    AdaptiveStack(spacing: 20) {
                        ring(value: Double(prayed) / 5, label: L10n.t("home.prayersCount", prayed, 5))
                        ring(value: Double(pages) / Double(max(1, model.dailyQuranGoalPages)),
                             label: L10n.t("home.pagesCount", pages, model.dailyQuranGoalPages))
                        Spacer()
                        Button("home.logPrayers") { router.push(.trackers) }.buttonStyle(PillButtonStyle())
                    }
                }
            }
        }
    }

    private func ring(value: Double, label: String) -> some View {
        VStack(spacing: 6) {
            ProgressRing(progress: value).frame(width: 52, height: 52)
            Text(label).font(.caption).multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
    }
}

struct AdhkarReminderCard: View {
    let moment: PrayerMoment
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    var body: some View {
        let isMorning = model.now >= moment.today.fajr && model.now < moment.today.asr
        Card {
            AdaptiveStack {
                Medallion(systemName: isMorning ? "sunrise" : "sunset", tint: MihrabPalette.goldAdaptive, size: 46)
                VStack(alignment: .leading) {
                    Text(isMorning ? "adhkar.morning" : "adhkar.evening").font(.headline)
                    Text("home.adhkarHint").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("common.open") { router.push(.adhkar(isMorning ? "morning" : "evening")) }
                    .buttonStyle(PillButtonStyle())
            }
        }
    }
}

struct DailyAyahCard: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    var body: some View {
        let dayIndex = Int(model.today.startDate(in: TimeZone(identifier: "UTC")!).timeIntervalSince1970 / 86_400)
        let ref = model.repository.dailyAyahRef(dayIndex: dayIndex)
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(key: "home.dailyAyah", systemImage: "book")
                if let store = model.content.quran, let ayah = store.ayah(surah: ref.surah, number: ref.ayah, style: model.quranTextStyle) {
                    Text(ayah.text)
                        .accessibilityLabel(Text(verbatim: ayah.spoken.isEmpty ? ayah.text : ayah.spoken))
                        .font(FontRegistry.quran(scale: 0.9))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .environment(\.layoutDirection, .rightToLeft)
                        .lineSpacing(8)
                        .textSelection(.enabled)
                    if let key = model.translationKey, let t = model.translations?.text(key: key, surah: ref.surah, ayah: ref.ayah) {
                        Text(t.text).font(.callout).foregroundStyle(.secondary)
                    }
                    HStack {
                        Text(verbatim: "\(store.surahs.first { $0.id == ref.surah }?.localizedName ?? "") \(ref.surah):\(ref.ayah)")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        ShareLink(item: "\(ayah.text)\n— \(ref.surah):\(ref.ayah)") {
                            Image(systemName: "square.and.arrow.up").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text("common.share"))
                        Button { router.push(.surah(ref.surah, ayah: ref.ayah)) } label: {
                            Image(systemName: "arrow.up.forward.app").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text("home.openInReader"))
                    }
                    .onAppear {
                        SharedStore.shared.set(ayah.text, for: SharedKeys.dailyAyahText)
                        SharedStore.shared.set("\(ref.surah):\(ref.ayah)", for: SharedKeys.dailyAyahRef)
                    }
                } else {
                    ContentMissingNotice()
                }
            }
        }
    }
}

struct DailyHadithCard: View {
    @Environment(AppModel.self) private var model
    @State private var expanded = false
    @State private var service = DailyHadithService.shared

    private struct Shown { let text: String; let grade: String; let attribution: String; let explanation: String; let hints: [String] }

    /// Today's hadith from the server in the app's language; the bundled ones offline.
    private var shown: Shown? {
        if let h = service.today {
            return Shown(text: h.text, grade: h.grade, attribution: h.attribution, explanation: h.explanation, hints: h.hints ?? [])
        }
        let lang = L10n.isArabic ? "ar" : "en"
        guard let store = model.content.quran else { return nil }
        let ids = store.hadithIDs(language: lang)
        guard !ids.isEmpty else { return nil }
        let dayIndex = Int(model.today.startDate(in: TimeZone(identifier: "UTC")!).timeIntervalSince1970 / 86_400)
        let id = ids[((dayIndex % ids.count) + ids.count) % ids.count]
        guard let h = store.hadith(id: id, language: lang) else { return nil }
        return Shown(text: h.text, grade: h.grade, attribution: h.attribution, explanation: h.explanation, hints: [])
    }

    var body: some View {
        if let h = shown {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(key: "home.dailyHadith", systemImage: "text.quote")
                    Text(h.text).font(.body).lineSpacing(6).textSelection(.enabled)
                    if !h.grade.isEmpty || !h.attribution.isEmpty {
                        Text([h.grade, h.attribution].filter { !$0.isEmpty }.joined(separator: " — "))
                            .font(.caption.weight(.semibold))
                    }
                    if expanded {
                        if !h.explanation.isEmpty {
                            Text(h.explanation).font(.callout).foregroundStyle(.secondary)
                        }
                        ForEach(h.hints, id: \.self) { hint in
                            Label { Text(hint).font(.callout) } icon: { Image(systemName: "sparkle").font(.caption2) }
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !h.explanation.isEmpty || !h.hints.isEmpty {
                        HStack {
                            Spacer()
                            Button(LocalizedStringKey(expanded ? "common.less" : "home.explanation")) {
                                withAnimation { expanded.toggle() }
                            }
                            .font(.caption)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                    }
                }
            }
            .task { await service.load() }
        }
    }
}

struct InsightsCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query private var logs: [PrayerLog]

    var body: some View {
        if model.worshipTrackingEnabled && !logs.isEmpty {
            let tracker = PrayerTracker(context: context, zone: model.timeZone)
            let week = tracker.history(days: 7, endingAt: model.now)
            let total = week.reduce(0) { $0 + $1.count }
            let streak = tracker.streak(endingAt: model.now)
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(key: "home.insights", systemImage: "lightbulb")
                    Text(L10n.t("insights.week", total, 35)).font(.callout)
                    if streak > 1 { Text(L10n.t("insights.streak", streak)).font(.callout) }
                    Text("insights.gentle").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct UpcomingOccasionCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let next = IslamicOccasions.upcoming(from: model.today, calendar: model.settings.hijriCalendar, limit: 12)
            .first { $0.kind != .whiteDays && $0.kind != .lastTenNights && $0.kind != .shawwalFasting && $0.kind != .firstTenDhulHijjah }
        if let next {
            let days = daysBetween(model.today, next.civil)
            Card {
                AdaptiveStack {
                    Medallion(systemName: "calendar", size: 46)
                    VStack(alignment: .leading) {
                        Text(L10n.t("occasion.\(next.kind.rawValue)")).font(.headline)
                        Text(TimeText.hijri(next.hijri, settings: model.settings)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(days == 0 ? L10n.t("common.today") : L10n.t("common.inDays", days)).font(.subheadline.weight(.semibold))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func daysBetween(_ a: CivilDate, _ b: CivilDate) -> Int {
        let utc = TimeZone(identifier: "UTC")!
        return Int((b.startDate(in: utc).timeIntervalSince(a.startDate(in: utc)) / 86_400).rounded())
    }
}

struct QuickAccessGrid: View {
    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Item: Identifiable { let id: String; let symbol: String; let route: Route }

    var body: some View {
        var items: [Item] = [
            Item(id: "quick.qibla", symbol: "location.north.line", route: .qibla),
            Item(id: "quick.tasbeeh", symbol: "circle.dotted", route: .tasbeeh),
            Item(id: "quick.duas", symbol: "hands.sparkles", route: .duas("quranic")),
            Item(id: "quick.calendar", symbol: "calendar", route: .hijriCalendar),
            Item(id: "quick.khatma", symbol: "book.closed", route: .khatma),
            Item(id: "quick.zakat", symbol: "percent", route: .zakat),
            Item(id: "quick.voice", symbol: "mic", route: .voiceCommands),
            Item(id: "quick.hajj", symbol: "building.columns.fill", route: .hajj),
        ]
        if model.assistant.isAvailable && model.remote.isEnabled("assistant", default: true) {
            items.append(Item(id: "quick.assistant", symbol: "sparkle.magnifyingglass", route: .assistant))
        }
        // Two or one wide tiles when the text is very large, so no name is cut.
        let minimum: CGFloat = typeSize.isAccessibilitySize ? (typeSize >= .accessibility3 ? 260 : 150) : 100
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 12)], spacing: 12) {
            ForEach(items) { item in
                Button { Haptics.tap(); router.push(item.route) } label: {
                    VStack(spacing: 8) {
                        Medallion(systemName: item.symbol, size: 42)
                        Text(LocalizedStringKey(item.id)).font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                            .foregroundStyle(MihrabPalette.textPrimary)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(TileButtonStyle())
            }
        }
    }
}

struct AnnouncementBanner: View {
    let announcement: Announcement
    @AppStorage("announcements.dismissed") private var dismissed = ""

    var body: some View {
        if !dismissed.split(separator: ",").contains(Substring(announcement.id)) {
            Card {
                AdaptiveStack(alignment: .top) {
                    Medallion(systemName: "megaphone", size: 38)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(announcement.title).font(.headline).foregroundStyle(MihrabPalette.textPrimary)
                        Text(announcement.body).font(.callout).foregroundStyle(MihrabPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button { dismissed += (dismissed.isEmpty ? "" : ",") + announcement.id } label: {
                        Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                        .accessibilityLabel(Text("common.dismiss"))
                }
            }
        }
    }
}

struct UpdateBanner: View {
    var body: some View {
        Card {
            HStack(spacing: 12) {
                Medallion(systemName: "arrow.down.app", size: 38)
                Text("update.required").font(.callout)
            }
        }
    }
}

struct ContentMissingNotice: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("content.missing").font(.callout)
            if case .failed(let message) = model.content.state { Text(message).font(.caption).foregroundStyle(.red) }
            Button("content.retry") { Task { await model.content.checkForUpdates() } }.buttonStyle(PillButtonStyle())
        }
    }
}
