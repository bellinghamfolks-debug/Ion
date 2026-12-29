import SwiftUI
import SwiftData
import PrayerKit

struct PrayerTimesView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Query private var logs: [PrayerLog]
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var dayOffset = 0

    private var date: CivilDate { model.today.adding(days: dayOffset) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                dayHeader
                VStack(spacing: 24) {
                if let times = ScheduleEngine.times(for: date, settings: model.settings) {
                    VStack(spacing: 0) {
                        if model.settings.showImsak {
                            TimelineRow(glyph: .imsak, name: L10n.t("prayer.imsak"), time: times.imsak, isNext: false, isPast: false,
                                        sky: .fajr) { EmptyView() }
                        }
                        ForEach(Prayer.allCases) { prayer in
                            let time = times.time(for: prayer)
                            PrayerRow(prayer: prayer, time: time, date: date,
                                      isNext: dayOffset == 0 && model.moment?.next == prayer && model.moment?.nextTime == time,
                                      status: logs.first { $0.dayKey == dayKey && $0.prayer == prayer.rawValue }?.status)
                        }
                    }
                    .background(MihrabPalette.surface)
                    .padding(.horizontal, -16)

                    Group {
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

                TileWall(tiles: [
                    WallTile(id: "qibla", title: L10n.t("qibla.title"), symbol: "location.north.line", route: .qibla),
                    WallTile(id: "monthly", title: L10n.t("prayer.monthly"), symbol: "calendar", route: .monthlyTimes),
                    WallTile(id: "travel", title: L10n.t("travel.title"), symbol: "airplane", route: .travel),
                    WallTile(id: "settings", title: L10n.t("prayer.settings"), symbol: "slider.horizontal.3", route: .prayerSettings),
                    WallTile(id: "alerts", title: L10n.t("notifications.title"), symbol: "bell", route: .notificationSettings),
                    WallTile(id: "ramadan", title: L10n.t("ramadan.title"), symbol: "basket", route: .ramadan),
                ]) { router.push($0) }
                .padding(.horizontal, -16)

                Text(L10n.t("prayer.methodFooter", L10n.t("method.\(model.settings.calculation.method.rawValue)"),
                            L10n.t("asr.\(model.settings.calculation.asr.rawValue)")))
                    .font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
        }
        .mihrabScreen(.prayer)
        .screenTitle("tab.prayer")
        .trackScreen("prayer")
    }

    /// The chosen day over its sky: today's sky as it is now, other days at the hour of their next prayer.
    private var dayHeader: some View {
        let sky: SkyState = {
            if dayOffset == 0 { return model.currentSky }
            return SkyModel.representative(.dhuhr)
        }()
        return ZStack {
            SkyCanvas(sky: sky, showsSkyline: !typeSize.isAccessibilitySize) // large words need the whole sky
            sky.veil.mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: typeSize.isAccessibilitySize ? 1 : 0.58), .init(color: .black.opacity(typeSize.isAccessibilitySize ? 1 : 0.2), location: 1)], startPoint: .top, endPoint: .bottom) }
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
                        .font(.subheadline)
                    if dayOffset != 0 {
                        Button("common.today") { withAnimation(.snappy) { dayOffset = 0 } }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MihrabPalette.ink)
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(Pigment.saffron.fill, in: LintelShape())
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
        .clipped()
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

    private var dayKey: String { DayKey.key(date.startDate(in: model.timeZone).addingTimeInterval(43_200), zone: model.timeZone) }

}

