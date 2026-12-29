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
                    PrayerArcade(moment: moment)
                    HomeWall()
                } else {
                    StaticSkyHeader()
                }
                VStack(spacing: 26) {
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
                .padding(.horizontal, 16).padding(.vertical, 26)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(OrnateBackground(section: .home))
        .environment(\.screenPigment, .red)
        .tint(MihrabPalette.redAdaptive)
        .clearTopEdge()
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
        let sky = SkyModel.representative(prayer)
        SkyEnvironmentView(sky: sky)
            .overlay(sky.veil)
            .frame(height: 300)
            .overlay(alignment: .bottom) {
                Text("app.name").font(Theme.display(56, weight: .bold)).foregroundStyle(sky.foreground).padding(.bottom, 70)
                    .accessibilityAddTraits(.isHeader)
            }
    }
}

/// The live sky with the next prayer's name set large in Kufi, and the time left.
struct NextPrayerHero: View {
    let moment: PrayerMoment
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let sky = model.currentSky
        let wide = typeSize.isAccessibilitySize // the words then cross the whole width
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.settings.location?.name ?? "").font(Theme.display(20))
                Text(TimeText.hijri(moment.hijri, settings: model.settings)).font(.subheadline.weight(.medium))
                Text(TimeText.gregorianDate(model.now, zone: moment.timeZone, settings: model.settings, style: .medium))
                    .font(.footnote)
            }
            .accessibilityElement(children: .combine)
            .padding(.top, 66) // clear of the status bar

            Spacer(minLength: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text("home.next").font(.headline)
                Text(moment.next.localizedName)
                    .font(Theme.display(82, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.45)
                    .contentTransition(.opacity)
                AdaptiveStack(alignment: .firstTextBaseline, spacing: 14) {
                    CountdownText(target: moment.nextTime)
                    Text(TimeText.time(moment.nextTime, zone: moment.timeZone, settings: model.settings))
                        .font(.title3.weight(.semibold).monospacedDigit())
                }
            }
            .accessibilityElement(children: .combine)

            if model.spokenCountdown || UIAccessibility.isVoiceOverRunning {
                AdaptiveStack(spacing: 10) {
                    Button {
                        SpeechService.shared.say(L10n.t("home.spoken", moment.next.localizedName,
                                                        TimeText.spokenDuration(moment.nextTime.timeIntervalSince(model.now))))
                    } label: { Label("home.speakCountdown", systemImage: "speaker.wave.2") }
                    Button {
                        SpeechService.shared.say(DaySummary.text(settings: model.settings, now: model.now, context: context, tracking: model.worshipTrackingEnabled))
                    } label: { Label("day.title", systemImage: "text.bubble") }
                }
                .buttonStyle(PillButtonStyle())
                .tint(sky.foreground)
            }
        }
        .foregroundStyle(sky.foreground)
        .shadow(color: .black.opacity(sky.prefersLightContent ? 0.35 : 0), radius: 5, y: 1)
        .padding(.horizontal, 22).padding(.bottom, 26)
        .frame(maxWidth: .infinity, minHeight: 380, alignment: .leading)
        .background {
            GeometryReader { geo in
                let pull = max(0, geo.frame(in: .scrollView).minY)
                SkyEnvironmentView(sky: sky, showsSkyline: false)
                    .overlay {
                        // Just enough behind the words for them to be read; the far side stays open sky.
                        sky.veil.mask {
                            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: wide ? 1 : 0.62), .init(color: .black.opacity(wide ? 1 : 0.1), location: 1)],
                                           startPoint: .leading, endPoint: .trailing)
                        }
                    }
                    .frame(height: geo.size.height + pull)
                    .offset(y: -pull)
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.2), value: moment.next)
    }
}

/// The places used every day, as a tiled wall under the arcade.
struct HomeWall: View {
    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var model

