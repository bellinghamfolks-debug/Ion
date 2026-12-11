import SwiftUI
import SwiftData
import PrayerKit

/// Worship center: adhkar, duas, tasbeeh and the optional private trackers.
struct WorshipView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context

    var body: some View {
        List {
            Section("worship.adhkar") {
                ForEach(model.repository.adhkar.categories) { c in
                    NavigationLink(value: Route.adhkar(c.id)) { Label(L10n.t(c.titleKey), systemImage: c.symbol) }
                }
            }
            Section("worship.duas") {
                ForEach(model.repository.duas.categories) { c in
                    NavigationLink(value: Route.duas(c.id)) { Label(L10n.t(c.titleKey), systemImage: c.symbol) }
                }
            }
            Section("worship.tools") {
                NavigationLink(value: Route.tasbeeh) { Label("tasbeeh.title", systemImage: "circle.grid.cross") }
                NavigationLink(value: Route.khatma) { Label("khatma.title", systemImage: "flag.checkered") }
                NavigationLink(value: Route.zakat) { Label("zakat.title", systemImage: "banknote") }
            }
            Section {
                if model.worshipTrackingEnabled {
                    NavigationLink(value: Route.trackers) { Label("trackers.title", systemImage: "checklist") }
                    NavigationLink(value: Route.stats) { Label("stats.title", systemImage: "chart.bar") }
                } else {
                    Toggle("trackers.enable", isOn: Binding(get: { model.worshipTrackingEnabled }, set: { model.worshipTrackingEnabled = $0 }))
                }
            } header: { Text("worship.tracking") } footer: { Text("worship.trackingPrivacy") }
            if model.repository.adhkar.reviewStatus != "approved" {
                Section { Text("worship.reviewNotice").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("tab.worship")
    }
}

/// A category of adhkar or duas with per-item counters that remember today's progress.
struct DhikrListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    let categoryID: String
    @State private var counts: [String: Int] = [:]

    var body: some View {
        let category = model.repository.category(categoryID)
        List {
            if let category {
                let done = category.items.filter { (counts[$0.id] ?? 0) >= $0.repeatCount }.count
                Section {
                    ProgressView(value: Double(done), total: Double(max(1, category.items.count))) {
                        Text(L10n.t("adhkar.progress", done, category.items.count)).font(.subheadline)
                    }
                }
                ForEach(category.items) { item in
                    DhikrCard(item: item, count: counts[item.id] ?? 0) { increment(item) } reset: {
                        counts[item.id] = 0
                    }
                    .listRowSeparator(.hidden)
                }
            } else {
                MessageStateView(systemImage: "exclamationmark.triangle", title: "common.notFound", message: "common.notFoundBody")
            }
        }
        .listStyle(.plain)
        .navigationTitle(category.map { L10n.t($0.titleKey) } ?? "")
        .onAppear(perform: loadCounts)
    }

    private var tracker: PrayerTracker { PrayerTracker(context: context, zone: model.timeZone) }

    private func loadCounts() {
        guard let category = model.repository.category(categoryID) else { return }
        let key = DayKey.key(Date(), zone: model.timeZone)
        for item in category.items { counts[item.id] = tracker.dhikrCount(dayKey: key, id: item.id) }
    }

    private func increment(_ item: DhikrItem) {
        let current = counts[item.id] ?? 0
        guard current < item.repeatCount else { return }
        counts[item.id] = current + 1
        if model.worshipTrackingEnabled { tracker.addDhikr(id: item.id, count: 1) }
        if current + 1 == item.repeatCount { Haptics.success() } else { Haptics.tap() }
    }
}

struct DhikrCard: View {
    @Environment(AppModel.self) private var model
    let item: DhikrItem
    let count: Int
    let tap: () -> Void
    let reset: () -> Void

    var body: some View {
        let finished = count >= item.repeatCount
        VStack(alignment: .leading, spacing: 10) {
            Text(arabicText)
                .font(item.type == .quran ? FontRegistry.quran(scale: 0.85) : .title3)
                .lineSpacing(8)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .rightToLeft)
            if !L10n.isArabic, let m = item.meaningEn { Text(m).font(.subheadline).foregroundStyle(.secondary) }
            HStack {
                Text(item.source).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(action: tap) {
                    Text(verbatim: "\(TimeText.number(count, settings: model.settings)) / \(TimeText.number(item.repeatCount, settings: model.settings))")
                        .font(.headline.monospacedDigit())
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(finished ? Color.green.opacity(0.2) : Theme.accent.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.t("adhkar.counterA11y", count, item.repeatCount)))
                .accessibilityHint(Text("adhkar.counterHint"))
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .opacity(finished ? 0.6 : 1)
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .contextMenu {
            Button("common.reset", action: reset)
            Button("common.copy") { UIPasteboard.general.string = arabicText }
        }
        .accessibilityElement(children: .contain)
    }

    /// Quranic adhkar are read from the verified Quran database, never retyped.
    private var arabicText: String {
        if item.type == .quran, let ref = item.quran, let store = model.content.quran {
            let verses = (ref.from...ref.to).compactMap { store.ayah(surah: ref.surah, number: $0, style: model.quranTextStyle) }
            if verses.count == ref.to - ref.from + 1 {
                return verses.map { "\($0.text) \(AyahRow.marker($0.number))" }.joined(separator: " ")
            }
            return L10n.t("adhkar.quranUnavailable", ref.surah, ref.from)
        }
        return item.text ?? ""
    }
}

// MARK: - Tasbeeh

struct TasbeehView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<DhikrGoal> { $0.isActive }, sort: \DhikrGoal.createdAt) private var goals: [DhikrGoal]
    @AppStorage("tasbeeh.phrase") private var phrase = "سُبْحَانَ ٱللَّهِ"
    @AppStorage("tasbeeh.target") private var target = 33
    @AppStorage("tasbeeh.count") private var count = 0
    @State private var showGoal = false

    private let phrases = ["سُبْحَانَ ٱللَّهِ", "ٱلْحَمْدُ لِلَّهِ", "ٱللَّهُ أَكْبَرُ", "لَا إِلَٰهَ إِلَّا ٱللَّهُ",
                           "أَسْتَغْفِرُ ٱللَّهَ", "سُبْحَانَ ٱللَّهِ وَبِحَمْدِهِ", "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِٱللَّهِ",
                           "ٱللَّهُمَّ صَلِّ عَلَىٰ مُحَمَّدٍ"]

    var body: some View {
        VStack(spacing: 24) {
            Picker("tasbeeh.phrase", selection: $phrase) {
                ForEach(phrases, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
            Text(phrase).font(.title.bold()).multilineTextAlignment(.center)
            Button(action: increment) {
                ZStack {
                    ProgressRing(progress: target > 0 ? Double(count % max(1, target)) / Double(target) : 0, lineWidth: 14)
                    VStack {
                        Text(TimeText.number(count, settings: model.settings)).font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                        if target > 0 {
                            Text(L10n.t("tasbeeh.rounds", count / max(1, target), target)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 260, height: 260)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.t("tasbeeh.a11yCount", phrase, count)))
            .accessibilityHint(Text("tasbeeh.a11yHint"))
            .accessibilityAddTraits(.allowsDirectInteraction)

            HStack {
                Picker("tasbeeh.target", selection: $target) {
                    ForEach([0, 33, 34, 99, 100, 1000], id: \.self) { t in
                        Text(t == 0 ? L10n.t("tasbeeh.noTarget") : TimeText.number(t, settings: model.settings)).tag(t)
                    }
                }
                Button("common.reset", role: .destructive) { count = 0 }.buttonStyle(.bordered)
            }
            if model.worshipTrackingEnabled, !goals.isEmpty {
                VStack(alignment: .leading) {
                    ForEach(goals) { goal in
                        let today = PrayerTracker(context: context, zone: model.timeZone)
                            .dhikrCount(dayKey: DayKey.key(Date(), zone: model.timeZone), id: "tasbeeh:\(goal.phrase)")
                        ProgressView(value: Double(min(today, goal.dailyTarget)), total: Double(goal.dailyTarget)) {
                            Text(L10n.t("tasbeeh.goalLine", goal.phrase, today, goal.dailyTarget)).font(.caption)
                        }
                    }
                }
                .padding(.horizontal)
            }
            Spacer()
        }
        .padding()
        .navigationTitle("tasbeeh.title")
        .toolbar {
            if model.worshipTrackingEnabled {
                Button { showGoal = true } label: { Image(systemName: "target") }.accessibilityLabel(Text("tasbeeh.addGoal"))
            }
        }
        .sheet(isPresented: $showGoal) { DhikrGoalSheet(phrases: phrases) }
    }

    private func increment() {
        count += 1
        if model.worshipTrackingEnabled {
            PrayerTracker(context: context, zone: model.timeZone).addDhikr(id: "tasbeeh:\(phrase)", count: 1)
        }
        if target > 0, count % target == 0 { Haptics.success() } else { Haptics.tap() }
    }
}

struct DhikrGoalSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \DhikrGoal.createdAt) private var goals: [DhikrGoal]
    let phrases: [String]
    @State private var phrase = "سُبْحَانَ ٱللَّهِ"
    @State private var target = 100

    var body: some View {
        NavigationStack {
            Form {
                Picker("tasbeeh.phrase", selection: $phrase) { ForEach(phrases, id: \.self) { Text($0).tag($0) } }
                Stepper(value: $target, in: 10...10_000, step: 10) { Text(L10n.t("tasbeeh.dailyTarget", target)) }
                if !goals.isEmpty {
                    Section("tasbeeh.goals") {
                        ForEach(goals) { g in
                            Toggle(isOn: Binding(get: { g.isActive }, set: { g.isActive = $0 })) {
                                Text(verbatim: "\(g.phrase) · \(g.dailyTarget)")
                            }
                        }
                        .onDelete { $0.map { goals[$0] }.forEach(context.delete) }
                    }
                }
            }
            .navigationTitle("tasbeeh.addGoal")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { context.insert(DhikrGoal(phrase: phrase, dailyTarget: target)); dismiss() }
                }
            }
        }
    }
}
