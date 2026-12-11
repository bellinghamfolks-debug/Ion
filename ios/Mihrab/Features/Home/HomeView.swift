import SwiftUI
import SwiftData
import PrayerKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.spacing) {
                if model.remote.needsUpdate { UpdateBanner() }
                if let a = model.remote.announcements.first { AnnouncementBanner(announcement: a) }
                if model.settings.location == nil {
                    MessageStateView(systemImage: "location.slash", title: "home.noLocation.title",
                                     message: "home.noLocation.body", actionTitle: "home.noLocation.action") {
                        router.go(.settings)
                    }
                } else if let moment = model.moment {
                    NextPrayerHero(moment: moment)
                    if moment.hijri.isRamadan { RamadanDashboardCard(moment: moment) }
                    TodayScheduleCard(moment: moment)
                    WorshipProgressCard()
                    AdhkarReminderCard(moment: moment)
                    DailyAyahCard()
                    DailyHadithCard()
                    InsightsCard()
                    UpcomingOccasionCard()
                    QuickAccessGrid()
                } else if model.polarNotice {
                    MessageStateView(systemImage: "sun.max.trianglebadge.exclamationmark", title: "home.polar.title",
                                     message: "home.polar.body", actionTitle: "home.polar.action") {
                        router.go(.prayerSettings)
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("tab.home")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.go(.settings) } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel(Text("settings.title"))
            }
        }
    }
}