    var body: some View {
        var tiles = [
            WallTile(id: "qibla", title: L10n.t("quick.qibla"), symbol: "location.north.line", route: .qibla),
            WallTile(id: "tasbeeh", title: L10n.t("quick.tasbeeh"), symbol: "circle.dotted", route: .tasbeeh),
            WallTile(id: "duas", title: L10n.t("quick.duas"), symbol: "hands.sparkles", route: .duas("quranic")),
            WallTile(id: "calendar", title: L10n.t("quick.calendar"), symbol: "calendar", route: .hijriCalendar),
            WallTile(id: "khatma", title: L10n.t("quick.khatma"), symbol: "book.closed", route: .khatma),
            WallTile(id: "zakat", title: L10n.t("quick.zakat"), symbol: "percent", route: .zakat),
            WallTile(id: "voice", title: L10n.t("quick.voice"), symbol: "mic", route: .voiceCommands),
            WallTile(id: "hajj", title: L10n.t("quick.hajj"), symbol: "building.columns.fill", route: .hajj),
        ]
        if model.assistant.isAvailable && model.remote.isEnabled("assistant", default: true) {
            tiles.append(WallTile(id: "assistant", title: L10n.t("quick.assistant"), symbol: "sparkle.magnifyingglass", route: .assistant))
        }
        return TileWall(tiles: tiles) { router.push($0) }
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
                        Label("home.highLatitudeNote", systemImage: "info.circle").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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
                        Text(fastingNow ? "ramadan.untilIftar" : "ramadan.untilSuhoorEnds").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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

/// The five prayers as stars: touch one to log it. Under them, today's pages of Quran.
struct WorshipProgressCard: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var allLogs: [PrayerLog]

    var body: some View {
        if model.worshipTrackingEnabled, let moment = model.moment {
            let tracker = PrayerTracker(context: context, zone: model.timeZone)
            let key = DayKey.key(model.now, zone: model.timeZone)
            let today = allLogs.filter { $0.dayKey == key }
            let pages = tracker.quranPages(dayKey: key)
            VStack(alignment: .leading, spacing: 18) {
                SectionTitle(key: "home.todayProgress")
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 6) { ForEach(Prayer.obligatory, id: \.self) { star($0, today, tracker, moment) } }
                } else {
                    HStack(alignment: .top, spacing: 0) { ForEach(Prayer.obligatory, id: \.self) { star($0, today, tracker, moment) } }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("home.pagesCount", pages, model.dailyQuranGoalPages)).font(.subheadline.weight(.medium))
                    GoldProgressBar(value: Double(pages) / Double(max(1, model.dailyQuranGoalPages)), height: 8, tint: Pigment.green.fill).accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                Button("home.logPrayers") { router.push(.trackers) }.buttonStyle(PillButtonStyle())
            }
        }
    }

    private func star(_ p: Prayer, _ logs: [PrayerLog], _ tracker: PrayerTracker, _ moment: PrayerMoment) -> some View {
        let done = logs.contains { $0.prayer == p.rawValue && $0.status.counts }, entered = moment.today.time(for: p) <= model.now
        return Button {
            tracker.set(p, on: model.now, status: done ? nil : .onTime)
            MisbahaFeedback.shared.done()
        } label: {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 8))
            layout {
                ZStack {
                    StarPolygon(points: 8, innerRatio: 0.765).fill(done ? Pigment.green.fill : MihrabPalette.surface)
                    StarPolygon(points: 8, innerRatio: 0.765).stroke(entered ? Pigment.green.text : MihrabPalette.hairline, lineWidth: 1.8)
                    if done { Image(systemName: "checkmark").font(.system(size: 19, weight: .heavy)).foregroundStyle(.white) }
                    else { GlyphView(p.glyph, size: 22).foregroundStyle(entered ? Pigment.green.text : MihrabPalette.textSecondary.opacity(0.7)) }
                }
                .frame(width: 54, height: 54)
                Text(p.localizedName).font(typeSize.isAccessibilitySize ? .title3.weight(.semibold) : .footnote.weight(.semibold)).foregroundStyle(entered ? MihrabPalette.textPrimary : MihrabPalette.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!entered)
        .accessibilityLabel(Text(L10n.t("tracker.logPrayer", p.localizedName)))
        .accessibilityValue(Text(done ? "guide.done" : entered ? "guide.notDone" : "home.notYet"))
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
                    Text("home.adhkarHint").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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
        Group {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(key: "home.dailyAyah")
                if let store = model.content.quran, let ayah = store.ayah(surah: ref.surah, number: ref.ayah, style: model.quranTextStyle) {
                    Text(ayah.text)
                        .accessibilityLabel(Text(arabicSpoken: ayah.spoken.isEmpty ? ayah.text : ayah.spoken))
                        .font(FontRegistry.quran(scale: 1.15))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .environment(\.layoutDirection, .rightToLeft)
                        .lineSpacing(8)
                        .textSelection(.enabled)
                    if let key = model.translationKey, let t = model.translations?.text(key: key, surah: ref.surah, ayah: ref.ayah) {
                        Text(t.text).font(.callout).foregroundStyle(MihrabPalette.textSecondary)
                    }
                    HStack {
                        Text(verbatim: "\(store.surahs.first { $0.id == ref.surah }?.localizedName ?? "") \(ref.surah):\(ref.ayah)")
                            .font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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
            Group {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(key: "home.dailyHadith", systemImage: "text.quote")
                    Text(h.text).font(.body).lineSpacing(6).textSelection(.enabled)
                    if !h.grade.isEmpty || !h.attribution.isEmpty {
                        Text([h.grade, h.attribution].filter { !$0.isEmpty }.joined(separator: " — "))
                            .font(.caption.weight(.semibold))
                    }
                    if expanded {
                        if !h.explanation.isEmpty {
                            Text(h.explanation).font(.callout).foregroundStyle(MihrabPalette.textSecondary)
                        }
                        ForEach(h.hints, id: \.self) { hint in
                            Label { Text(hint).font(.callout) } icon: { StarPolygon(points: 8, innerRatio: 0.7).fill(Pigment.saffron.fill).frame(width: 10, height: 10) }
                                .foregroundStyle(MihrabPalette.textSecondary)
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
                    Text("insights.gentle").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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
                        Text(TimeText.hijri(next.hijri, settings: model.settings)).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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
            if case .failed(let message) = model.content.state { Text(message).font(.caption).foregroundStyle(MihrabPalette.redAdaptive) }
            Button("content.retry") { Task { await model.content.checkForUpdates() } }.buttonStyle(PillButtonStyle())
        }
    }
}
