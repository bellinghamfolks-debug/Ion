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
                    let sky = SkyModel.state(at: Date(), times: m.today, hijriDay: m.hijri.day, period: m.current)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            GlyphView(m.next.glyph, size: 16)
                            Text(m.next.localizedName).font(.system(.headline, design: .serif))
                        }
                        Text(TimeText.time(m.nextTime, zone: loc.timeZone, settings: store.settings))
                            .font(.system(.title2, design: .serif).weight(.semibold).monospacedDigit())
                        Text(timerInterval: Date()...max(Date(), m.nextTime), countsDown: true).monospacedDigit().font(.footnote)
                    }
                    .foregroundStyle(sky.foreground)
                    .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
                    .padding(10)
                    .background { SkyCanvas(sky: sky, showsSkyline: sky.prefersLightContent).overlay(sky.veil).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .accessibilityElement(children: .combine)
                }
                Section {
                    ForEach(Prayer.allCases) { p in
                        HStack(spacing: 8) {
                            GlyphView(p.glyph, size: 15).foregroundStyle(p == m.next ? MihrabPalette.goldLight : .secondary)
                            Text(p.localizedName)
                            Spacer()
                            Text(TimeText.time(m.today.time(for: p), zone: loc.timeZone, settings: store.settings)).monospacedDigit()
                        }
                        .fontWeight(p == m.next ? .bold : .regular)
                        .foregroundStyle(p == m.next ? MihrabPalette.goldLight : .primary)
                        .accessibilityElement(children: .combine)
                    }
                } header: { Text(TimeText.hijri(m.hijri, settings: store.settings)) }
                if let p = Prayer.obligatory.last(where: { m.today.time(for: $0) <= store.now }) {
                    Section { WatchLogButton(prayer: p, zone: loc.timeZone) }
                }
                Section {
                    NavigationLink { WatchQiblaView(location: loc) } label: {
                        HStack(spacing: 8) { GlyphView(.qibla, size: 18).foregroundStyle(MihrabPalette.goldLight); Text("qibla.title") }
                    }
                    NavigationLink { WatchTasbeehView() } label: {
                        HStack(spacing: 8) { GlyphView(.tasbeeh, size: 18).foregroundStyle(MihrabPalette.goldLight); Text("tasbeeh.title") }
                    }
                    ForEach(RitualCounter.Kind.allCases, id: \.self) { kind in
                        NavigationLink { WatchRitualView(kind: kind) } label: {
                            HStack(spacing: 8) { GlyphView(.kaaba, size: 18).foregroundStyle(MihrabPalette.goldLight); Text(kind == .tawaf ? "hajj.tawafCounter" : "hajj.saiCounter") }
                        }
                    }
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
                let aligned = abs(turn) < 5
                ZStack {
                    Circle().strokeBorder(MihrabPalette.goldLeaf, lineWidth: aligned ? 5 : 3)
                    Circle().fill(RadialGradient(colors: [Color(rgb: 0x23408F), MihrabPalette.night], center: .center, startRadius: 0, endRadius: 50)).padding(5)
                    GlyphView(.kaaba, size: 16).foregroundStyle(MihrabPalette.goldLight).offset(y: -34).rotationEffect(.degrees(turn))
                    Capsule().fill(MihrabPalette.goldLeaf).frame(width: 4, height: 44).offset(y: -12).rotationEffect(.degrees(turn))
                    StarPolygon(points: 8, innerRatio: 0.7).fill(MihrabPalette.goldLight).frame(width: 14, height: 14)
                }
                .frame(width: 100, height: 100)
                .shadow(color: aligned ? MihrabPalette.goldLight.opacity(0.8) : .clear, radius: 8)
                .animation(.interpolatingSpring(stiffness: 70, damping: 14), value: turn)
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

/// The misbaha on the wrist: the same adhkar as the phone, counted by tap or by the Digital Crown.
/// Every count is sent to the iPhone so there is one history, not two.
struct WatchTasbeehView: View {
    @State private var presetID = TasbeehStore.shared.selectedID
    @State private var count = TasbeehStore.shared.count(TasbeehStore.shared.selectedID)
    @State private var crown: Double = 0
    @State private var lastCrownStep = 0

    private var preset: DhikrPreset { TasbeehStore.shared.preset(presetID) ?? DhikrPreset.all[0] }

    var body: some View {
        let target = max(1, preset.target)
        VStack(spacing: 6) {
            Text(preset.arabic)
                .font(.system(.headline, design: .serif))
                .multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.6)
                .foregroundStyle(MihrabPalette.goldLight)
            ZStack {
                Circle().stroke(MihrabPalette.gold.opacity(0.2), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: Double(count % target == 0 && count > 0 ? target : count % target) / Double(target))
                    .stroke(MihrabPalette.goldLeaf, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: count)
                Text(verbatim: "\(count)")
                    .font(.system(size: 40, weight: .medium, design: .serif).monospacedDigit())
                    .contentTransition(.numericText(value: Double(count)))
            }
            .frame(width: 112, height: 112)
            .contentShape(Circle())
            .onTapGesture { add() }
            .focusable()
            .digitalCrownRotation($crown, from: -10_000, through: 10_000, by: 1, sensitivity: .low, isContinuous: true, isHapticFeedbackEnabled: false)
            .onChange(of: crown) { _, v in
                let step = Int(v.rounded())
                if step > lastCrownStep { add() }
                lastCrownStep = step
            }
            .accessibilityElement()
            .accessibilityLabel(Text(preset.arabic))
            .accessibilityValue(Text(L10n.t("misbaha.a11yValue", count, target)))
            .accessibilityAdjustableAction { if $0 == .increment { add() } }
        }
        .navigationTitle("tasbeeh.title")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    List(TasbeehStore.shared.allPresets) { p in
                        Button { presetID = p.id; TasbeehStore.shared.selectedID = p.id; count = TasbeehStore.shared.count(p.id) } label: {
                            Text(p.arabic).font(.system(.body, design: .serif))
                        }
                    }
                    .navigationTitle("misbaha.choose")
                } label: { Image(systemName: "list.bullet") }
                .accessibilityLabel(Text("misbaha.choose"))
            }
            ToolbarItem(placement: .bottomBar) {
                Button("common.reset", role: .destructive) { TasbeehStore.shared.setCount(0, for: presetID); count = 0 }
                    .font(.caption)
            }
        }
    }

    private func add() {
        count = TasbeehStore.shared.add(1, to: presetID)
        WKInterfaceDevice.current().play(count % max(1, preset.target) == 0 ? .success : .click)
        if WCSession.isSupported(), WCSession.default.activationState == .activated {
            WCSession.default.transferUserInfo(["tasbeeh": presetID, "delta": 1])
        }
    }
}

