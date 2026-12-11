import SwiftUI
import SwiftData
import PrayerKit

struct PrayerTimesView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Query private var logs: [PrayerLog]
    @State private var dayOffset = 0

    private var date: CivilDate { model.today.adding(days: dayOffset) }

    var body: some View {
        List {
            Section {
                HStack {
                    Button { dayOffset -= 1 } label: { Image(systemName: "chevron.backward") }
                        .accessibilityLabel(Text("common.previousDay"))
                    Spacer()
                    VStack {
                        Text(TimeText.gregorianDate(date.startDate(in: model.timeZone).addingTimeInterval(43_200),
                                                    zone: model.timeZone, settings: model.settings, style: .full))
                            .font(.headline)
                        Text(TimeText.hijri(model.settings.hijriCalendar.hijriDate(for: date), settings: model.settings))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button { dayOffset += 1 } label: { Image(systemName: "chevron.forward") }
                        .accessibilityLabel(Text("common.nextDay"))
                }
                .buttonStyle(.borderless)
                if dayOffset != 0 { Button("common.today") { dayOffset = 0 } }
            }

            if let times = ScheduleEngine.times(for: date, settings: model.settings) {
                Section("prayer.section.times") {
                    if model.settings.showImsak { simpleRow(L10n.t("prayer.imsak"), times.imsak, symbol: "moon.haze") }
                    ForEach(Prayer.allCases) { prayer in
                        PrayerRow(prayer: prayer, time: times.time(for: prayer), date: date,
                                  isNext: dayOffset == 0 && model.moment?.next == prayer && model.moment?.nextTime == times.time(for: prayer),
                                  status: logs.first { $0.dayKey == dayKey && $0.prayer == prayer.rawValue }?.status)
                    }
                }
                Section("prayer.section.night") {
                    simpleRow(L10n.t("prayer.midnight"), times.midnight, symbol: "moon")
                    simpleRow(L10n.t("prayer.lastThird"), times.lastThird, symbol: "sparkles")
                    simpleRow(L10n.t("prayer.tahajjud"), times.lastThird, symbol: "moon.stars")
                }
                if times.usedHighLatitudeEstimate {
                    Section { Label("home.highLatitudeNote", systemImage: "info.circle").font(.footnote) }
                }
            } else {
                MessageStateView(systemImage: "location.slash", title: "home.noLocation.title",
                                 message: "home.noLocation.body", actionTitle: "home.noLocation.action") {
                    router.go(.settings)
                }
            }

            Section {
                NavigationLink(value: Route.qibla) { Label("qibla.title", systemImage: "location.north.line") }
                NavigationLink(value: Route.monthlyTimes) { Label("prayer.monthly", systemImage: "calendar") }
                NavigationLink(value: Route.prayerSettings) { Label("prayer.settings", systemImage: "slider.horizontal.3") }
                NavigationLink(value: Route.notificationSettings) { Label("notifications.title", systemImage: "bell") }
            }
            Section {
                Text(L10n.t("prayer.methodFooter", L10n.t("method.\(model.settings.calculation.method.rawValue)"),
                            L10n.t("asr.\(model.settings.calculation.asr.rawValue)")))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("tab.prayer")
    }

    private var dayKey: String { DayKey.key(date.startDate(in: model.timeZone).addingTimeInterval(43_200), zone: model.timeZone) }

    private func simpleRow(_ name: String, _ time: Date, symbol: String) -> some View {
        HStack {
            Label(name, systemImage: symbol)
            Spacer()
            Text(TimeText.time(time, zone: model.timeZone, settings: model.settings)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

struct PrayerRow: View {
    let prayer: Prayer
    let time: Date
    let date: CivilDate
    let isNext: Bool
    let status: PrayerStatus?
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack {
            Image(systemName: prayer.symbolName).frame(width: 26).foregroundStyle(isNext ? Theme.accent : .secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(prayer.localizedName).fontWeight(isNext ? .bold : .regular)
                if isNext { Text("prayer.next").font(.caption).foregroundStyle(Theme.accent) }
            }
            Spacer()
            Text(TimeText.time(time, zone: model.timeZone, settings: model.settings))
                .monospacedDigit().fontWeight(isNext ? .bold : .regular)
            if prayer.isObligatory && model.worshipTrackingEnabled && time <= Date() {
                Menu {
                    ForEach(PrayerStatus.allCases) { s in
                        Button(LocalizedStringKey("status.\(s.rawValue)")) { set(s) }
                    }
                    Button("status.clear", role: .destructive) { set(nil) }
                } label: {
                    Image(systemName: status?.counts == true ? "checkmark.circle.fill" : (status == .missed ? "xmark.circle" : "circle"))
                        .font(.title3)
                        .foregroundStyle(status?.counts == true ? .green : .secondary)
                }
                .accessibilityLabel(Text(L10n.t("tracker.logPrayer", prayer.localizedName)))
                .accessibilityValue(Text(status.map { L10n.t("status.\($0.rawValue)") } ?? L10n.t("status.none")))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func set(_ s: PrayerStatus?) {
        PrayerTracker(context: context, zone: model.timeZone)
            .set(prayer, on: date.startDate(in: model.timeZone).addingTimeInterval(43_200), status: s)
        Haptics.success()
    }
}

struct MonthlyTimesView: View {
    @Environment(AppModel.self) private var model
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var month = Calendar.current.component(.month, from: Date())
    @State private var useHijri = false

    private var rows: [PrayerTimes] {
        guard let loc = model.settings.location else { return [] }
        let hijri = model.settings.hijriCalendar
        if useHijri {
            let h = hijri.hijriDate(for: model.today)
            return hijri.days(ofHijriYear: h.year, month: h.month).compactMap {
                try? PrayerCalculator.calculate(date: $0.civil, coordinates: loc.coordinates,
                                                settings: model.settings.calculation, isRamadan: $0.hijri.isRamadan)
            }
        }
        return PrayerCalculator.month(year: year, month: month, coordinates: loc.coordinates,
                                      settings: model.settings.calculation,
                                      isRamadan: { hijri.hijriDate(for: $0).isRamadan })
    }

    var body: some View {
        let data = rows
        List {
            Section {
                Picker("calendar.type", selection: $useHijri) {
                    Text("calendar.gregorian").tag(false)
                    Text("calendar.hijri").tag(true)
                }
                .pickerStyle(.segmented)
                if !useHijri {
                    Stepper(value: $month, in: 1...12) {
                        Text(Calendar.current.monthSymbols[month - 1] + " \(year)")
                    }
                    Stepper(value: $year, in: 1950...2100) { Text(verbatim: "\(year)") }
                }
            }
            ForEach(data, id: \.date) { t in
                VStack(alignment: .leading, spacing: 4) {
                    Text(TimeText.gregorianDate(t.date.startDate(in: model.timeZone).addingTimeInterval(43_200),
                                                zone: model.timeZone, settings: model.settings, style: .medium)
                         + " • " + TimeText.hijri(model.settings.hijriCalendar.hijriDate(for: t.date), settings: model.settings))
                        .font(.subheadline.weight(.semibold))
                    HStack {
                        ForEach(Prayer.allCases) { p in
                            VStack {
                                Text(p.localizedName).font(.caption2).foregroundStyle(.secondary)
                                Text(TimeText.time(t.time(for: p), zone: model.timeZone, settings: model.settings))
                                    .font(.caption.monospacedDigit())
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle("prayer.monthly")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: csv(data), preview: SharePreview(L10n.t("prayer.monthly"))) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(Text("prayer.exportCSV"))
            }
        }
    }

    private func csv(_ rows: [PrayerTimes]) -> String {
        var out = "date,hijri," + Prayer.allCases.map(\.rawValue).joined(separator: ",") + "\n"
        let f = DateFormatter()
        f.timeZone = model.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        for t in rows {
            let h = model.settings.hijriCalendar.hijriDate(for: t.date)
            out += String(format: "%04d-%02d-%02d,%d-%02d-%02d,", t.date.year, t.date.month, t.date.day, h.year, h.month, h.day)
            out += Prayer.allCases.map { f.string(from: t.time(for: $0)) }.joined(separator: ",") + "\n"
        }
        return out
    }
}
