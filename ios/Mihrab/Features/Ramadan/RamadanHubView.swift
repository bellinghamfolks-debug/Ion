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
            Section {
                RamadanHeader(dayOfRamadan: h.isRamadan ? h.day : nil)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if h.isRamadan, let today = ScheduleEngine.times(for: model.today, settings: model.settings) {
                Section {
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
                Section("ramadan.today") {
                    let key = DayKey.key(Date(), zone: model.timeZone)
                    let tracker = PrayerTracker(context: context, zone: model.timeZone)
                    Toggle("ramadan.fastingToday", isOn: Binding(
                        get: { tracker.fast(dayKey: key) != nil },
                        set: { tracker.setFast(dayKey: key, kind: $0 ? .ramadan : nil) }))
                    VoluntaryRow(kind: .taraweeh, dayKey: key) {}
                    if IslamicOccasions.isOddNightOfLastTen(hijri: HijriDate(year: h.year, month: 9, day: min(30, h.day + 1))) {
                        Label("ramadan.oddNightTonight", systemImage: "sparkles").foregroundStyle(Theme.gold)
                    }
                }
            } else if let start = ramadanStart {
                Section {
                    let days = daysBetween(model.today, start)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ramadan.countdownTitle").font(.headline)
                        Text(L10n.t("ramadan.daysUntil", days)).font(.largeTitle.bold())
                        Text(gregorian(start)).foregroundStyle(.secondary)
                        Text("ramadan.dateNote").font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if let first = ramadanStart {
                Section("ramadan.timetable") {
                    let count = cal.daysInMonth(year: ramadanYear, month: 9)
                    ForEach(0..<count, id: \.self) { i in
                        let day = first.adding(days: i)
                        if let t = ScheduleEngine.times(for: day, settings: model.settings) {
                            HStack {
                                Text(TimeText.number(i + 1, settings: model.settings)).frame(width: 28).bold()
                                Text(gregorian(day, style: .short)).foregroundStyle(.secondary)
                                Spacer()
                                Text(time(t.imsak)).foregroundStyle(.secondary)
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
            Section("ramadan.tools") {
                NavigationLink(value: Route.khatma) { MihrabListLabel("ramadan.khatma", systemImage: "book") }
                NavigationLink(value: Route.duas("fasting")) { MihrabListLabel("ramadan.duas", systemImage: "hands.sparkles") }
                NavigationLink { LaylatAlQadrView() } label: { MihrabListLabel("ramadan.lastTen", systemImage: "moon.stars") }
                NavigationLink { ZakatAlFitrView() } label: { MihrabListLabel("zakat.fitr.title", systemImage: "basket") }
                NavigationLink(value: Route.zakat) { MihrabListLabel("zakat.title", systemImage: "banknote") }
            }
            if let eid {
                Section("ramadan.eid") {
                    LabeledContent("occasion.eidAlFitr", value: gregorian(eid))
                    let d = daysBetween(model.today, eid)
                    if d > 0 { Text(L10n.t("ramadan.daysUntil", d)).foregroundStyle(.secondary) }
                    Text("ramadan.eidNote").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .mihrabScreen(.more)
        .navigationTitle("ramadan.title")
        .trackScreen("ramadan")
    }

    private func timeTile(_ title: LocalizedStringKey, _ date: Date, systemImage: String) -> some View {
        VStack(alignment: .leading) {
            Label(title, systemImage: systemImage).font(.caption).foregroundStyle(.secondary)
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
            Section { Text("ramadan.lastTen.body") }
            Section("ramadan.oddNights") {
                ForEach([21, 23, 25, 27, 29], id: \.self) { night in
                    // The night of day N begins at maghrib of day N-1.
                    if let eve = cal.civilDate(for: HijriDate(year: year, month: 9, day: night - 1)) {
                        LabeledContent(L10n.t("ramadan.nightNumber", night),
                                       value: TimeText.gregorianDate(eve.startDate(in: .gmt), zone: .gmt, settings: model.settings, style: .medium))
                    }
                }
            }
            Section {
                NavigationLink(value: Route.duas("fasting")) { Text("ramadan.qadrDua") }
            } footer: { Text("ramadan.qadrSource") }
        }
        .mihrabScreen(.more)
        .navigationTitle("ramadan.lastTen")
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
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.5), lineWidth: 0.8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(dayOfRamadan.map { L10n.t("ramadan.day", $0) } ?? L10n.t("ramadan.title")))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { sway = true }
        }
    }
}
