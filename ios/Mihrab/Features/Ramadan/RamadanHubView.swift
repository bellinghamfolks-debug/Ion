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
                NavigationLink(value: Route.khatma) { Label("ramadan.khatma", systemImage: "book") }
                NavigationLink(value: Route.duas("fasting")) { Label("ramadan.duas", systemImage: "hands.sparkles") }
                NavigationLink { LaylatAlQadrView() } label: { Label("ramadan.lastTen", systemImage: "moon.stars") }
                NavigationLink { ZakatAlFitrView() } label: { Label("zakat.fitr.title", systemImage: "basket") }
                NavigationLink(value: Route.zakat) { Label("zakat.title", systemImage: "banknote") }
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
        .navigationTitle("ramadan.title")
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
        .navigationTitle("ramadan.lastTen")
    }
}
