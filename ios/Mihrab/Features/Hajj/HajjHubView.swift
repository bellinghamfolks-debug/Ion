import SwiftUI
import PrayerKit

/// Hajj and umrah: the guides, the counters, the ten days, the sacrifice and travel, all offline.
struct HajjHubView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let cal = model.settings.hijriCalendar
        let h = model.hijriToday
        // The hajj season ahead, or the one going on (until the last day of Tashriq).
        let year = h.month == 12 && h.day > 13 ? h.year + 1 : h.year
        let arafah = cal.civilDate(for: HijriDate(year: year, month: 12, day: 9))
        List {
            PageSection {
                HajjHeader(daysToArafah: arafah.map { days(model.today, $0) })
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            PageSection("hajj.guides") {
                link("umrah", symbol: "building.columns.fill")
                link("hajj", symbol: "moon.haze")
                NavigationLink(value: Route.ritualCounter(.tawaf)) { MihrabListLabel("hajj.tawafCounter", systemImage: "circle.dotted") }
                NavigationLink(value: Route.ritualCounter(.sai)) { MihrabListLabel("hajj.saiCounter", systemImage: "arrow.left.arrow.right") }
                NavigationLink(value: Route.duas("hajj")) { MihrabListLabel("hajj.duas", systemImage: "hands.sparkles") }
            }
            PageSection("hajj.season") {
                link("tenDays", symbol: "calendar")
                link("udhiyah", symbol: "basket")
                link("eidAdha", symbol: "sparkles")
                ForEach(dates(cal, year: year), id: \.0) { key, date in
                    LabeledContent(L10n.t(key), value: TimeText.gregorianDate(date.startDate(in: .gmt), zone: .gmt, settings: model.settings, style: .medium))
                }
                Text("ramadan.dateNote").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }
            PageSection("travel.title") {
                NavigationLink(value: Route.travel) { MihrabListLabel("travel.title", systemImage: "airplane") }
                NavigationLink(value: Route.duas("travel")) { MihrabListLabel("duas.travel", systemImage: "hand.raised") }
            }
        }
        .mihrabScreen(.more)
        .screenTitle("hajj.title")
        .trackScreen("hajj")
    }

    @ViewBuilder
    private func link(_ id: String, symbol: String) -> some View {
        if let guide = ContentRepository.guide(id) {
            NavigationLink(value: Route.guide(id)) { MihrabRowLabel(title: guide.title.text, systemImage: symbol) }
        }
    }

    private func dates(_ cal: HijriCalendar, year: Int) -> [(String, CivilDate)] {
        [("occasion.dayOfTarwiyah", 8), ("occasion.dayOfArafah", 9), ("occasion.eidAlAdha", 10)].compactMap { key, day in
            cal.civilDate(for: HijriDate(year: year, month: 12, day: day)).map { (key, $0) }
        }
    }

    private func days(_ a: CivilDate, _ b: CivilDate) -> Int {
        Int((b.startDate(in: .gmt).timeIntervalSince(a.startDate(in: .gmt)) / 86_400).rounded())
    }
}

/// The Ka'bah under the stars with the pilgrims' circles around it.
struct HajjHeader: View {
    let daysToArafah: Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Very large words get their own room under the picture.
        if typeSize.isAccessibilitySize, daysToArafah != nil {
            VStack(spacing: 14) { picture(EmptyView()); count }
                .accessibilityElement(children: .combine)
        } else {
            picture(count).accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var count: some View {
        if let d = daysToArafah {
            Text(d > 0 ? L10n.t("hajj.daysToArafah", d) : L10n.t("hajj.seasonNow"))
                .font(Theme.headline).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func picture(_ words: some View) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [MihrabPalette.night, Color(rgb: 0x2A2450), Color(rgb: 0x7A4A3A)], startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height * 0.62)
                for i in 1...7 {
                    let w = 90 + CGFloat(i) * 42
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - w / 2, y: c.y - w * 0.16, width: w, height: w * 0.32)),
                               with: .color(MihrabPalette.goldLight.opacity(0.5 - Double(i) * 0.055)), lineWidth: 1.2)
                }
            }
            GlyphView(.kaaba, size: 76, weight: 1.1).foregroundStyle(MihrabPalette.goldLight)
                .padding(18).background(Circle().fill(MihrabPalette.night.opacity(0.75)))
                .offset(y: -62)
            words.foregroundStyle(MihrabPalette.ivory).padding(.bottom, 14).padding(.horizontal)
        }
        .frame(minHeight: 220)
        .clipShape(TileShape(notch: 14))
        .overlay(TileShape(notch: 14).strokeBorder(MihrabPalette.gold.opacity(0.5), lineWidth: 0.8))
    }
}