struct NextPrayerHero: View {
    let moment: PrayerMoment
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let fg = Theme.onGradient(moment.current, scheme: scheme)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(model.settings.location?.name ?? "", systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.medium))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(TimeText.hijri(moment.hijri, settings: model.settings)).font(.subheadline.weight(.semibold))
                    Text(TimeText.gregorianDate(model.now, zone: moment.timeZone, settings: model.settings, style: .medium))
                        .font(.caption)
                }
            }
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 4) {
                if let current = moment.current {
                    Text(L10n.t("home.currentPrayer", current.localizedName)).font(.callout).opacity(0.85)
                }
                Text(L10n.t("home.nextPrayer", moment.next.localizedName)).font(.title2.bold())
                HStack(alignment: .firstTextBaseline) {
                    CountdownText(target: moment.nextTime)
                    Spacer()
                    Text(TimeText.time(moment.nextTime, zone: moment.timeZone, settings: model.settings))
                        .font(.title3.monospacedDigit())
                }
            }
            .accessibilityElement(children: .combine)

            ProgressView(value: moment.progress(at: model.now))
                .tint(Theme.gold)
                .accessibilityLabel(Text("home.periodProgress"))

            SunArcView(times: moment.today, now: model.now, foreground: fg)

            if model.spokenCountdown || UIAccessibility.isVoiceOverRunning {
                Button {
                    SpeechService.shared.say(L10n.t("home.spoken", moment.next.localizedName,
                                                    TimeText.spokenDuration(moment.nextTime.timeIntervalSince(model.now))))
                } label: {
                    Label("home.speakCountdown", systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered).tint(fg)
            }
        }
        .foregroundStyle(fg)
        .padding(20)
        .background(Theme.periodGradient(for: moment.current, scheme: scheme),
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

struct TodayScheduleCard: View {
    let moment: PrayerMoment
    @Environment(AppModel.self) private var model

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(key: "home.todaySchedule", systemImage: "clock")
                if model.settings.showImsak && moment.hijri.isRamadan {
                    row(name: L10n.t("prayer.imsak"), time: moment.today.imsak, highlighted: false, symbol: "moon.haze")
                }
                ForEach(Prayer.allCases) { prayer in
                    row(name: prayer.localizedName, time: moment.today.time(for: prayer),
                        highlighted: prayer == moment.next && moment.nextTime == moment.today.time(for: prayer),
                        symbol: prayer.symbolName)
                }
                if model.settings.showMidnightAndLastThird {
                    Divider()
                    row(name: L10n.t("prayer.midnight"), time: moment.today.midnight, highlighted: false, symbol: "moon")
                    row(name: L10n.t("prayer.lastThird"), time: moment.today.lastThird, highlighted: false, symbol: "sparkles")
                }
                if moment.today.usedHighLatitudeEstimate {
                    Label("home.highLatitudeNote", systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func row(name: String, time: Date, highlighted: Bool, symbol: String) -> some View {
        HStack {
            Image(systemName: symbol).frame(width: 24).foregroundStyle(highlighted ? Theme.accent : .secondary)
                .accessibilityHidden(true)
            Text(name).fontWeight(highlighted ? .bold : .regular)
            Spacer()
            Text(TimeText.time(time, zone: moment.timeZone, settings: model.settings))
                .monospacedDigit().fontWeight(highlighted ? .bold : .regular)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(highlighted ? .isSelected : [])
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
                HStack {
                    SectionTitle(key: "ramadan.title", systemImage: "moon.stars")
                    Spacer()
                    Text(L10n.t("ramadan.day", moment.hijri.day)).font(.subheadline.weight(.semibold))
                }
                HStack(spacing: 16) {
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
                Button("ramadan.open") { router.go(.ramadan) }.buttonStyle(PillButtonStyle())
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
                    HStack(spacing: 20) {
                        ring(value: Double(prayed) / 5, label: L10n.t("home.prayersCount", prayed, 5))
                        ring(value: Double(pages) / Double(max(1, model.dailyQuranGoalPages)),
                             label: L10n.t("home.pagesCount", pages, model.dailyQuranGoalPages))
                        Spacer()
                        Button("home.logPrayers") { router.go(.trackers) }.buttonStyle(PillButtonStyle())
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
            HStack {
                Image(systemName: isMorning ? "sunrise.fill" : "sunset.fill").font(.title2).foregroundStyle(Theme.gold)
                    .accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text(isMorning ? "adhkar.morning" : "adhkar.evening").font(.headline)
                    Text("home.adhkarHint").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("common.open") { router.go(.adhkar(isMorning ? "morning" : "evening")) }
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
                        ShareLink(item: "\(ayah.text)\n— \(ref.surah):\(ref.ayah)") { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel(Text("common.share"))
                        Button { router.go(.surah(ref.surah, ayah: ref.ayah)) } label: { Image(systemName: "arrow.up.forward.app") }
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

    var body: some View {
        let lang = L10n.isArabic ? "ar" : "en"
        if let store = model.content.quran {
            let ids = store.hadithIDs(language: lang)
            if !ids.isEmpty {
                let dayIndex = Int(model.today.startDate(in: TimeZone(identifier: "UTC")!).timeIntervalSince1970 / 86_400)
                let id = ids[((dayIndex % ids.count) + ids.count) % ids.count]
                if let h = store.hadith(id: id, language: lang) {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(key: "home.dailyHadith", systemImage: "text.quote")
                            Text(h.text).font(.body).lineSpacing(6).textSelection(.enabled)
                            if !h.grade.isEmpty || !h.attribution.isEmpty {
                                Text([h.grade, h.attribution].filter { !$0.isEmpty }.joined(separator: " — "))
                                    .font(.caption.weight(.semibold))
                            }
                            if expanded && !h.explanation.isEmpty {
                                Text(h.explanation).font(.callout).foregroundStyle(.secondary)
                            }
                            HStack {
                                SourceLine(text: "HadeethEnc.com")
                                Spacer()
                                if !h.explanation.isEmpty {
                                    Button(expanded ? "common.less" : "home.explanation") { withAnimation { expanded.toggle() } }
                                        .font(.caption)
                                }
                            }
                        }
                    }
                }
            }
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
                HStack {
                    Image(systemName: "calendar.badge.clock").font(.title2).foregroundStyle(Theme.accent).accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        Text(LocalizedStringKey("occasion.\(next.kind.rawValue)")).font(.headline)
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

    private struct Item: Identifiable { let id: String; let symbol: String; let route: Route }

    var body: some View {
        var items: [Item] = [
            Item(id: "quick.qibla", symbol: "location.north.line", route: .qibla),
            Item(id: "quick.tasbeeh", symbol: "circle.dotted", route: .tasbeeh),
            Item(id: "quick.duas", symbol: "hands.sparkles", route: .duas("quranic")),
            Item(id: "quick.calendar", symbol: "calendar", route: .hijriCalendar),
            Item(id: "quick.khatma", symbol: "book.closed", route: .khatma),
            Item(id: "quick.zakat", symbol: "percent", route: .zakat),
        ]
        if model.assistant.isAvailable && model.remote.isEnabled("assistant", default: true) {
            items.append(Item(id: "quick.assistant", symbol: "sparkle.magnifyingglass", route: .assistant))
        }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
            ForEach(items) { item in
                Button { router.go(item.route) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: item.symbol).font(.title2)
                        Text(LocalizedStringKey(item.id)).font(.footnote).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 84)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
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
                HStack(alignment: .top) {
                    Image(systemName: "megaphone").foregroundStyle(Theme.accent).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(announcement.title).font(.headline)
                        Text(announcement.body).font(.callout)
                    }
                    Spacer()
                    Button { dismissed += (dismissed.isEmpty ? "" : ",") + announcement.id } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(Text("common.dismiss"))
                }
            }
        }
    }
}

struct UpdateBanner: View {
    var body: some View {
        Card {
            Label("update.required", systemImage: "arrow.down.app").font(.callout)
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
