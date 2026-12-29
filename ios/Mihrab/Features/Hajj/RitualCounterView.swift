import SwiftUI
import PrayerKit

/// Keeps the count of tawaf or sa'i through a locked phone, a call or a closed app.
@MainActor
@Observable
final class RitualCounterStore {
    static let shared = RitualCounterStore()
    private(set) var tawaf: RitualCounter
    private(set) var sai: RitualCounter

    private init() {
        tawaf = Self.load(.tawaf)
        sai = Self.load(.sai)
    }

    func counter(_ kind: RitualCounter.Kind) -> RitualCounter { kind == .tawaf ? tawaf : sai }

    func update(_ kind: RitualCounter.Kind, _ change: (inout RitualCounter) -> Void) {
        var c = counter(kind)
        change(&c)
        if kind == .tawaf { tawaf = c } else { sai = c }
        if let data = try? JSONEncoder().encode(c) { UserDefaults.standard.set(data, forKey: Self.key(kind)) }
    }

    func reset(_ kind: RitualCounter.Kind) { update(kind) { $0 = RitualCounter(kind: kind) } }

    private static func key(_ kind: RitualCounter.Kind) -> String { "ritual." + kind.rawValue } // l10n-ignore (UserDefaults key)
    private static func load(_ kind: RitualCounter.Kind) -> RitualCounter {
        UserDefaults.standard.data(forKey: key(kind)).flatMap { try? JSONDecoder().decode(RitualCounter.self, from: $0) } ?? RitualCounter(kind: kind)
    }
}

/// Counts rounds with one touch anywhere on a large surface, or by saying "round". The surface
/// is a ring of seven stars around the Ka'bah for tawaf, and the road between the two hills for sa'i.
struct RitualCounterView: View {
    let kind: RitualCounter.Kind
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = RitualCounterStore.shared
    @State private var listener = SpeechListener()
    @State private var spokenRounds = 0
    @State private var confirmReset = false

    private var counter: RitualCounter { store.counter(kind) }

    var body: some View {
        let c = counter
        ScrollView {
            VStack(spacing: 20) {
                Button(action: count) {
                    ZStack {
                        if kind == .tawaf { TawafDial(completed: c.completed) } else { SaiRoad(completed: c.completed) }
                    }
                    .frame(maxWidth: 380).frame(height: 360)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(c.isFinished)
                .accessibilityLabel(Text(kind == .tawaf ? "hajj.countTawaf" : "hajj.countSai"))
                .accessibilityValue(Text(status(c)))
                .accessibilityHint(Text("hajj.countHint"))
                .accessibilityAddTraits(.updatesFrequently)

                Text(status(c)).font(Theme.display(26)).multilineTextAlignment(.center)
                    .foregroundStyle(c.isFinished ? MihrabPalette.goldLight : MihrabPalette.ivory)
                    .contentTransition(.opacity)
                    .accessibilityHidden(true)
                if kind == .sai, !c.isFinished {
                    Text(c.isTowardMarwa ? "hajj.towardMarwa" : "hajj.towardSafa").font(.title3).foregroundStyle(MihrabPalette.ivory.opacity(0.85))
                }

                AdaptiveStack(spacing: 12) {
                    Button { undo() } label: { Label("common.undo", systemImage: "arrow.uturn.backward") }
                        .disabled(c.completed == 0)
                    Button { toggleVoice() } label: {
                        Label(listener.isListening ? "hajj.voiceOff" : "hajj.voiceOn", systemImage: listener.isListening ? "mic.slash" : "mic")
                    }
                    Button { confirmReset = true } label: { Label("common.reset", systemImage: "arrow.counterclockwise") }
                        .disabled(c.completed == 0)
                }
                .buttonStyle(PillButtonStyle())
                .tint(MihrabPalette.goldLight)

                if let problem = listener.problem { ListeningProblemView(problem: problem) }
                if listener.isListening { Text("hajj.voiceHint").font(.footnote) }
                else { ListeningPrivacyNote(language: L10n.speechLanguage) }

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(kind == .tawaf ? ["h-117-1", "h-118-1"] : ["h-119-1"], id: \.self) { id in
                        if let note = model.repository.dhikr(id)?.localizedNote { Text(verbatim: note).font(.footnote).foregroundStyle(MihrabPalette.goldLight) }
                        GuideDua(id: id)
                    }
                }
                .padding()
                .background(.white.opacity(0.06), in: TileShape(notch: 14))
                .environment(\.colorScheme, .dark)
            }
            .padding()
        }
        .foregroundStyle(MihrabPalette.ivory)
        .environment(\.colorScheme, .dark) // always a night sky, so the colours for dark
        .background(QiblaBackground())
        .navigationTitle(kind == .tawaf ? "hajj.tawaf" : "hajj.sai")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.7), value: c.completed)
        .trackScreen("ritual_\(kind.rawValue)")
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; listener.stop() }
        .alert("hajj.resetConfirm", isPresented: $confirmReset) {
            Button("common.reset", role: .destructive) { store.reset(kind) }
            Button("common.cancel", role: .cancel) {}
        }
        .accessibilityAction(.magicTap) { count() }
    }

    private func status(_ c: RitualCounter) -> String {
        c.isFinished ? L10n.t(kind == .tawaf ? "hajj.tawafDone" : "hajj.saiDone") : L10n.t("hajj.round", c.currentLap, c.completed)
    }

    private func count() {
        var counted = false
        store.update(kind) { counted = $0.countLap() }
        guard counted else {
            Haptics.warning()
            return
        }
        let c = counter
        if c.isFinished { MisbahaFeedback.shared.goalComplete() } else { MisbahaFeedback.shared.roundComplete() }
        SpeechService.shared.say(status(c))
    }

    private func undo() {
        store.update(kind) { $0.undo() }
        MisbahaFeedback.shared.undo()
        SpeechService.shared.say(status(counter))
    }

    private func toggleVoice() {
        if listener.isListening { listener.stop(); return }
        spokenRounds = 0
        let words = L10n.t("hajj.voiceWords").split(separator: ",").map { ArabicNormalizer.normalize($0.trimmingCharacters(in: .whitespaces).lowercased()) }
        Task {
            await listener.start(language: L10n.speechLanguage, hints: words) { text, isFinal in
                let heard = ArabicNormalizer.normalize(text.lowercased()).split(separator: " ").filter { w in words.contains { w == $0 } }.count
                if heard > spokenRounds { count() }
                spokenRounds = isFinal ? 0 : max(spokenRounds, heard)
            }
        }
    }
}

