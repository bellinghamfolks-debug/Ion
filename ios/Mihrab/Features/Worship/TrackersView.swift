import SwiftUI
import SwiftData
import Charts
import PrayerKit

/// Private, optional trackers. Wording stays encouraging; nothing is shared or ranked.
struct TrackersView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @State private var day = Date()
    @State private var refresh = 0

    private var tracker: PrayerTracker { PrayerTracker(context: context, zone: model.timeZone) }
    private var dayKey: String { DayKey.key(day, zone: model.timeZone) }

    var body: some View {
        List {
            PageSection {
                DatePicker("trackers.day", selection: $day, in: ...Date(), displayedComponents: .date)
            }
            PageSection("trackers.prayers") {
                ForEach(Prayer.obligatory, id: \.self) { prayer in
                    PrayerStatusRow(prayer: prayer, status: tracker.status(prayer, dayKey: dayKey)) { status in
                        tracker.set(prayer, on: day, status: status); refresh += 1
                    }
                }
            }
            PageSection("trackers.voluntary") {
                ForEach(VoluntaryKind.allCases) { kind in
                    VoluntaryRow(kind: kind, dayKey: dayKey) { refresh += 1 }
                }
            }
            PageSection("trackers.fasting") {
                Picker("trackers.fast", selection: Binding(
                    get: { tracker.fast(dayKey: dayKey)?.kind },
                    set: { tracker.setFast(dayKey: dayKey, kind: $0); refresh += 1 })) {
                    Text("trackers.notFasting").tag(FastKind?.none)
                    ForEach(FastKind.allCases) { Text(L10n.t("fast.\($0.rawValue)")).tag(FastKind?.some($0)) }
                }
                .wrappingPickers()
            }
            PageSection("trackers.quran") {
                let pages = tracker.quranPages(dayKey: dayKey)
                LabeledContent("trackers.pagesRead", value: TimeText.number(pages, settings: model.settings))
                if model.dailyQuranGoalPages > 0 {
                    ProgressView(value: Double(min(pages, model.dailyQuranGoalPages)), total: Double(model.dailyQuranGoalPages))
                }
                Button {
                    tracker.recordReading(pages: 1, ayahs: 0, seconds: 0, at: day); refresh += 1
                } label: { Label("trackers.addPage", systemImage: "plus.circle") }
            }
        }
        .id(refresh)
        .mihrabScreen(.worship)
        .screenTitle("trackers.title")
    }
}

struct PrayerStatusRow: View {
    let prayer: Prayer
    let status: PrayerStatus?
    let set: (PrayerStatus?) -> Void

    var body: some View {
        AdaptiveStack {
            Label(prayer.localizedName, systemImage: prayer.symbolName)
            Spacer(minLength: 0)
            Menu {
                ForEach(PrayerStatus.allCases) { s in
                    Button { set(s) } label: {
                        if status == s { Label(L10n.t("status.\(s.rawValue)"), systemImage: "checkmark") } else { Text(L10n.t("status.\(s.rawValue)")) }
                    }
                }
                Button("trackers.clear", role: .destructive) { set(nil) }
            } label: {
                Text(status.map { L10n.t("status.\($0.rawValue)") } ?? L10n.t("trackers.notLogged"))
                    .foregroundStyle(status?.counts == true ? MihrabPalette.emeraldAdaptive : MihrabPalette.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: prayer.localizedName))
        .accessibilityValue(Text(verbatim: status.map { L10n.t("status.\($0.rawValue)") } ?? L10n.t("trackers.notLogged")))
    }
}

struct VoluntaryRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    let kind: VoluntaryKind
    let dayKey: String
    let changed: () -> Void