/// One touch logs the prayer whose time it is; the iPhone keeps the record.
struct WatchLogButton: View {
    let prayer: Prayer
    let zone: TimeZone
    @AppStorage("watch.logged") private var logged = "" // l10n-ignore (UserDefaults key)

    private var key: String { let d = CivilDate(Date(), in: zone); return "\(d.year)-\(d.month)-\(d.day)-\(prayer.rawValue)" }

    var body: some View {
        let done = logged == key
        Button {
            guard !done, WCSession.isSupported() else { return }
            WCSession.default.transferUserInfo(["prayed": prayer.rawValue, "at": Date().timeIntervalSince1970])
            logged = key
            WKInterfaceDevice.current().play(.success)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: done ? "checkmark.seal.fill" : "circle").foregroundStyle(MihrabPalette.goldLight)
                Text(L10n.t(done ? "simple.prayed" : "simple.logPrayer", prayer.localizedName))
            }
        }
        .disabled(done)
    }
}

/// Tawaf and sa'i on the wrist: the whole screen is the button, so the phone stays in the bag.
struct WatchRitualView: View {
    let kind: RitualCounter.Kind
    @State private var counter: RitualCounter

    init(kind: RitualCounter.Kind) {
        self.kind = kind
        let saved = UserDefaults.standard.data(forKey: "ritual." + kind.rawValue).flatMap { try? JSONDecoder().decode(RitualCounter.self, from: $0) } // l10n-ignore (UserDefaults key)
        _counter = State(initialValue: saved ?? RitualCounter(kind: kind))
    }

    var body: some View {
        Button {
            guard counter.countLap() else { WKInterfaceDevice.current().play(.failure); return }
            save()
            WKInterfaceDevice.current().play(counter.isFinished ? .success : .notification)
        } label: {
            ZStack {
                ForEach(0..<7, id: \.self) { i in
                    Circle().trim(from: Double(i) / 7 + 0.012, to: Double(i + 1) / 7 - 0.012)
                        .stroke(i < counter.completed ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.gold.opacity(0.2)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                VStack(spacing: 0) {
                    Text(verbatim: "\(counter.completed)").font(.system(size: 54, weight: .semibold, design: .serif).monospacedDigit()).foregroundStyle(MihrabPalette.goldLight)
                    if kind == .sai, !counter.isFinished { Text(counter.isTowardMarwa ? "hajj.towardMarwa" : "hajj.towardSafa").font(.caption2).multilineTextAlignment(.center) }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(kind == .tawaf ? "hajj.countTawaf" : "hajj.countSai"))
        .accessibilityValue(Text(counter.isFinished ? L10n.t(kind == .tawaf ? "hajj.tawafDone" : "hajj.saiDone") : L10n.t("hajj.round", counter.currentLap, counter.completed)))
        .navigationTitle(kind == .tawaf ? "hajj.tawaf" : "hajj.sai")
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Button { counter.undo(); save() } label: { Image(systemName: "arrow.uturn.backward") }.accessibilityLabel(Text("common.undo"))
                Button(role: .destructive) { counter = RitualCounter(kind: kind); save() } label: { Image(systemName: "arrow.counterclockwise") }.accessibilityLabel(Text("common.reset"))
            }
        }
    }

    private func save() { if let d = try? JSONEncoder().encode(counter) { UserDefaults.standard.set(d, forKey: "ritual." + kind.rawValue) } } // l10n-ignore (UserDefaults key)
}
