import SwiftUI
import PrayerKit

/// The home place and whether the user counts as travelling. The app suggests; the user decides.
@MainActor
@Observable
final class TravelStore {
    static let shared = TravelStore()
    private static let homeKey = "travel.home", modeKey = "travel.active" // l10n-ignore (UserDefaults keys)

    var home: SavedLocation? {
        didSet {
            if let home, let data = try? JSONEncoder().encode(home) { UserDefaults.standard.set(data, forKey: Self.homeKey) }
            else { UserDefaults.standard.removeObject(forKey: Self.homeKey) }
        }
    }
    var isTravelling: Bool { didSet { UserDefaults.standard.set(isTravelling, forKey: Self.modeKey) } }

    private init() {
        home = UserDefaults.standard.data(forKey: Self.homeKey).flatMap { try? JSONDecoder().decode(SavedLocation.self, from: $0) }
        isTravelling = UserDefaults.standard.bool(forKey: Self.modeKey)
    }

    func distance(from place: SavedLocation?) -> Double? {
        guard let home, let place else { return nil }
        return TravelPrayer.distance(from: (home.coordinates.latitude, home.coordinates.longitude),
                                     to: (place.coordinates.latitude, place.coordinates.longitude))
    }

    /// Away from home and not marked as travelling, or back home and still marked.
    func suggestion(at place: SavedLocation?) -> Bool? {
        guard let d = distance(from: place) else { return nil }
        let away = TravelPrayer.isJourney(kilometers: d)
        return away == isTravelling ? nil : away
    }
}

struct TravelView: View {
    @Environment(AppModel.self) private var model
    @State private var store = TravelStore.shared
    @State private var pickingHome = false

    var body: some View {
        @Bindable var store = store
        List {
            PageSection {
                Toggle(isOn: $store.isTravelling) { Label("travel.active", systemImage: "airplane") }
                if let suggestion = store.suggestion(at: model.settings.location), let d = store.distance(from: model.settings.location) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(suggestion ? L10n.t("travel.suggestOn", Int(d.rounded())) : L10n.t("travel.suggestOff")).font(.callout)
                        Button(suggestion ? "travel.turnOn" : "travel.turnOff") { store.isTravelling = suggestion; Haptics.success() }.buttonStyle(PillButtonStyle())
                    }
                }
                LabeledContent { Text(store.home?.name ?? L10n.t("common.notSet")) } label: { Label("travel.home", systemImage: "house") }
                if let here = model.settings.location, here != store.home {
                    Button { store.home = here; Haptics.success() } label: { Text(L10n.t("travel.setHomeHere", here.name)) }
                }
                Button("travel.chooseHome") { pickingHome = true }
            } footer: { Text("travel.footer") }

            if let moment = model.moment {
                PageSection("travel.prayers") {
                    ForEach(Prayer.obligatory, id: \.self) { p in
                        AdaptiveStack {
                            HStack(spacing: 12) { GlyphView(p.glyph, size: 20).foregroundStyle(Theme.accent); Text(p.localizedName).font(.body.weight(.semibold)) }
                            Spacer()
                            Text(L10n.t("travel.rakahs", TravelPrayer.rakahs(p, travelling: store.isTravelling))).foregroundStyle(MihrabPalette.goldAdaptive)
                            Text(time(moment.today.time(for: p))).monospacedDigit().foregroundStyle(MihrabPalette.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if store.isTravelling {
                    PageSection {
                        ForEach(TravelPrayer.pairs(today: moment.today), id: \.first) { pair in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.t("travel.pair", pair.first.localizedName, pair.second.localizedName)).font(.body.weight(.semibold))
                                Text(L10n.t("travel.early", time(pair.from), time(pair.secondBegins))).font(.subheadline)
                                Text(L10n.t("travel.late", time(pair.secondBegins), time(pair.until))).font(.subheadline)
                            }
                            .foregroundStyle(MihrabPalette.textPrimary)
                            .accessibilityElement(children: .combine)
                        }
                    } header: { Text("travel.combining") } footer: { Text("travel.combiningFooter") }
                }
            }
            if let guide = ContentRepository.guide("travel") { GuideSections(guide: guide, showsIntro: false) }
        }
        .mihrabScreen(.prayer)
        .navigationTitle("travel.title")
        .trackScreen("travel")
        .sheet(isPresented: $pickingHome) { LocationPickerView { store.home = $0 } }
        .onAppear { if store.home == nil, !store.isTravelling { store.home = model.settings.location } }
    }

    private func time(_ d: Date) -> String { TimeText.time(d, zone: model.timeZone, settings: model.settings) }
}

/// On the Home screen while travelling, or when the app thinks a journey began or ended.
struct TravelHomeCard: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var store = TravelStore.shared

    var body: some View {
        let suggestion = store.suggestion(at: model.settings.location)
        if store.isTravelling || suggestion != nil {
            Card {
                AdaptiveStack {
                    Medallion(systemName: "airplane", size: 46)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("travel.title").font(.headline)
                        Text(suggestion == nil ? L10n.t("travel.cardActive")
                             : suggestion == true ? L10n.t("travel.suggestOn", Int((store.distance(from: model.settings.location) ?? 0).rounded()))
                             : L10n.t("travel.suggestOff"))
                            .font(.caption).foregroundStyle(MihrabPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("common.open") { router.push(.travel) }.buttonStyle(PillButtonStyle())
                }
            }
        }
    }
}
