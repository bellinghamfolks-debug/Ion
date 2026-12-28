import SwiftUI
import PrayerKit

/// The Qibla: the compass (or the 3D Kaaba), turn guidance in words, and the bearing and distance.
/// Haptics: a light detent every 5° within 30° of the Qibla, and a warm double pulse on alignment.
struct QiblaView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var heading = HeadingService()
    @State private var audioGuidance = false
    @State private var wasAligned = false
    @State private var lastSpoken = Date.distantPast
    @State private var continuous: Double = 0
    @State private var lastRaw: Double?
    @State private var lastDetent: Int?
    @AppStorage("qibla.show3D") private var show3D = false
    @AppStorage("qibla.tone") private var toneOn = false
    @State private var tone = QiblaTone()

    var body: some View {
        Group {
            if let loc = model.settings.location {
                content(location: loc)
            } else {
                MessageStateView(systemImage: "location.slash", title: "home.noLocation.title", message: "home.noLocation.body")
            }
        }
        .background(QiblaBackground())
        .navigationTitle("qibla.title")
        .trackScreen("qibla")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear {
            heading.start()
            audioGuidance = UIAccessibility.isVoiceOverRunning && !toneOn
            if toneOn { tone.start() }
        }
        .onDisappear { heading.stop(); SpeechService.shared.stop(); tone.stop() }
        .onChange(of: toneOn) { _, on in
            // Sounds and speech would cover each other: the tone guides, the words stay on the screen.
            if on { audioGuidance = false; tone.start() } else { tone.stop() }
        }
        .onChange(of: heading.heading) { _, h in if let h { track(h) } }
    }

    @ViewBuilder
    private func content(location: SavedLocation) -> some View {
        let target = Qibla.bearing(from: location.coordinates)
        let distance = Qibla.distanceKm(from: location.coordinates)
        ScrollView {
            VStack(spacing: 22) {
                if !heading.isAvailable {
                    MessageStateView(systemImage: "location.north.line.fill", title: "qibla.noCompass.title", message: "qibla.noCompass.body")
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.35), lineWidth: 0.75))
                    info(target: target, distance: distance)
                } else {
                    let current = heading.heading ?? 0
                    let guidance = Qibla.guidance(heading: current, target: target)
                    let aligned = guidance == .aligned

                    Picker("qibla.view", selection: $show3D) {
                        Text("qibla.compassView").tag(false)
                        Text("qibla.kaabaView").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 40)

                    ZStack {
                        if show3D {
                            KaabaSceneView(offset: angleDelta(current, target))
                                .frame(height: 330)
                                .overlay(alignment: .top) {
                                    Image(systemName: "arrowtriangle.down.fill").font(.title2)
                                        .foregroundStyle(aligned ? MihrabPalette.goldLight : MihrabPalette.iznikRed)
                                }
                                .transition(.opacity)
                        } else {
                            QiblaCompass(heading: continuous, target: target, aligned: aligned)
                                .frame(maxWidth: 340)
                                .transition(.opacity)
                        }
                    }
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: show3D)
                    .padding(.top, 4)
                    .accessibilityElement()
                    .accessibilityLabel(Text("qibla.compass"))
                    .accessibilityValue(Text(describe(guidance)))
                    .onChange(of: guidance) { _, g in handle(g) }

                    VStack(spacing: 6) {
                        Text(describe(guidance))
                            .font(Theme.display(26))
                            .foregroundStyle(aligned ? MihrabPalette.goldLight : MihrabPalette.ivory)
                            .contentTransition(.opacity)
                        if aligned {
                            Text("qibla.alignedHint").font(.footnote).foregroundStyle(MihrabPalette.ivory.opacity(0.7))
                        }
                    }
                    .accessibilityHidden(true)
                    .animation(.easeInOut(duration: 0.3), value: aligned)

                    if heading.isDisturbed { warning("qibla.interference", symbol: "exclamationmark.triangle.fill") }
                    if heading.needsCalibration { warning("qibla.calibrate", symbol: "arrow.triangle.2.circlepath") }
                    info(target: target, distance: distance)

                    VStack(alignment: .leading, spacing: 12) {
                        Picker("qibla.north", selection: $heading.reference) {
                            Text("qibla.trueNorth").tag(HeadingService.NorthReference.trueNorth)
                            Text("qibla.magneticNorth").tag(HeadingService.NorthReference.magnetic)
                        }
                        .pickerStyle(.segmented)
                        Toggle("qibla.audioGuidance", isOn: $audioGuidance)
                        Toggle("qibla.toneGuidance", isOn: $toneOn)
                        Text("qibla.toneHint").font(.footnote).foregroundStyle(MihrabPalette.ivory.opacity(0.7))
                        Text("qibla.tips").font(.footnote).foregroundStyle(MihrabPalette.ivory.opacity(0.7))
                    }
                    .padding()
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.35), lineWidth: 0.75))
                }
            }
            .padding()
        }
        .foregroundStyle(MihrabPalette.ivory)
        .tint(MihrabPalette.goldLight)
    }

    private func info(target: Double, distance: Double) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("qibla.bearing").font(.caption).opacity(0.7)
                Text(L10n.t("qibla.degrees", target)).font(Theme.display(22).monospacedDigit())
            }
            Spacer()
            GlyphView(.kaaba, size: 30).foregroundStyle(MihrabPalette.goldLight)
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("qibla.distance").font(.caption).opacity(0.7)
                Text(Measurement(value: distance, unit: UnitLength.kilometers)
                    .formatted(.measurement(width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.fractionLength(0)))))
                    .font(Theme.display(22).monospacedDigit())
            }
        }
        .padding()
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.35), lineWidth: 0.75))
        .accessibilityElement(children: .combine)
    }

    private func warning(_ key: LocalizedStringKey, symbol: String) -> some View {
        Label(key, systemImage: symbol)
            .font(.callout)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MihrabPalette.terracotta.opacity(0.25), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(MihrabPalette.terracotta.opacity(0.6), lineWidth: 0.75))
    }

    /// Signed shortest angle from `a` to `b`, in -180...180.
    private func angleDelta(_ a: Double, _ b: Double) -> Double {
        var d = (b - a).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }

    /// Unwraps the heading so the dial turns the short way past north, and plays detents near the Qibla.
    private func track(_ raw: Double) {
        if let lastRaw {
            continuous += angleDelta(lastRaw, raw)
        } else {
            continuous = raw
        }
        lastRaw = raw
        guard let loc = model.settings.location else { return }
        let off = angleDelta(raw, Qibla.bearing(from: loc.coordinates))
        tone.offset = off
        if abs(off) <= 30 {
            let detent = Int((off / 5).rounded())
            if detent != lastDetent, detent != 0 { Haptics.tap() }
            lastDetent = detent
        } else {
            lastDetent = nil
        }
    }

    private func describe(_ g: Qibla.Guidance) -> String {
        switch g {
        case .aligned: return L10n.t("qibla.aligned")
        case .turnRight(let d): return L10n.t("qibla.turnRight", d)
        case .turnLeft(let d): return L10n.t("qibla.turnLeft", d)
        }
    }

    private func handle(_ g: Qibla.Guidance) {
        let aligned = g == .aligned
        if aligned && !wasAligned { MisbahaFeedback.shared.aligned() }
        wasAligned = aligned
        guard audioGuidance, Date().timeIntervalSince(lastSpoken) > (aligned ? 1 : 2.5) else { return }
        lastSpoken = Date()
        SpeechService.shared.say(describe(g))
    }
}

/// Night over the haram: deep lapis with a glow on the horizon and a faint girih.
struct QiblaBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [MihrabPalette.night, Color(rgb: 0x0F1C48), Color(rgb: 0x1E2559)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [MihrabPalette.gold.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 1.05), startRadius: 0, endRadius: 420)
            GeometricPattern(cell: 64, lineWidth: 0.5, color: MihrabPalette.gold, opacity: 0.06)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
