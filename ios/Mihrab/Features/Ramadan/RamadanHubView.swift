import SwiftUI
import SwiftData
import PrayerKit

/// Ramadan: today's suhoor and iftar, the month's timetable, fasting and taraweeh logs,
/// the khatma planner, the last ten nights, duas, zakat al-fitr and the Eid countdown.
struct RamadanHubView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context

    var body: some View {
        let cal = model.settings.hijriCalendar
        let h = model.hijriToday
        let ramadanYear = h.month > 9 ? h.year + 1 : h.year
        let ramadanStart = cal.civilDate(for: HijriDate(year: ramadanYear, month: 9, day: 1))
        let eid = cal.civilDate(for: HijriDate(year: ramadanYear, month: 10, day: 1))
        List {
            PageSection {
                RamadanHeader(dayOfRamadan: h.isRamadan ? h.day : nil)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if h.isRamadan, let today = ScheduleEngine.times(for: model.today, settings: model.settings) {
                PageSection {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.t("ramadan.dayOf", h.day, cal.daysInMonth(year: h.year, month: 9))).font(.headline)
                        HStack {
                            timeTile("ramadan.suhoorEnds", today.fajr, systemImage: "moon.haze")
                            timeTile("ramadan.iftar", today.maghrib, systemImage: "sunset")
                        }
                        let target = model.now < today.fajr ? today.fajr : today.maghrib
                        if model.now < today.maghrib {
                            HStack {
                                Text(model.now < today.fajr ? "ramadan.untilSuhoorEnds" : "ramadan.untilIftar")
                                Spacer()
                                CountdownText(target: target, font: .title3.monospacedDigit().bold())
                            }
                        }
                    }
                }
                PageSection("ramadan.today") {
                    let key = DayKey.key(Date(), zone: model.timeZone)
                    let tracker = PrayerTracker(context: context, zone: model.timeZone)
                    Toggle("ramadan.fastingToday", systemImage: "checkmark.circle", isOn: Binding(
                        get: { tracker.fast(dayKey: key) != nil },
                        set: { tracker.setFast(dayKey: key, kind: $0 ? .ramadan : nil) }))
                    VoluntaryRow(kind: .taraweeh, dayKey: key) {}
                    if IslamicOccasions.isOddNightOfLastTen(hijri: HijriDate(year: h.year, month: 9, day: min(30, h.day + 1))) {
                        Label("ramadan.oddNightTonight", systemImage: "sparkles").foregroundStyle(Theme.gold)
                    }
                }
            } else if let start = ramadanStart {
                PageSection {
                    let days = daysBetween(model.today, start)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ramadan.countdownTitle").font(.headline)
                        Text(L10n.t("ramadan.daysUntil", days)).font(.largeTitle.bold())
                        Text(gregorian(start)).foregroundStyle(MihrabPalette.textSecondary)
                        Text("ramadan.dateNote").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if h.isRamadan { PageSection { KhatmaTodayRow() } }
            RamadanAlarmSection()
            if let first = ramadanStart {
                PageSection("ramadan.timetable") {
                    let count = cal.daysInMonth(year: ramadanYear, month: 9)
                    ForEach(0..<count, id: \.self) { i in
                        let day = first.adding(days: i)
                        if let t = ScheduleEngine.times(for: day, settings: model.settings) {
                            HStack {
                                Text(TimeText.number(i + 1, settings: model.settings)).frame(width: 28).bold()
                                Text(gregorian(day, style: .short)).foregroundStyle(MihrabPalette.textSecondary)
                                Spacer()
                                Text(time(t.imsak)).foregroundStyle(MihrabPalette.textSecondary)
                                Text(time(t.fajr)).frame(minWidth: 56)
                                Text(time(t.maghrib)).frame(minWidth: 56).bold()
                            }
                            .font(.subheadline.monospacedDigit())
                            .listRowBackground(day == model.today ? Theme.accent.opacity(0.15) : nil)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(L10n.t("ramadan.rowA11y", i + 1, time(t.imsak), time(t.fajr), time(t.maghrib))))
                        }
                    }
                }
            }
            PageSection("ramadan.tools") {
                NavigationLink(value: Route.khatma) { MihrabListLabel("ramadan.khatma", systemImage: "book") }
                NavigationLink(value: Route.duas("fasting")) { MihrabListLabel("ramadan.duas", systemImage: "hands.sparkles") }
                NavigationLink(value: Route.laylatAlQadr) { MihrabListLabel("ramadan.lastTen", systemImage: "moon.stars") }
                NavigationLink(value: Route.zakatFitr) { MihrabListLabel("zakat.fitr.title", systemImage: "basket") }
                NavigationLink(value: Route.zakat) { MihrabListLabel("zakat.title", systemImage: "banknote") }
            }
            if let eid {
                PageSection("ramadan.eid") {
                    LabeledContent("occasion.eidAlFitr", value: gregorian(eid))
                    let d = daysBetween(model.today, eid)
                    if d > 0 { Text(L10n.t("ramadan.daysUntil", d)).foregroundStyle(MihrabPalette.textSecondary) }
                    if let guide = ContentRepository.guide("eidFitr") {
                        NavigationLink(value: Route.guide(guide.id)) { MihrabRowLabel(title: L10n.t("ramadan.eidGuide"), systemImage: "sparkles") }
                    }
                    Text("ramadan.eidNote").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                }
            }
        }
        .mihrabScreen(.more)
        .navigationTitle("ramadan.title")
        .trackScreen("ramadan")
    }

    /// Today's khatma share, or the way to start one.
    private struct KhatmaTodayRow: View {
        @Environment(AppModel.self) private var model
        @Query(filter: #Predicate<KhatmaPlan> { $0.completedAt == nil }, sort: \KhatmaPlan.startDate, order: .reverse) private var plans: [KhatmaPlan]
        var body: some View {
            if let plan = plans.first {
                NavigationLink(value: Route.khatma) { KhatmaTodayText(plan: plan, pace: plan.pace(on: model.now, zone: model.timeZone)) }
            } else {
                NavigationLink(value: Route.khatma) { MihrabListLabel("khatma.new", systemImage: "flag.checkered") }
            }
        }
    }

    private func timeTile(_ title: LocalizedStringKey, _ date: Date, systemImage: String) -> some View {
        VStack(alignment: .leading) {
            Label(title, systemImage: systemImage).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            Text(time(date)).font(.title2.bold().monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func time(_ d: Date) -> String { TimeText.time(d, zone: model.timeZone, settings: model.settings) }

    private func gregorian(_ c: CivilDate, style: DateFormatter.Style = .long) -> String {
        TimeText.gregorianDate(c.startDate(in: .gmt), zone: .gmt, settings: model.settings, style: style)
    }

    private func daysBetween(_ a: CivilDate, _ b: CivilDate) -> Int {
        Int((b.startDate(in: .gmt).timeIntervalSince(a.startDate(in: .gmt)) / 86_400).rounded())
    }
}

struct LaylatAlQadrView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let cal = model.settings.hijriCalendar
        let h = model.hijriToday
        let year = h.month > 9 ? h.year + 1 : h.year
        List {
            PageSection { Text("ramadan.lastTen.body") }
            if h.isRamadan, h.day >= 20, let moment = model.moment {
                PageSection("ramadan.tonight") {
                    // The night that has begun, or the one that begins at maghrib today.
                    let night = model.now < moment.today.fajr ? h.day : h.day + 1
                    let start = model.now < moment.today.fajr ? moment.today.maghrib.addingTimeInterval(-86_400) : moment.today.maghrib
                    let fajr = model.now < moment.today.fajr ? moment.today.fajr : moment.tomorrow.fajr
                    if night <= 30 {
                        LabeledContent(L10n.t("ramadan.nightNumber", night), value: L10n.t(night % 2 == 1 ? "ramadan.oddNight" : "ramadan.evenNight"))
                    }
                    LabeledContent("ramadan.lastThirdStarts", value: TimeText.time(fajr.addingTimeInterval(-fajr.timeIntervalSince(start) / 3), zone: model.timeZone, settings: model.settings))
                    LabeledContent("ramadan.suhoorEnds", value: TimeText.time(fajr, zone: model.timeZone, settings: model.settings))
                }
            }
            if let guide = ContentRepository.guide("lastTen") {
                GuideSections(guide: guide)
                LastTenProgress(year: year)
            }
            PageSection("ramadan.oddNights") {
                ForEach([21, 23, 25, 27, 29], id: \.self) { night in
                    // The night of day N begins at maghrib of day N-1.
                    if let eve = cal.civilDate(for: HijriDate(year: year, month: 9, day: night - 1)) {
                        LabeledContent(L10n.t("ramadan.nightNumber", night),
                                       value: TimeText.gregorianDate(eve.startDate(in: .gmt), zone: .gmt, settings: model.settings, style: .medium))
                    }
                }
            }
            PageSection {
                NavigationLink(value: Route.duas("fasting")) { Text("ramadan.qadrDua") }
            } footer: { Text("ramadan.qadrSource") }
        }
        .mihrabScreen(.more)
        .navigationTitle("ramadan.lastTen")
    }
}


/// How many deeds were ticked on each of the ten nights, as a row of lanterns.
struct LastTenProgress: View {
    let year: Int
    @Environment(AppModel.self) private var model
    @Query(filter: #Predicate<RoutineLog> { $0.guide == "lastTen" }) private var logs: [RoutineLog]

    var body: some View {
        let cal = model.settings.hijriCalendar
        let total = ContentRepository.guide("lastTen")?.tickableItems.count ?? 1
        PageSection("ramadan.myNights") {
            ForEach(21...cal.daysInMonth(year: year, month: 9), id: \.self) { night in
                if let eve = cal.civilDate(for: HijriDate(year: year, month: 9, day: night - 1)), eve <= model.today {
                    let key = String(format: "%04d-%02d-%02d", eve.year, eve.month, eve.day)
                    let n = logs.first { $0.dayKey == key }?.items.count ?? 0
                    HStack(spacing: 12) {
                        GlyphView(.ramadan, size: 24, weight: n > 0 ? 1.2 : 0.8).foregroundStyle(n > 0 ? MihrabPalette.goldAdaptive : MihrabPalette.textSecondary.opacity(0.5))
                        Text(L10n.t("ramadan.nightNumber", night))
                        Spacer()
                        Text(L10n.t("guide.progress", n, total)).font(.subheadline).foregroundStyle(MihrabPalette.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Suhoor, imsak and iftar alarms, on the days of Ramadan only.
struct RamadanAlarmSection: View {
    @Environment(AppModel.self) private var model
    @State private var center = PrayerAlarmCenter.shared
    @State private var asking = false

    var body: some View {
        PageSection {
            if center.access == .unsupported {
                Label("alarms.unsupported", systemImage: "alarm").foregroundStyle(MihrabPalette.textSecondary)
            } else {
                Toggle("ramadanAlarm.suhoorToggle", systemImage: "alarm", isOn: allowed(
                    get: { center.ramadan.suhoorMinutesBeforeFajr != nil }, set: { center.ramadan.suhoorMinutesBeforeFajr = $0 ? 45 : nil }))
                if let minutes = center.ramadan.suhoorMinutesBeforeFajr {
                    Picker("ramadanAlarm.suhoorBefore", systemImage: "timer", selection: Binding(get: { minutes }, set: { center.ramadan.suhoorMinutesBeforeFajr = $0 })) {
                        ForEach([15, 20, 30, 45, 60, 75, 90, 120], id: \.self) { Text(L10n.t("ramadanAlarm.beforeFajr", $0)).tag($0) }
                    }
                }
                Toggle("ramadanAlarm.imsakToggle", systemImage: "moon.haze", isOn: allowed(get: { center.ramadan.imsak }, set: { center.ramadan.imsak = $0 }))
                Toggle("ramadanAlarm.iftarToggle", systemImage: "sunset", isOn: allowed(get: { center.ramadan.iftar }, set: { center.ramadan.iftar = $0 }))
                if center.ramadan.isOn && center.access == .denied {
                    Label("alarms.denied", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    Button("notifications.openSettings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                if let next = center.nextRamadan {
                    LabeledContent("alarms.next") {
                        Text(verbatim: "\(L10n.t("ramadanAlarm.\(next.kind.rawValue)")) \(TimeText.time(next.fire, zone: model.timeZone, settings: model.settings))")
                    }
                }
            }
        } header: { Text("ramadanAlarm.section") } footer: { Text("ramadanAlarm.footer") }
        .disabled(asking)
        .onAppear { center.refreshAccess() }
        .onChange(of: center.ramadan) { _, _ in model.prayerAlarmsChanged() }
    }

    /// Asks for the alarm permission before the first switch goes on.
    private func allowed(get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> Binding<Bool> {
        Binding(get: get, set: { on in
            guard on, center.access != .allowed else { set(on); return }
            Task {
                asking = true
                let ok = await center.requestAccess()
                asking = false
                set(ok)
                if !ok, UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(L10n.t("alarms.denied")) }
            }
        })
    }
}

/// Ramadan's night: the crescent over the skyline and fanous lanterns swaying on their chains.
struct RamadanHeader: View {
    let dayOfRamadan: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sway = false

    var body: some View {
        ZStack(alignment: .bottom) {
            SkyCanvas(sky: {
                var sky = SkyModel.representative(.isha)
                sky.moonVisible = false
                return sky
            }(), showsSkyline: true)
            // Lanterns on chains of different lengths.
            HStack(alignment: .top, spacing: 26) {
                ForEach(Array([52, 86, 40, 70].enumerated()), id: \.offset) { i, length in
                    VStack(spacing: 0) {
                        Rectangle().fill(MihrabPalette.goldLight.opacity(0.7)).frame(width: 1, height: CGFloat(length))
                        ZStack {
                            Circle().fill(RadialGradient(colors: [MihrabPalette.goldLight.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 26))
                                .frame(width: 52, height: 52)
                            GlyphView(.ramadan, size: 30, weight: 1.1).foregroundStyle(MihrabPalette.goldLight)
                        }
                        .offset(y: -6)
                    }
                    .rotationEffect(.degrees(sway ? (i.isMultiple(of: 2) ? 3 : -3) : (i.isMultiple(of: 2) ? -3 : 3)), anchor: .top)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            Crescent(thickness: 0.4)
                .fill(LinearGradient(colors: [Color(rgb: 0xFFF6DA), MihrabPalette.goldLight], startPoint: .top, endPoint: .bottom))
                .frame(width: 58, height: 58)
                .rotationEffect(.degrees(-20))
                .shadow(color: MihrabPalette.goldLight.opacity(0.7), radius: 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(22)
            VStack(spacing: 2) {
                Text(verbatim: "رمضان").font(FontRegistry.calligraphy(size: 40)).foregroundStyle(MihrabPalette.goldLight)
                if let d = dayOfRamadan {
                    Text(L10n.t("ramadan.day", d)).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                }
            }
            .padding(.bottom, 18)
            .shadow(color: .black.opacity(0.5), radius: 4)
        }
        .frame(height: 230)
        .clipShape(TileShape(notch: 14))
        .overlay(TileShape(notch: 14).strokeBorder(MihrabPalette.gold.opacity(0.5), lineWidth: 0.8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(dayOfRamadan.map { L10n.t("ramadan.day", $0) } ?? L10n.t("ramadan.title")))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { sway = true }
        }
    }
}
