import SwiftUI
import SwiftData
import PrayerKit

/// A step-by-step guide or a daily programme: each item is ticked, with its dua, ayah, source and counter.
struct GuideView: View {
    @Environment(AppModel.self) private var model
    let guideID: String

    var body: some View {
        if let guide = ContentRepository.guide(guideID) {
            List { GuideSections(guide: guide) }
                .mihrabScreen(guide.kids == true ? .worship : .more)
                .navigationTitle(Text(verbatim: guide.title.text))
                .trackScreen("guide_\(guide.id)")
        } else {
            MessageStateView(systemImage: "exclamationmark.triangle", title: "common.notFound", message: "common.notFoundBody")
        }
    }
}

/// The guide's sections, for use inside any list.
struct GuideSections: View {
    let guide: Guide
    var showsIntro = true
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query private var logs: [RoutineLog]
    @State private var confirmReset = false

    init(guide: Guide, showsIntro: Bool = true) {
        self.guide = guide
        self.showsIntro = showsIntro
        let id = guide.id
        _logs = Query(filter: #Predicate<RoutineLog> { $0.guide == id })
    }

    var body: some View {
        let key = model.routineKey(for: guide.checklist)
        let done = logs.first { $0.dayKey == key }?.items ?? []
        let items = guide.tickableItems
        if showsIntro {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    if let intro = guide.intro { Text(verbatim: intro.text).font(.callout) }
                    if guide.checklist != .none {
                        let n = items.filter { done.contains($0.id) }.count
                        GoldProgressBar(value: Double(n) / Double(max(1, items.count)), height: 8).accessibilityHidden(true)
                        Text(L10n.t("guide.progress", n, items.count)).font(.subheadline.weight(.semibold)).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        ForEach(guide.sections) { section in
            Section {
                ForEach(section.items) { item in
                    GuideItemRow(item: item, tickable: section.isTickable && guide.checklist != .none, done: done.contains(item.id)) {
                        toggle(item.id, key: key)
                    }
                }
            } header: { Text(verbatim: section.title.text) }
        }
        if let notice = guide.notice {
            Section { Label { Text(verbatim: notice.text) } icon: { Image(systemName: "info.circle") }.font(.footnote).foregroundStyle(MihrabPalette.textSecondary) }
        }
        if guide.checklist == .once, !done.isEmpty {
            Section {
                Button { confirmReset = true } label: { Label("guide.startOver", systemImage: "arrow.counterclockwise") }
                    .alert("guide.startOver.confirm", isPresented: $confirmReset) {
                        Button("guide.startOver", role: .destructive) { for l in logs where l.dayKey == key { l.items = [] } }
                        Button("common.cancel", role: .cancel) {}
                    }
            }
        }
    }

    private func toggle(_ id: String, key: String) {
        let log = logs.first { $0.dayKey == key } ?? {
            let new = RoutineLog(dayKey: key, guide: guide.id)
            context.insert(new)
            return new
        }()
        var items = log.items
        let added = items.insert(id).inserted
        if !added { items.remove(id) }
        log.items = items
        try? context.save()
        let all = guide.tickableItems.map(\.id)
        if added, Set(all).isSubset(of: items) { MisbahaFeedback.shared.goalComplete() }
        else if added { MisbahaFeedback.shared.done() }
        else { Haptics.tap() }
    }
}

extension AppModel {
    /// Where today's ticks are kept: a night belongs to the evening it began with and ends at Fajr.
    func routineKey(for checklist: Guide.Checklist) -> String {
        switch checklist {
        case .once, .none: return ""
        case .daily: return DayKey.key(now, zone: timeZone)
        case .nightly:
            let beforeFajr = moment.map { now < $0.today.fajr } ?? false
            return DayKey.key(beforeFajr ? now.addingTimeInterval(-86_400) : now, zone: timeZone)
        }
    }
}

struct GuideItemRow: View {
    let item: Guide.Item
    let tickable: Bool
    let done: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if tickable {
                Button(action: toggle) { header }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: spoken))
                    .accessibilityValue(Text(done ? "guide.done" : "guide.notDone"))
                    .accessibilityHint(Text("guide.tickHint"))
                    .accessibilityAddTraits(.isButton)
            } else {
                header.accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: spoken))
            }
            if let ref = item.quran { GuideAyah(ref: ref) }
            ForEach(item.duas ?? [], id: \.self) { GuideDua(id: $0) }
            if let kind = item.counter.flatMap(RitualCounter.Kind.init(rawValue:)) {
                NavigationLink(value: Route.ritualCounter(kind)) {
                    Label(kind == .tawaf ? "hajj.openTawafCounter" : "hajj.openSaiCounter", systemImage: "circle.dotted")
                        .font(.callout.weight(.semibold))
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var spoken: String { [item.title.text, item.body?.text, item.source?.text].compactMap { $0 }.joined(separator: ". ") }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            if tickable { TickMark(done: done) }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: item.title.text).font(.body.weight(.semibold)).foregroundStyle(MihrabPalette.textPrimary)
                if let body = item.body { Text(verbatim: body.text).font(.subheadline).foregroundStyle(MihrabPalette.textSecondary) }
                if let source = item.source { Text(verbatim: source.text).font(.caption).foregroundStyle(MihrabPalette.goldAdaptive) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// An eight-pointed star that fills with gold when the item is done.
struct TickMark: View {
    let done: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            StarPolygon(points: 8, innerRatio: 0.8).fill(done ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(Color.clear))
            StarPolygon(points: 8, innerRatio: 0.8).stroke(MihrabPalette.goldAdaptive, lineWidth: 1.4)
            if done { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(MihrabPalette.ink) }
        }
        .frame(width: 30, height: 30)
        .scaleEffect(done && !reduceMotion ? 1.06 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.55), value: done)
        .accessibilityHidden(true)
    }
}

private struct GuideAyah: View {
    @Environment(AppModel.self) private var model
    let ref: QuranRef

    var body: some View {
        if let text = model.text(of: ref, spoken: false) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "﴿\(text)﴾").font(FontRegistry.quran(scale: 0.75)).lineSpacing(8)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .rightToLeft)
                    .accessibilityLabel(Text(verbatim: model.text(of: ref, spoken: true) ?? text))
                Text(verbatim: "\(model.content.quran?.surahs.first { $0.id == ref.surah }?.localizedName ?? "") \(ref.surah):\(ref.from)" + (ref.to > ref.from ? "-\(ref.to)" : ""))
                    .font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }
        }
    }
}

struct GuideDua: View {
    @Environment(AppModel.self) private var model
    let id: String

    var body: some View {
        if let item = model.repository.dhikr(id) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: model.arabicText(of: item)).font(.title3).lineSpacing(8)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .rightToLeft)
                    .accessibilityLabel(Text(verbatim: model.spokenText(of: item)))
                if !L10n.isArabic, let m = item.meaningEn { Text(verbatim: m).font(.footnote).foregroundStyle(MihrabPalette.textSecondary) }
                Text(verbatim: item.source).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }
            .padding(12)
            .background(MihrabPalette.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
