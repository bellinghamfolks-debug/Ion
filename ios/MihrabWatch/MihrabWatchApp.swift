import SwiftUI
import WatchConnectivity
import CoreLocation
import WidgetKit
import PrayerKit

@main
struct MihrabWatchApp: App {
    @State private var store = WatchStore()

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WatchHomeView()
            }
            .environment(store)
        }
    }
}

/// Receives settings from the iPhone and calculates prayer times on the watch, so it works
/// without the phone nearby.
@MainActor
@Observable
final class WatchStore: NSObject, WCSessionDelegate {
    var settings: SharedSettings = SharedStore.shared.settings
    var now = Date()
    private var timer: Timer?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.now = Date() }
        }
    }

    var moment: PrayerMoment? { ScheduleEngine.moment(at: now, settings: settings) }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        Task { @MainActor in self.apply(context) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.apply(applicationContext) }
    }

    private func apply(_ context: [String: Any]) {
        guard let data = context["settings"] as? Data,
              let s = try? JSONDecoder().decode(SharedSettings.self, from: data) else { return }
        settings = s
        SharedStore.shared.settings = s
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct WatchHomeView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        List {
            if let m = store.moment, let loc = store.settings.location {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(m.next.localizedName, systemImage: m.next.symbolName).font(.headline)
                        Text(TimeText.time(m.nextTime, zone: loc.timeZone, settings: store.settings)).font(.title3.bold())
                        Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Section {
                    ForEach(Prayer.allCases) { p in
                        HStack {
                            Text(p.localizedName)
                            Spacer()
                            Text(TimeText.time(m.today.time(for: p), zone: loc.timeZone, settings: store.settings)).monospacedDigit()
                        }
                        .fontWeight(p == m.next ? .bold : .regular)
                    }
                } header: { Text(TimeText.hijri(m.hijri, settings: store.settings)) }
                Section {
                    NavigationLink { WatchQiblaView(location: loc) } label: { Label("qibla.title", systemImage: "location.north.line") }
                    NavigationLink { WatchTasbeehView() } label: { Label("tasbeeh.title", systemImage: "circle.grid.cross") }
                }
            } else {
                Text("watch.openPhone").multilineTextAlignment(.center)
            }
        }
        .navigationTitle(Text(verbatim: "محراب"))
    }
}

/// Qibla on the watch uses the compass where the hardware has one; otherwise it shows the
/// bearing from true north so the user can align manually.
struct WatchQiblaView: View {
    let location: SavedLocation
    @State private var heading = WatchHeading()

    var body: some View {
        let bearing = Qibla.bearing(from: location.coordinates)
        VStack(spacing: 6) {
            if let h = heading.heading {
                let turn = Qibla.turnAngle(heading: h, target: bearing)
                Image(systemName: "location.north.fill")
                    .font(.system(size: 54))
                    .rotationEffect(.degrees(turn))
                    .foregroundStyle(abs(turn) < 5 ? .green : .primary)
                Text(abs(turn) < 5 ? L10n.t("qibla.aligned") : L10n.t("qibla.turnDegrees", Int(abs(turn).rounded())))
                    .font(.caption)
            } else {
                Text(L10n.t("qibla.bearingFromNorth", Int(bearing.rounded()))).font(.headline).multilineTextAlignment(.center)
                Text("watch.noCompass").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("qibla.title")
        .onAppear { heading.start() }
        .onDisappear { heading.stop() }
        .onChange(of: heading.heading.map { Int($0) }) { _, _ in
            if let h = heading.heading, abs(Qibla.turnAngle(heading: h, target: bearing)) < 5 { WKInterfaceDevice.current().play(.success) }
        }
    }
}

@MainActor
@Observable
final class WatchHeading: NSObject, CLLocationManagerDelegate {
    var heading: Double?
    private let manager = CLLocationManager()

    func start() {
        guard CLLocationManager.headingAvailable() else { return }
        manager.delegate = self
        manager.startUpdatingHeading()
    }
    func stop() { manager.stopUpdatingHeading() }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in self.heading = value }
    }
}

struct WatchTasbeehView: View {
    @AppStorage("watch.tasbeeh") private var count = 0
    var body: some View {
        VStack {
            Text(verbatim: "\(count)").font(.system(size: 48, weight: .bold, design: .rounded).monospacedDigit())
            Button {
                count += 1
                WKInterfaceDevice.current().play(count % 33 == 0 ? .success : .click)
            } label: { Text("tasbeeh.tap").frame(maxWidth: .infinity) }
            .accessibilityLabel(Text(L10n.t("tasbeeh.a11yCountShort", count)))
            Button("common.reset", role: .destructive) { count = 0 }.font(.caption)
        }
        .navigationTitle("tasbeeh.title")
    }
}
