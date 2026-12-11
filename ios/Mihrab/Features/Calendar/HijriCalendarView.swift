import SwiftUI
import PrayerKit

/// Hijri month grid with the matching Gregorian dates and the month's occasions.
struct HijriCalendarView: View {
    @Environment(AppModel.self) private var model
    @State private var year = 0
    @State private var month = 0

    var body: some View {
        let cal = model.settings.hijriCalendar
        let days = year > 0 ? cal.days(ofHijriYear: year, month: month) : []
        let occasions = year > 0 ? IslamicOccasions.occasions(inHijriYear: year, calendar: cal).filter { $0.hijri.month == month } : []
        ScrollView {
            VStack(spacing: Theme.spacing) {
                HStack {
                    Button { step(-1) } label: { Image(systemName: "chevron.backward") }
                        .accessibilityLabel(Text("calendar.previousMonth"))
                    Spacer()
                    VStack {
                        Text(verbatim: "\(HijriCalendar.monthName(month, arabic: L10n.isArabic)) \(TimeText.number(year, settings: model.settings))")
                            .font(.title2.bold())
                        if let f = days.first?.civil, let l = days.last?.civil {
                            Text(verbatim: "\(gregorian(f, style: .medium)) – \(gregorian(l, style: .medium))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { step(1) } label: { Image(systemName: "chevron.forward") }
                        .accessibilityLabel(Text("calendar.nextMonth"))
                }
                .font(.title3)

                grid(days: days, occasions: occasions)

                if !occasions.isEmpty {
                    Card {
                        SectionTitle(key: "calendar.occasions", systemImage: "star")
                        ForEach(occasions) { o in
                            HStack {
                                Text(L10n.t("occasion.\(o.kind.rawValue)"))
                                Spacer()
                                Text(gregorian(o.civil, style: .medium)).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                Card {
                    Text("calendar.adjustmentNote").font(.footnote).foregroundStyle(.secondary)
                    NavigationLink(value: Route.prayerSettings) { Text("calendar.adjust") }
                }
            }
            .padding()
        }
        .mihrabScreen(.more)
        .navigationTitle("calendar.title")
        .trackScreen("calendar")
        .onAppear {
            if year == 0 { let h = model.hijriToday; year = h.year; month = h.month }
        }
    }

    private func grid(days: [(hijri: HijriDate, civil: CivilDate)], occasions: [IslamicOccasion]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        let firstWeekday = days.first.map { weekday($0.civil) } ?? 1
        let blanks = (firstWeekday - Calendar.current.firstWeekday + 7) % 7
        let today = model.today
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach((0..<7).map { "w\($0)" }, id: \.self) { key in
                let i = Int(key.dropFirst())!
                Text(weekdaySymbol((Calendar.current.firstWeekday - 1 + i) % 7))
                    .font(.caption.bold()).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            ForEach((0..<blanks).map { "b\($0)" }, id: \.self) { _ in Color.clear.frame(height: 44).accessibilityHidden(true) }
            ForEach(days.indices.map { "d\($0)" }, id: \.self) { key in
                let d = days[Int(key.dropFirst())!]
                let isToday = d.civil == today
                let marked = occasions.contains { $0.civil == d.civil }
                VStack(spacing: 2) {
                    // The moon as it is on this night of the month.
                    MoonPhase(day: d.hijri.day).frame(width: 10, height: 10)
                    Text(TimeText.number(d.hijri.day, settings: model.settings))
                        .font(.system(.body, design: .serif).weight(.semibold))
                        .foregroundStyle(isToday ? MihrabPalette.ink : MihrabPalette.textPrimary)
                    Text(TimeText.number(d.civil.day, settings: model.settings)).font(.caption2)
                        .foregroundStyle(isToday ? MihrabPalette.ink.opacity(0.7) : MihrabPalette.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 58)
                .background {
                    if isToday {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(MihrabPalette.goldLeaf)
                            .shadow(color: MihrabPalette.gold.opacity(0.45), radius: 5, y: 2)
                    } else if marked {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(MihrabPalette.gold.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.5), lineWidth: 0.7))
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(MihrabPalette.surface)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(TimeText.hijri(d.hijri, settings: model.settings)), \(gregorian(d.civil, style: .full))"
                                         + (isToday ? ", " + L10n.t("calendar.today") : "")))
            }
        }
    }

    private func step(_ delta: Int) {
        month += delta
        if month < 1 { month = 12; year -= 1 }
        if month > 12 { month = 1; year += 1 }
    }

    private func weekday(_ c: CivilDate) -> Int {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .gmt
        return cal.component(.weekday, from: c.startDate(in: .gmt))
    }

    private func weekdaySymbol(_ index0: Int) -> String {
        let f = DateFormatter(); f.locale = TimeText.locale(for: model.settings)
        return f.veryShortWeekdaySymbols[index0]
    }

    private func gregorian(_ c: CivilDate, style: DateFormatter.Style) -> String {
        TimeText.gregorianDate(c.startDate(in: .gmt), zone: .gmt, settings: model.settings, style: style)
    }
}


/// A tiny moon in its phase for a day of the Hijri month (waxing lit on the right).
struct MoonPhase: View {
    let day: Int
    var body: some View {
        let illumination = (1 - cos(2 * Double.pi * Double(day) / 29.53)) / 2
        Canvas { ctx, size in
            let r = CGRect(origin: .zero, size: size)
            ctx.fill(Path(ellipseIn: r), with: .color(MihrabPalette.gold.opacity(0.18)))
            let waxing = day <= 15
            let shift = size.width * CGFloat(illumination) * 2
            let lit = Path(ellipseIn: r).subtracting(Path(ellipseIn: r.offsetBy(dx: waxing ? -shift : shift, dy: 0)))
            ctx.fill(illumination > 0.97 ? Path(ellipseIn: r) : lit, with: .color(MihrabPalette.goldAdaptive))
        }
        .accessibilityHidden(true)
    }
}