/// One time of the day across the page: a small arch open on its sky, the name and the hour.
struct TimelineRow<Trailing: View>: View {
    let glyph: MihrabGlyph
    let name: String
    let time: Date
    let isNext: Bool
    let isPast: Bool
    var sky: Prayer = .fajr
    @ViewBuilder var trailing: Trailing
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let s = SkyModel.representative(sky)
        HStack(spacing: 16) {
            ZStack(alignment: .bottom) {
                MihrabArch(crown: 0.8).fill(LinearGradient(colors: [s.zenith.color, s.horizon.color], startPoint: .top, endPoint: .bottom))
                GlyphView(glyph, size: 20, weight: isNext ? 1.3 : 1.05).foregroundStyle(.white).padding(.bottom, 7)
                MihrabArch(crown: 0.8).stroke(isNext ? MihrabPalette.gold : MihrabPalette.hairline, lineWidth: isNext ? 2.4 : 1)
            }
            .frame(width: 40, height: 54)
            .accessibilityHidden(true)
            AdaptiveStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(isNext ? Theme.display(25, weight: .bold) : Theme.display(20, weight: .medium))
                    if isNext {
                        Text(timerInterval: Date()...max(Date(), time), countsDown: true)
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                    }
                }
                Spacer(minLength: 4)
                Text(TimeText.time(time, zone: model.timeZone, settings: model.settings))
                    .font((isNext ? Font.title2.weight(.bold) : Font.title3).monospacedDigit())
            }
            trailing
        }
        .foregroundStyle(isNext ? MihrabPalette.ink : MihrabPalette.textPrimary)
        .padding(.horizontal, 18).padding(.vertical, 11)
        .background { if isNext { Pigment.saffron.fill } }
        .overlay(alignment: .bottom) { if !isNext { Rectangle().fill(MihrabPalette.hairline).frame(height: 1).padding(.leading, 74) } }
        .opacity(isPast && !isNext ? 0.7 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isNext ? .isSelected : [])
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
        TimelineRow(glyph: prayer.glyph, name: prayer.localizedName, time: time, isNext: isNext, isPast: time < Date(), sky: prayer) {
            if prayer.isObligatory && model.worshipTrackingEnabled && time <= Date() {
                Menu {
                    ForEach(PrayerStatus.allCases) { s in
                        Button(L10n.t("status.\(s.rawValue)")) { set(s) }
                    }
                    Button("status.clear", role: .destructive) { set(nil) }
                } label: {
                    ZStack {
                        StarPolygon(points: 8, innerRatio: 0.765).stroke(isNext ? MihrabPalette.ink : Pigment.green.text, lineWidth: 1.6)
                        if status?.counts == true {
                            StarPolygon(points: 8, innerRatio: 0.765).fill(Pigment.green.fill)
                            Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(.white)
                        } else if status == .missed {
                            Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(MihrabPalette.redAdaptive)
                        }
                    }
                    .frame(width: 32, height: 32).frame(width: 44, height: 44).contentShape(Rectangle())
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
    @Environment(\.dynamicTypeSize) private var typeSize
    // Saudi settings make the Hijri calendar the current one; this table is Gregorian.
    private static let gregorian: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: L10n.languageCode)
        return c
    }()
    @State private var year = Self.gregorian.component(.year, from: Date())
    @State private var month = Self.gregorian.component(.month, from: Date())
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
            PageSection {
                Picker("calendar.type", selection: $useHijri) {
                    Text("calendar.gregorian").tag(false)
                    Text("calendar.hijri").tag(true)
                }
                .pickerStyle(.segmented)
                if !useHijri {
                    Stepper(value: $month, in: 1...12) {
                        Text(Self.gregorian.standaloneMonthSymbols[month - 1] + " " + TimeText.number(year, settings: model.settings))
                    }
                    Stepper(value: $year, in: 1950...2100) { Text(TimeText.number(year, settings: model.settings)) }
                }
            }
            PageSection {
              ForEach(data, id: \.date) { t in
                VStack(alignment: .leading, spacing: 4) {
                    Text(TimeText.gregorianDate(t.date.startDate(in: model.timeZone).addingTimeInterval(43_200),
                                                zone: model.timeZone, settings: model.settings, style: .medium)
                         + " • " + TimeText.hijri(model.settings.hijriCalendar.hijriDate(for: t.date), settings: model.settings))
                        .font(.subheadline.weight(.semibold))
                    if typeSize.isAccessibilitySize {
                        ForEach(Prayer.allCases) { p in
                            LabeledContent(p.localizedName, value: TimeText.time(t.time(for: p), zone: model.timeZone, settings: model.settings))
                        }
                    } else {
                      HStack {
                        ForEach(Prayer.allCases) { p in
                            VStack {
                                Text(p.localizedName).font(.caption2).foregroundStyle(MihrabPalette.textSecondary)
                                Text(TimeText.time(t.time(for: p), zone: model.timeZone, settings: model.settings))
                                    .font(.caption.monospacedDigit())
                            }
                            .frame(maxWidth: .infinity)
                        }
                      }
                    }
                }
                .accessibilityElement(children: .combine)
              }
            }
        }
        .mihrabScreen(.prayer)
        .screenTitle("prayer.monthly")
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