/// Seven stars around the Ka'bah; they fill with gold counter-clockwise, the way tawaf turns.
private struct TawafDial: View {
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    private var grow: CGFloat { min(scale, 1.5) }
    let completed: Int

    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2 - 30
            ZStack {
                Circle().stroke(MihrabPalette.gold.opacity(0.25), style: StrokeStyle(lineWidth: 26))
                    .frame(width: r * 2, height: r * 2)
                Circle().trim(from: 0, to: Double(completed) / 7)
                    .stroke(MihrabPalette.goldLeaf, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .frame(width: r * 2, height: r * 2)
                    .rotationEffect(.degrees(-90))
                    .scaleEffect(x: -1) // counter-clockwise
                ForEach(0..<7, id: \.self) { i in
                    let a = -Double.pi / 2 - Double(i + 1) / 7 * 2 * .pi
                    StarPolygon(points: 8, innerRatio: 0.78)
                        .fill(i < completed ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.night))
                        .overlay(StarPolygon(points: 8, innerRatio: 0.78).stroke(MihrabPalette.goldLight.opacity(0.8), lineWidth: 1.2))
                        .frame(width: 38 * grow, height: 38 * grow)
                        .overlay(Text(verbatim: TimeText.number(i + 1, settings: SharedStore.shared.settings)).font(.system(size: 15 * grow, weight: .bold, design: .serif))
                            .foregroundStyle(i < completed ? MihrabPalette.ink : MihrabPalette.ivory))
                        .offset(x: cos(a) * r, y: sin(a) * r)
                }
                GlyphView(.kaaba, size: 110).foregroundStyle(MihrabPalette.goldLight)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// The road between Safa and Marwa with the seven passes stacked like steps.
private struct SaiRoad: View {
    let completed: Int

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("hajj.safa").font(Theme.headline)
                Spacer()
                Text("hajj.marwa").font(Theme.headline)
            }
            .foregroundStyle(MihrabPalette.goldLight)
            ForEach(0..<7, id: \.self) { i in
                let done = i < completed, current = i == completed
                HStack(spacing: 8) {
                    if i % 2 == 0 { Capsule().frame(height: done ? 10 : 6) ; Image(systemName: "chevron.forward").font(.system(size: 17, weight: .bold)) }
                    else { Image(systemName: "chevron.backward").font(.system(size: 17, weight: .bold)); Capsule().frame(height: done ? 10 : 6) }
                }
                .foregroundStyle(done ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.ivory.opacity(current ? 0.6 : 0.2)))
            }
        }
        .padding(24)
        .background(.white.opacity(0.05), in: TileShape(notch: 14))
        .overlay(TileShape(notch: 14).strokeBorder(MihrabPalette.gold.opacity(0.4), lineWidth: 0.8))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // a drawing; the words below say the same and grow
        .accessibilityHidden(true)
    }
}
