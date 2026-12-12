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
        ScrollView {
            VStack(spacing: 18) {
                dayHeader
                if let times = ScheduleEngine.times(for: date, settings: model.settings) {
                    VStack(spacing: 0) {
                        if model.settings.showImsak {
                            TimelineRow(glyph: .imsak, name: L10n.t("prayer.imsak"), time: times.imsak, isNext: false, isPast: false,
                                        isFirst: true, isLast: false) { EmptyView() }
                        }
                        ForEach(Array(Prayer.allCases.enumerated()), id: \.element) { index, prayer in
                            let time = times.time(for: prayer)
                            PrayerRow(prayer: prayer, time: time, date: date,
                                      isNext: dayOffset == 0 && model.moment?.next == prayer && model.moment?.nextTime == time,
                                      isFirst: index == 0 && !model.settings.showImsak, isLast: index == Prayer.allCases.count - 1,
                                      status: logs.first { $0.dayKey == dayKey && $0.prayer == prayer.rawValue }?.status)
                        }
                    }
                    .padding(.vertical, 8)
                    .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))

                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(key: "prayer.section.night", systemImage: "moon.stars")
                            nightRow(.midnight, L10n.t("prayer.midnight"), times.midnight)
                            nightRow(.lastThird, L10n.t("prayer.lastThird"), times.lastThird)
                            nightRow(.isha, L10n.t("prayer.tahajjud"), times.lastThird)
                        }
                    }
                    if times.usedHighLatitudeEstimate {
                        Label("home.highLatitudeNote", systemImage: "info.circle").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    }
                    let adjustments = model.settings.calculation.adjustments
                    if !adjustments.isZero {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Label(L10n.t("prayer.adjusted", adjustments.summary), systemImage: "slider.horizontal.3")
                                    .font(.callout)
                                Button("prayer.adjusted.reset") {
                                    model.settings.calculation.adjustments = PrayerAdjustments()
                                    if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(L10n.t("prayer.adjusted.done")) }
                                }
                                .font(.callout.weight(.semibold))
                                .frame(minHeight: 44)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } else {
                    Card {
                        MessageStateView(systemImage: "location.slash", title: "home.noLocation.title",
                                         message: "home.noLocation.body", actionTitle: "home.noLocation.action") {
                            router.push(.settings)
                        }
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    tile("qibla.title", symbol: "location.north.line", route: .qibla)
                    tile("prayer.monthly", symbol: "calendar", route: .monthlyTimes)
                    tile("prayer.settings", symbol: "slider.horizontal.3", route: .prayerSettings)
                    tile("notifications.title", symbol: "bell", route: .notificationSettings)
                }

                Text(L10n.t("prayer.methodFooter", L10n.t("method.\(model.settings.calculation.method.rawValue)"),
                            L10n.t("asr.\(model.settings.calculation.asr.rawValue)")))
                    .font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
        }
        .mihrabScreen(.prayer)
        .navigationTitle("tab.prayer")
        .trackScreen("prayer")
    }

    /// The chosen day over its sky: today's sky as it is now, other days at the hour of their next prayer.
    private var dayHeader: some View {
        let sky: SkyState = {
            if dayOffset == 0 { return model.currentSky }
            return SkyModel.representative(.dhuhr)
        }()
        return ZStack {
            SkyCanvas(sky: sky, showsSkyline: true)
            LinearGradient(colors: [.black.opacity(sky.prefersLightContent ? 0.25 : 0), .clear], startPoint: .top, endPoint: .bottom)
            HStack {
                Button { withAnimation(.snappy) { dayOffset -= 1 } } label: {
                    Image(systemName: "chevron.backward").font(.headline).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("common.previousDay"))
                Spacer(minLength: 0)
                VStack(spacing: 4) {
                    Text(TimeText.gregorianDate(date.startDate(in: model.timeZone).addingTimeInterval(43_200),
                                                zone: model.timeZone, settings: model.settings, style: .full))
                        .font(Theme.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(TimeText.hijri(model.settings.hijriCalendar.hijriDate(for: date), settings: model.settings))
                        .font(.subheadline).opacity(0.85)
                    if dayOffset != 0 {
                        Button("common.today") { withAnimation(.snappy) { dayOffset = 0 } }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .multilineTextAlignment(.center)
                .layoutPriority(1)
                .accessibilityElement(children: .contain)
                Spacer(minLength: 0)
                Button { withAnimation(.snappy) { dayOffset += 1 } } label: {
                    Image(systemName: "chevron.forward").font(.headline).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("common.nextDay"))
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 34)
            .foregroundStyle(sky.foreground)
        }
        .frame(minHeight: 170)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.4), lineWidth: 0.75))
        .contentTransition(.opacity)
    }

    private func nightRow(_ glyph: MihrabGlyph, _ name: String, _ time: Date) -> some View {
        HStack(spacing: 12) {
            GlyphView(glyph, size: 20).foregroundStyle(MihrabPalette.lapisAdaptive)
            Text(name)
            Spacer()
            Text(TimeText.time(time, zone: model.timeZone, settings: model.settings)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func tile(_ key: LocalizedStringKey, symbol: String, route: Route) -> some View {
        Button { Haptics.tap(); router.push(route) } label: {
            HStack(spacing: 10) {
                Medallion(systemName: symbol, tint: MihrabPalette.lapisAdaptive, size: 38)
                Text(key).font(.subheadline.weight(.medium)).foregroundStyle(MihrabPalette.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
        }
        .buttonStyle(TileButtonStyle())
    }

    private var dayKey: String { DayKey.key(date.startDate(in: model.timeZone).addingTimeInterval(43_200), zone: model.timeZone) }

}

/// A point on the day's timeline: a medallion on a gold thread, the prayer and its time.
struct TimelineRow<Trailing: View>: View {
    let glyph: MihrabGlyph
    let name: String
    let time: Date
    let isNext: Bool
    let isPast: Bool
    let isFirst: Bool
    let isLast: Bool
    @ViewBuilder var trailing: Trailing
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                VStack(spacing: 0) {
                    Rectangle().fill(isFirst ? .clear : MihrabPalette.gold.opacity(0.4)).frame(width: 1.2)
                    Rectangle().fill(isLast ? .clear : MihrabPalette.gold.opacity(0.4)).frame(width: 1.2)
                }
                ZStack {
                    StarPolygon(points: 8, innerRatio: 0.86)
                        .fill(isNext ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.surfaceRaised))
                    StarPolygon(points: 8, innerRatio: 0.86).stroke(MihrabPalette.gold.opacity(isNext ? 1 : 0.5), lineWidth: 0.9)
                    GlyphView(glyph, size: 19, weight: isNext ? 1.2 : 1)
                        .foregroundStyle(isNext ? MihrabPalette.ink : MihrabPalette.lapisAdaptive)
                }
                .frame(width: 40, height: 40)
                .shadow(color: isNext ? MihrabPalette.gold.opacity(0.5) : .clear, radius: 6)
            }
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(isNext ? Theme.headline : .body)
                if isNext {
                    Text(timerInterval: Date()...max(Date(), time), countsDown: true)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            Spacer()
            Text(TimeText.time(time, zone: model.timeZone, settings: model.settings))
                .font(isNext ? Theme.display(20).monospacedDigit() : .body.monospacedDigit())
            trailing
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 58)
        .opacity(isPast && !isNext ? 0.62 : 1)
        .background {
            if isNext {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MihrabPalette.gold.opacity(0.10)).padding(.horizontal, 6)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isNext ? .isSelected : [])
    }
}

struct PrayerRow: View {
    let prayer: Prayer
    let time: Date
    let date: CivilDate
    let isNext: Bool
    var isFirst = false
    var isLast = false
    let status: PrayerStatus?
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context

    var body: some View {
        TimelineRow(glyph: prayer.glyph, name: prayer.localizedName, time: time, isNext: isNext, isPast: time < Date(),
                    isFirst: isFirst, isLast: isLast) {
            if prayer.isObligatory && model.worshipTrackingEnabled && time <= Date() {
                Menu {
                    ForEach(PrayerStatus.allCases) { s in
                        Button(L10n.t("status.\(s.rawValue)")) { set(s) }
                    }
                    Button("status.clear", role: .destructive) { set(nil) }
                } label: {
                    ZStack {
                        Circle().strokeBorder(status?.counts == true ? MihrabPalette.emeraldAdaptive : MihrabPalette.hairline, lineWidth: 1.4)
                        if status?.counts == true {
                            Circle().fill(MihrabPalette.emeraldAdaptive).padding(3)
                            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                        } else if status == .missed {
                            Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(MihrabPalette.terracotta)
                        }
                    }
                    .frame(width: 28, height: 28)
                }
                .accessibilityLabel(Text(L10n.t("tracker.logPrayer", prayer.localizedName)))
                .accessibilityValue(Text(status.map { L10n.t("status.\($0.rawValue)") } ?? L10n.t("status.none")))
            }
        }
    }

    private func set(_ s: PrayerStatus?) {
        PrayerTracker(context: context, zone: model.timeZone)
            .set(prayer, on: date.startDate(in: model.timeZone).addingTimeInterval(43_200), status: s)
        MisbahaFeedback.shared.done()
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
        .mihrabScreen(.prayer)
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
