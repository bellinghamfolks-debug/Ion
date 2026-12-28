import SwiftUI
import SwiftData
import PrayerKit

/// A calmer home for seniors, or anyone who wants less on the screen: the next prayer in large
/// type and seven large buttons. Turned on in Settings, and off from here.
struct SimpleHomeView: View {
    static let storageKey = "ui.simpleMode" // l10n-ignore (UserDefaults key)
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(SimpleHomeView.storageKey) private var simple = false
    @State private var confirmExit = false

    private struct Item: Identifiable { let id: String; let symbol: String; let route: Route }
    private let items = [
        Item(id: "tab.quran", symbol: "book", route: .surah(0, ayah: nil)),
        Item(id: "adhkar.morning", symbol: "sunrise", route: .adhkar("morning")),
        Item(id: "adhkar.evening", symbol: "sunset", route: .adhkar("evening")),
        Item(id: "tasbeeh.title", symbol: "circle.dotted", route: .tasbeeh),
        Item(id: "qibla.title", symbol: "location.north.line", route: .qibla),
        Item(id: "voice.title", symbol: "mic", route: .voiceCommands),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let m = model.moment {
                    Button { SpeechService.shared.say(DaySummary.text(settings: model.settings, now: Date(), context: context, tracking: model.worshipTrackingEnabled)) } label: {
                        VStack(spacing: 8) {
                            Text(L10n.t("home.nextPrayer", m.next.localizedName)).font(.system(.largeTitle, design: .serif).weight(.bold)).multilineTextAlignment(.center)
                            Text(TimeText.time(m.nextTime, zone: m.timeZone, settings: model.settings)).font(.system(size: 60, weight: .semibold, design: .serif).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                            Text(TimeText.spokenDuration(m.nextTime.timeIntervalSince(model.now))).font(.title2)
                            Text(TimeText.hijri(m.hijri, settings: model.settings)).font(.title3).opacity(0.85)
                        }
                        .foregroundStyle(MihrabPalette.ivory)
                        .frame(maxWidth: .infinity).padding(24)
                        .background(MihrabPalette.night, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(MihrabPalette.goldLeaf, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(Text("day.hint"))
                } else {
                    big("home.noLocation.action", symbol: "location.slash") { router.push(.settings) }
                }
                if model.worshipTrackingEnabled { SimpleLogButton() }
                ForEach(items) { item in
                    big(LocalizedStringKey(item.id), symbol: item.symbol) {
                        if case .surah(0, _) = item.route {
                            let s = UserDefaults.standard.integer(forKey: "quran.lastSurah"), a = UserDefaults.standard.integer(forKey: "quran.lastAyah")
                            router.push(.surah(max(1, s), ayah: a > 0 ? a : nil))
                        } else { router.push(item.route) }
                    }
                }
                Button("simple.exit") { confirmExit = true }.font(.title3).frame(minHeight: 60)
            }
            .padding()
        }
        .mihrabScreen(.home)
        .navigationTitle("app.name")
        .trackScreen("simple_home")
        .alert("simple.exitConfirm", isPresented: $confirmExit) {
            Button("simple.exit") { simple = false }
            Button("common.cancel", role: .cancel) {}
        }
    }

    private func big(_ key: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            HStack(spacing: 18) {
                IconImage(systemName: symbol, size: 38).foregroundStyle(MihrabPalette.goldAdaptive).frame(width: 54)
                Text(key).font(.title.weight(.semibold)).foregroundStyle(MihrabPalette.textPrimary).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(20).frame(minHeight: 88)
            .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.55), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
    }

    /// Logs the prayer whose time it is, with one touch.
    private struct SimpleLogButton: View {
        @Environment(AppModel.self) private var model
        @Environment(\.modelContext) private var context
        @Query private var logs: [PrayerLog]

        var body: some View {
            if let m = model.moment, let p = Prayer.obligatory.last(where: { m.today.time(for: $0) <= model.now }) {
                let key = DayKey.key(model.now, zone: model.timeZone)
                let done = logs.contains { $0.dayKey == key && $0.prayer == p.rawValue && $0.status.counts }
                Button {
                    PrayerTracker(context: context, zone: model.timeZone).set(p, on: model.now, status: done ? nil : .onTime)
                    MisbahaFeedback.shared.done()
                } label: {
                    HStack(spacing: 18) {
                        TickMark(done: done).scaleEffect(1.5).frame(width: 54)
                        Text(L10n.t(done ? "simple.prayed" : "simple.logPrayer", p.localizedName)).font(.title.weight(.semibold)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(MihrabPalette.textPrimary)
                    .padding(20).frame(minHeight: 88)
                    .background(MihrabPalette.gold.opacity(done ? 0.22 : 0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(MihrabPalette.goldAdaptive, lineWidth: 1.6))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
