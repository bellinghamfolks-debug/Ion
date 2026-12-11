import SwiftUI
import PrayerKit

struct QiblaView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var heading = HeadingService()
    @State private var audioGuidance = false
    @State private var wasAligned = false
    @State private var lastSpoken = Date.distantPast

    var body: some View {
        Group {
            if let loc = model.settings.location {
                content(location: loc)
            } else {
                MessageStateView(systemImage: "location.slash", title: "home.noLocation.title", message: "home.noLocation.body")
            }
        }
        .navigationTitle("qibla.title")
        .onAppear { heading.start(); audioGuidance = UIAccessibility.isVoiceOverRunning }
        .onDisappear { heading.stop(); SpeechService.shared.stop() }
    }

    @ViewBuilder
    private func content(location: SavedLocation) -> some View {
        let target = Qibla.bearing(from: location.coordinates)
        let distance = Qibla.distanceKm(from: location.coordinates)
        ScrollView {
            VStack(spacing: 20) {
                if !heading.isAvailable {
                    MessageStateView(systemImage: "location.north.line.fill", title: "qibla.noCompass.title", message: "qibla.noCompass.body")
                    staticInfo(target: target, distance: distance)
                } else {
                    let current = heading.heading ?? 0
                    let guidance = Qibla.guidance(heading: current, target: target)
                    compass(heading: current, target: target, aligned: guidance == .aligned)
                        .frame(maxWidth: 340, maxHeight: 340)
                        .padding(.top)
                        .accessibilityElement()
                        .accessibilityLabel(Text("qibla.compass"))
                        .accessibilityValue(Text(describe(guidance)))
                        .onChange(of: guidance) { _, g in handle(g) }

                    Text(describe(guidance))
                        .font(.title2.bold())
                        .foregroundStyle(guidance == .aligned ? .green : .primary)
                        .accessibilityHidden(true)

                    if heading.isDisturbed {
                        warning("qibla.interference", symbol: "exclamationmark.triangle.fill")
                    }
                    if heading.needsCalibration {
                        warning("qibla.calibrate", symbol: "arrow.triangle.2.circlepath")
                    }
                    staticInfo(target: target, distance: distance)

                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Picker("qibla.north", selection: $heading.reference) {
                                Text("qibla.trueNorth").tag(HeadingService.NorthReference.trueNorth)
                                Text("qibla.magneticNorth").tag(HeadingService.NorthReference.magnetic)
                            }
                            .pickerStyle(.segmented)
                            Toggle("qibla.audioGuidance", isOn: $audioGuidance)
                            Text("qibla.tips").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding()
        }
    }

    private func compass(heading current: Double, target: Double, aligned: Bool) -> some View {
        ZStack {
            Circle().fill(.background.secondary)
            Circle().strokeBorder(aligned ? Color.green : Color.secondary.opacity(0.4), lineWidth: aligned ? 6 : 2)
            ForEach(0..<72) { i in
                Rectangle()
                    .fill(i % 18 == 0 ? Color.primary : Color.secondary.opacity(0.6))
                    .frame(width: i % 6 == 0 ? 2 : 1, height: i % 6 == 0 ? 14 : 7)
                    .offset(y: -150)
                    .rotationEffect(.degrees(Double(i) * 5))
            }
            ForEach(Array(["N", "E", "S", "W"].enumerated()), id: \.offset) { idx, letter in
                Text(LocalizedStringKey("compass.\(letter)"))
                    .font(.headline)
                    .offset(y: -122)
                    .rotationEffect(.degrees(Double(idx) * 90))
            }
            // Qibla marker on the dial.
            VStack(spacing: 2) {
                Image(systemName: "building.columns.fill").font(.title2).foregroundStyle(Theme.gold)
                Image(systemName: "arrowtriangle.down.fill").foregroundStyle(Theme.gold)
            }
            .offset(y: -95)
            .rotationEffect(.degrees(target))
        }
        .rotationEffect(.degrees(-current))
        .animation(reduceMotion ? nil : .interpolatingSpring(stiffness: 60, damping: 12), value: current)
        .overlay(alignment: .top) {
            Image(systemName: "arrowtriangle.down.fill").font(.title).foregroundStyle(aligned ? .green : .red).offset(y: -18)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func staticInfo(target: Double, distance: Double) -> some View {
        Card {
            HStack {
                VStack(alignment: .leading) {
                    Text("qibla.bearing").font(.caption).foregroundStyle(.secondary)
                    Text(L10n.t("qibla.degrees", target)).font(.title3.bold().monospacedDigit())
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("qibla.distance").font(.caption).foregroundStyle(.secondary)
                    Text(Measurement(value: distance, unit: UnitLength.kilometers)
                        .formatted(.measurement(width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.fractionLength(0)))))
                        .font(.title3.bold().monospacedDigit())
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func warning(_ key: LocalizedStringKey, symbol: String) -> some View {
        Label(key, systemImage: symbol)
            .font(.callout)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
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
        if aligned && !wasAligned { Haptics.aligned() }
        wasAligned = aligned
        guard audioGuidance, Date().timeIntervalSince(lastSpoken) > (aligned ? 1 : 2.5) else { return }
        lastSpoken = Date()
        SpeechService.shared.say(describe(g))
    }
}