    var body: some View {
        let d = dayKey, k = kind.rawValue
        let logs = (try? context.fetch(FetchDescriptor<VoluntaryLog>(predicate: #Predicate { $0.dayKey == d && $0.kindRaw == k }))) ?? []
        let rakahs = logs.reduce(0) { $0 + $1.rakahs }
        Stepper {
            HStack {
                Text(L10n.t("voluntary.\(kind.rawValue)"))
                Spacer()
                Text(L10n.t("trackers.rakahs", rakahs)).foregroundStyle(MihrabPalette.textSecondary)
            }
        } onIncrement: {
            context.insert(VoluntaryLog(dayKey: dayKey, kind: kind, rakahs: kind == .witr ? 1 : 2)); try? context.save(); changed()
        } onDecrement: {
            if let last = logs.max(by: { $0.loggedAt < $1.loggedAt }) { context.delete(last); try? context.save(); changed() }
        }
    }
}

// MARK: - Statistics

struct StatsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @State private var range = 7

    struct DayPoint: Identifiable { let id: String; let date: Date; let prayers: Int; let pages: Int }

    var body: some View {
        let tracker = PrayerTracker(context: context, zone: model.timeZone)
        let points = tracker.history(days: range, endingAt: Date()).map {
            DayPoint(id: $0.dayKey, date: $0.date, prayers: $0.count, pages: tracker.quranPages(dayKey: $0.dayKey))
        }
        let totalPrayers = points.reduce(0) { $0 + $1.prayers }
        let totalPages = points.reduce(0) { $0 + $1.pages }
        List {
            Picker("stats.range", selection: $range) {
                Text("stats.week").tag(7); Text("stats.month").tag(30); Text("stats.quarter").tag(90)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            PageSection {
                AdaptiveStack(spacing: 12) {
                    StatTile(value: TimeText.number(tracker.streak(endingAt: Date()), settings: model.settings), label: "stats.streak")
                    StatTile(value: TimeText.number(totalPrayers, settings: model.settings), label: "stats.prayersLogged")
                    StatTile(value: TimeText.number(totalPages, settings: model.settings), label: "stats.pagesRead")
                }
            }
            PageSection("stats.prayersChart") {
                Chart(points) { p in
                    BarMark(x: .value(L10n.t("stats.day"), p.date, unit: .day), y: .value(L10n.t("stats.prayers"), p.prayers))
                        .foregroundStyle(Theme.accent)
                }
                .chartYScale(domain: 0...5)
                .frame(height: 180)
                .accessibilityLabel(Text("stats.prayersChart"))
                .accessibilityValue(Text(L10n.t("stats.chartSummary", totalPrayers, range * 5)))
            }
            PageSection("stats.quranChart") {
                Chart(points) { p in
                    LineMark(x: .value(L10n.t("stats.day"), p.date, unit: .day), y: .value(L10n.t("stats.pages"), p.pages))
                        .foregroundStyle(Theme.gold)
                }
                .frame(height: 160)
                .accessibilityLabel(Text("stats.quranChart"))
                .accessibilityValue(Text(L10n.t("stats.pagesSummary", totalPages)))
            }
            PageSection { Text(insight(points: points)).foregroundStyle(MihrabPalette.textSecondary) } header: { Text("stats.insight") }
            PageSection {
                ShareLink(item: report(points: points)) { Label("stats.exportReport", systemImage: "square.and.arrow.up") }
            } footer: { Text("stats.privacy") }
        }
        .mihrabScreen(.worship)
        .screenTitle("stats.title")
    }

    private func insight(points: [DayPoint]) -> String {
        guard !points.isEmpty else { return "" }
        let full = points.filter { $0.prayers == 5 }.count
        if full == points.count { return L10n.t("stats.insight.all") }
        if full == 0 && points.allSatisfy({ $0.prayers == 0 }) { return L10n.t("stats.insight.start") }
        return L10n.t("stats.insight.some", full, points.count)
    }

    private func report(points: [DayPoint]) -> String {
        var lines = ["date,prayers,quran_pages"]
        for p in points { lines.append("\(p.id),\(p.prayers),\(p.pages)") }
        return lines.joined(separator: "\n")
    }
}

struct StatTile: View {
    let value: String
    let label: LocalizedStringKey
    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(MihrabPalette.textSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
