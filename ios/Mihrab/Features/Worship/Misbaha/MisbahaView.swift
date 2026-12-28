import SwiftUI
import SwiftData
import Charts
import WidgetKit
import PrayerKit

/// The misbaha's state: the chosen dhikr or sequence, the round's count, and the totals.
@MainActor
@Observable
final class MisbahaModel {
    enum Mode: Equatable { case single(String), sequence(String) }

    private let store = TasbeehStore.shared
    var mode: Mode
    private(set) var count = 0
    private(set) var stepIndex = 0
    private(set) var roundsDone = 0
    private(set) var completions = 0       // bumps on each finished round or step (drives the burst)
    private(set) var goalReached = false
    var customTarget: Int?                 // nil = the dhikr's recommended count, 0 = no target
    private var undoStack: [Int] = []

    init() {
        let saved = UserDefaults.standard.string(forKey: "misbaha.mode") ?? "single:\(TasbeehStore.shared.selectedID)"
        if saved.hasPrefix("sequence:") { mode = .sequence(String(saved.dropFirst(9))) }
        else { mode = .single(String(saved.dropFirst(7))) }
        let t = UserDefaults.standard.object(forKey: "misbaha.target") as? Int
        customTarget = t
        reload()
    }

    var sequence: DhikrSequence? {
        if case .sequence(let id) = mode { return DhikrSequence.all.first { $0.id == id } }
        return nil
    }

    var preset: DhikrPreset {
        switch mode {
        case .single(let id): return store.preset(id) ?? DhikrPreset.all[0]
        case .sequence: return sequence.flatMap { store.preset($0.steps[min(stepIndex, $0.steps.count - 1)].presetID) } ?? DhikrPreset.all[0]
        }
    }

    /// Count to reach for the current dhikr or step; 0 means count freely.
    var target: Int {
        if let sequence { return sequence.steps[min(stepIndex, sequence.steps.count - 1)].count }
        return customTarget ?? preset.target
    }

    private var countKey: String {
        if let sequence { return "seq.\(sequence.id).\(stepIndex)" }
        return preset.id
    }

    func reload() {
        if let sequence {
            stepIndex = min(UserDefaults.standard.integer(forKey: "misbaha.seq.\(sequence.id).step"), sequence.steps.count - 1)
        } else { stepIndex = 0 }
        count = store.count(countKey)
        roundsDone = target > 0 ? count / target : 0
        undoStack = []
        goalReached = false
    }

    func select(_ newMode: Mode) {
        mode = newMode
        switch newMode {
        case .single(let id): UserDefaults.standard.set("single:\(id)", forKey: "misbaha.mode"); store.selectedID = id
        case .sequence(let id): UserDefaults.standard.set("sequence:\(id)", forKey: "misbaha.mode")
        }
        customTarget = nil
        UserDefaults.standard.removeObject(forKey: "misbaha.target")
        reload()
        WidgetCenter.shared.reloadTimelines(ofKind: "MihrabTasbeehWidget")
    }

    func setTarget(_ t: Int?) {
        customTarget = t
        if let t { UserDefaults.standard.set(t, forKey: "misbaha.target") } else { UserDefaults.standard.removeObject(forKey: "misbaha.target") }
    }

    /// One count. Returns what happened so the view can celebrate it.
    enum Event { case bead, round, stepDone, goal }

    @discardableResult
    func increment(context: ModelContext?, tracking: Bool, zone: TimeZone) -> Event {
        undoStack.append(count)
        if undoStack.count > 50 { undoStack.removeFirst() }
        // Today's totals are per dhikr (a sequence adds to each step's dhikr).
        count = store.add(1, to: countKey, dailyID: preset.id)
        if tracking, let context { PrayerTracker(context: context, zone: zone).addDhikr(id: preset.logID, count: 1) }
        WidgetCenter.shared.reloadTimelines(ofKind: "MihrabTasbeehWidget")

        guard target > 0, count % target == 0 else { return .bead }
        completions += 1
        if let sequence {
            if stepIndex + 1 < sequence.steps.count {
                stepIndex += 1
                UserDefaults.standard.set(stepIndex, forKey: "misbaha.seq.\(sequence.id).step")
                store.setCount(0, for: countKey)
                count = 0
                undoStack = []
                return .stepDone
            }
            goalReached = true
            return .goal
        }
        roundsDone = count / target
        return roundsDone == 1 || roundsDone % 3 == 0 ? .goal : .round
    }

    var canUndo: Bool { !undoStack.isEmpty }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        let delta = previous - count
        count = store.add(delta, to: countKey, dailyID: preset.id)
        roundsDone = target > 0 ? count / target : 0
        WidgetCenter.shared.reloadTimelines(ofKind: "MihrabTasbeehWidget")
    }

    func reset() {
        store.setCount(0, for: countKey)
        if let sequence {
            for i in sequence.steps.indices { store.setCount(0, for: "seq.\(sequence.id).\(i)") }
            UserDefaults.standard.set(0, forKey: "misbaha.seq.\(sequence.id).step")
        }
        reload()
        WidgetCenter.shared.reloadTimelines(ofKind: "MihrabTasbeehWidget")
    }

    var todayTotal: Int { store.today() }
    var todayForDhikr: Int { store.today(preset.id) }
    var lifetime: Int { store.lifetime }
    var streak: Int { store.streak() }
}

/// The misbaha: a sanctuary-dark screen with the dhikr in calligraphy, a ring of light for the
/// round, and a misbaha whose beads slide along the string with every count.
struct MisbahaView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var misbaha = MisbahaModel()
    @State private var beadOffset: Double = 0
    @State private var pulse = false
    @State private var showSettings = false
    @State private var showStats = false
    @State private var showPicker = false
    @State private var confirmReset = false
    @AccessibilityFocusState private var counterFocused: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("misbaha.material") private var material: BeadMaterial = .amber
    @AppStorage("misbaha.sound") private var soundOn = true
    @AppStorage("misbaha.haptics") private var hapticsOn = true
    @AppStorage("misbaha.keepAwake") private var keepAwake = true
    @AppStorage("misbaha.showMeaning") private var showMeaning = true
    @State private var listener = SpeechListener()
    @State private var voiceCounter = DhikrVoiceCounter(phrase: "")

    var body: some View {
        ZStack {
            SanctuaryBackground()
            GeometryReader { geo in
                // Sized from the screen so the phrase, ring, beads and controls all fit on small phones.
                let ring = min(290, geo.size.width - 64, geo.size.height * 0.44)
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal)
                        .layoutPriority(1)
                    Spacer(minLength: 4)
                    counter(size: ring)
                    Spacer(minLength: 4)
                    MisbahaString(offset: beadOffset, material: material, round: max(1, min(misbaha.target == 0 ? 33 : misbaha.target, 100)))
                        .frame(height: min(150, geo.size.height * 0.2))
                        .padding(.horizontal, -10)
                    if listener.isListening { Text("misbaha.listening").font(.footnote).foregroundStyle(MihrabPalette.goldLight) }
                    if let problem = listener.problem { ListeningProblemView(problem: problem).padding(.horizontal) }
                    controls
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .contentShape(Rectangle())
        // Tapping anywhere counts. With VoiceOver the counter itself is the button (one
        // double-tap, one count), so these gestures are off to avoid counting twice.
        .onTapGesture { if !voiceOver { count() } }
        .gesture(DragGesture(minimumDistance: 24).onEnded { v in
            // Pulling a bead along the string counts too.
            guard !voiceOver else { return }
            if abs(v.translation.width) > 30 && abs(v.translation.width) > abs(v.translation.height) { count() }
        })
        // VoiceOver's two-finger double-tap counts from anywhere on the screen.
        .accessibilityAction(.magicTap) { count() }
        .navigationTitle("tasbeeh.title")
        .trackScreen("misbaha")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showStats = true } label: { GlyphView(.stats, size: 22) }
                    .accessibilityLabel(Text("misbaha.stats"))
                Button { showSettings = true } label: { GlyphView(.settings, size: 22) }
                    .accessibilityLabel(Text("misbaha.settings"))
            }
        }
        .foregroundStyle(MihrabPalette.ivory)
        .tint(MihrabPalette.goldLight)
        .sheet(isPresented: $showSettings) { MisbahaSettingsSheet(misbaha: misbaha) }
        .sheet(isPresented: $showStats) { MisbahaStatsSheet(misbaha: misbaha) }
        .sheet(isPresented: $showPicker) { DhikrPickerSheet(misbaha: misbaha) { beadOffset = Double(misbaha.count) } }
        .alert(Text("misbaha.resetConfirm"), isPresented: $confirmReset) {
            Button("common.reset", role: .destructive) { misbaha.reset(); MisbahaFeedback.shared.resetDone(); withAnimation { beadOffset = Double(misbaha.count) } }
            Button("common.cancel", role: .cancel) {}
        }
        .onAppear {
            beadOffset = Double(misbaha.count)
            MisbahaFeedback.shared.soundOn = soundOn
            MisbahaFeedback.shared.hapticsOn = hapticsOn
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
        .onDisappear { listener.stop(); UIApplication.shared.isIdleTimerDisabled = false }
        // Another dhikr was chosen, or a sequence moved to its next step: listen for its words.
        .onChange(of: misbaha.preset.id) { _, _ in if listener.isListening { listener.stop(); startVoice() } }
        .onChange(of: soundOn) { _, v in MisbahaFeedback.shared.soundOn = v }
        .onChange(of: hapticsOn) { _, v in MisbahaFeedback.shared.hapticsOn = v }
        .onChange(of: keepAwake) { _, v in UIApplication.shared.isIdleTimerDisabled = v }
        // The widget may have counted while the app was in the background.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            misbaha.reload(); beadOffset = Double(misbaha.count)
        }
    }

    // MARK: Header: the dhikr

    private var header: some View {
        VStack(spacing: 8) {
            if let sequence = misbaha.sequence {
                HStack(spacing: 6) {
                    ForEach(Array(sequence.steps.enumerated()), id: \.offset) { i, _ in
                        Capsule()
                            .fill(i < misbaha.stepIndex ? AnyShapeStyle(MihrabPalette.goldLeaf)
                                  : i == misbaha.stepIndex ? AnyShapeStyle(MihrabPalette.goldLight.opacity(0.6)) : AnyShapeStyle(Color.white.opacity(0.15)))
                            .frame(width: i == misbaha.stepIndex ? 26 : 14, height: 5)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text(L10n.t("misbaha.step", misbaha.stepIndex + 1, sequence.steps.count)))
                Text(LocalizedStringKey(sequence.titleKey)).font(.caption.weight(.semibold)).foregroundStyle(MihrabPalette.goldLight)
            }
            Button { showPicker = true } label: {
                VStack(spacing: 6) {
                    Text(misbaha.preset.arabic)
                        .font(FontRegistry.calligraphy(size: misbaha.preset.arabic.count > 40 ? 24 : 34))
                        .multilineTextAlignment(.center)
                        .lineSpacing(6)
                        .minimumScaleFactor(0.6)
                        .environment(\.layoutDirection, .rightToLeft)
                        .contentTransition(.opacity)
                        .id(misbaha.preset.id)
                    if showMeaning && !L10n.isArabic {
                        Text(LocalizedStringKey(misbaha.preset.titleKey)).font(.footnote).opacity(0.75)
                    }
                    HStack(spacing: 6) {
                        if let source = misbaha.sequence?.source ?? misbaha.preset.source {
                            Text(source).font(.caption2).opacity(0.6)
                        }
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold)).opacity(0.6)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(misbaha.preset.arabic))
            .accessibilityHint(Text("misbaha.changeHint"))
        }
        .padding(.top, 4)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: misbaha.preset.id)
    }

    // MARK: Counter

    private func counter(size: CGFloat) -> some View {
        let target = misbaha.target
        let inRound = target > 0 ? Double(misbaha.count % target == 0 && misbaha.count > 0 && misbaha.sequence == nil ? target : misbaha.count % target) : Double(misbaha.count % 100)
        return ZStack {
            CounterRing(lit: inRound, total: target > 0 ? target : 100)
                .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: inRound)
            Circle()
                .fill(RadialGradient(colors: [MihrabPalette.lapis.opacity(0.55), MihrabPalette.night.opacity(0.2)], center: .center, startRadius: 0, endRadius: 120))
                .padding(size * 0.12)
            VStack(spacing: 2) {
                Text(TimeText.number(misbaha.count, settings: model.settings))
                    .font(.system(size: size * 0.26, weight: .medium, design: .serif).monospacedDigit())
                    .contentTransition(.numericText(value: Double(misbaha.count)))
                    .foregroundStyle(LinearGradient(colors: [.white, MihrabPalette.goldLight], startPoint: .top, endPoint: .bottom))
                    .scaleEffect(pulse ? 1.06 : 1)
                if target > 0 {
                    Text(misbaha.sequence == nil
                         ? L10n.t("tasbeeh.rounds", misbaha.roundsDone, target)
                         : L10n.t("misbaha.ofTarget", target))
                        .font(.footnote.weight(.medium)).opacity(0.7)
                } else {
                    Text("tasbeeh.noTarget").font(.footnote).opacity(0.7)
                }
            }
            CompletionBurst(trigger: misbaha.completions)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Text(misbaha.preset.arabic))
        .accessibilityValue(Text(target > 0 ? L10n.t("misbaha.a11yValue", misbaha.count, target) : L10n.t("tasbeeh.a11yCountShort", misbaha.count)))
        .accessibilityHint(Text("misbaha.a11yHint"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { count() }
        .accessibilityAdjustableAction { direction in
            if direction == .increment { count() } else if misbaha.canUndo { undo() }
        }
        .accessibilityFocused($counterFocused)
        .accessibilityAction(named: Text("misbaha.undo")) { undo() }
        .accessibilityAction(named: Text("misbaha.choose")) { showPicker = true }
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 12) {
            control("arrow.uturn.backward", key: "misbaha.undo", enabled: misbaha.canUndo) { undo() }
            Spacer()
            VStack(spacing: 2) {
                Text(TimeText.number(misbaha.todayForDhikr, settings: model.settings)).font(.headline.monospacedDigit())
                Text("misbaha.today").font(.caption2).opacity(0.65)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            control(listener.isListening ? "waveform" : "mic", key: listener.isListening ? "misbaha.voiceOff" : "misbaha.voiceOn", enabled: true) { toggleVoice() }
            control("arrow.counterclockwise", key: "common.reset", enabled: misbaha.count > 0) { confirmReset = true }
        }
    }

    private func control(_ symbol: String, key: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 50, height: 50)
                .background(Circle().fill(.white.opacity(0.08)))
                .overlay(Circle().strokeBorder(MihrabPalette.gold.opacity(0.45), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(Text(key))
    }

    // MARK: Actions

    private func count(spoken: Bool = false) {
        let event = misbaha.increment(context: context, tracking: model.worshipTrackingEnabled, zone: model.timeZone)
        AnalyticsService.shared.count("misbaha_count")
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72)) {
            beadOffset += 1
        }
        if !reduceMotion {
            withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) { pulse = true }
            Task { try? await Task.sleep(for: .milliseconds(120)); withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { pulse = false } }
        }
        switch event {
        case .bead: MisbahaFeedback.shared.bead()
        case .round, .stepDone: MisbahaFeedback.shared.roundComplete()
        case .goal: MisbahaFeedback.shared.goalComplete()
        }
        // While counting by voice nothing is spoken: the microphone would hear it as dhikr.
        if voiceOver, !spoken, !listener.isListening {
            // Keep VoiceOver on the counter and say the new number (or that a round is complete).
            counterFocused = true
            let text = event == .bead ? TimeText.number(misbaha.count, settings: model.settings)
                                      : L10n.t("misbaha.roundDone", misbaha.preset.arabic)
            var message = AttributedString(text)
            message.accessibilitySpeechAnnouncementPriority = event == .bead ? .default : .high
            AccessibilityNotification.Announcement(message).post()
        }
    }

    private func toggleVoice() {
        if listener.isListening { listener.stop(); SpeechService.shared.say(L10n.t("misbaha.voiceStopped")) } else { startVoice() }
    }

    private func startVoice() {
        voiceCounter = DhikrVoiceCounter(phrase: misbaha.preset.arabic)
        Task {
            await listener.start(language: "ar-SA", hints: [ArabicNormalizer.normalize(misbaha.preset.arabic)]) { text, isFinal in
                let new = voiceCounter.update(transcript: text)
                if new > 0 { for _ in 0..<new { count(spoken: true) } }
                if isFinal { voiceCounter.closeSegment() }
            }
            if listener.isListening { MisbahaFeedback.shared.tick() }
        }
    }

    private func undo() {
        misbaha.undo()
        MisbahaFeedback.shared.undo()
        if voiceOver {
            counterFocused = true
            AccessibilityNotification.Announcement(AttributedString(TimeText.number(misbaha.count, settings: model.settings))).post()
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)) { beadOffset = Double(misbaha.count) }
    }
}

/// Deep lapis to night, a soft light from above and a faint girih: a quiet place to count.
struct SanctuaryBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(rgb: 0x0B1433), MihrabPalette.night], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [MihrabPalette.lapis.opacity(0.55), .clear], center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 360)
            if !reduceTransparency {
                GeometricPattern(cell: 60, lineWidth: 0.6, color: MihrabPalette.gold, opacity: 0.07)
                    .mask(RadialGradient(colors: [.black, .clear], center: .center, startRadius: 60, endRadius: 520))
            }
            LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Sheets

struct DhikrPickerSheet: View {
    let misbaha: MisbahaModel
    var onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showCustom = false
    @State private var customs = TasbeehStore.shared.customPresets

    var body: some View {
        NavigationStack {
            List {
                PageSection("misbaha.sequences") {
                    ForEach(DhikrSequence.all) { seq in
                        Button { misbaha.select(.sequence(seq.id)); onChange(); dismiss() } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(LocalizedStringKey(seq.titleKey)).font(.headline)
                                    Text(seq.steps.map { step in "\(DhikrPreset.preset(step.presetID)?.arabic ?? "") (\(step.count))" }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(MihrabPalette.textSecondary).lineLimit(2)
                                    Text(seq.source).font(.caption2).foregroundStyle(MihrabPalette.textSecondary)
                                }
                                Spacer()
                                if misbaha.mode == .sequence(seq.id) { GlyphView(.trackers, size: 20).foregroundStyle(Theme.accent) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                PageSection("misbaha.adhkar") {
                    ForEach(DhikrPreset.all + customs) { p in
                        Button { misbaha.select(.single(p.id)); onChange(); dismiss() } label: {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(p.arabic).font(FontRegistry.calligraphy(size: 22)).environment(\.layoutDirection, .rightToLeft)
                                    HStack(spacing: 8) {
                                        Text(L10n.t("misbaha.recommended", p.target)).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                                        if let s = p.source { Text(s).font(.caption2).foregroundStyle(MihrabPalette.textSecondary) }
                                    }
                                }
                                Spacer()
                                if misbaha.mode == .single(p.id) { GlyphView(.trackers, size: 20).foregroundStyle(Theme.accent) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { idx in
                        let builtIn = DhikrPreset.all.count
                        let toRemove = idx.filter { $0 >= builtIn }.map { $0 - builtIn }
                        customs.remove(atOffsets: IndexSet(toRemove))
                        TasbeehStore.shared.customPresets = customs
                    }
                    Button { showCustom = true } label: { Label("misbaha.addCustom", systemImage: "plus.circle") }
                }
            }
            .mihrabScreen(.worship)
            .navigationTitle("misbaha.choose")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("common.done") { dismiss() } } }
            .sheet(isPresented: $showCustom) {
                CustomDhikrSheet { p in customs.append(p); TasbeehStore.shared.customPresets = customs }
            }
        }
    }
}

struct CustomDhikrSheet: View {
    var onSave: (DhikrPreset) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var target = 100

    var body: some View {
        NavigationStack {
            List {
                TextField("misbaha.customText", text: $text, axis: .vertical).lineLimit(2...4)
                Stepper(value: $target, in: 1...10_000, step: target < 100 ? 1 : 10) { Text(L10n.t("misbaha.recommended", target)) }
            }
            .navigationTitle("misbaha.addCustom")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") {
                        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(DhikrPreset(id: "custom-\(UUID().uuidString.prefix(8))", arabic: t, target: target, titleKey: "misbaha.custom", source: nil))
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct MisbahaSettingsSheet: View {
    let misbaha: MisbahaModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("misbaha.material") private var material: BeadMaterial = .amber
    @AppStorage("misbaha.sound") private var soundOn = true
    @AppStorage("misbaha.haptics") private var hapticsOn = true
    @AppStorage("misbaha.keepAwake") private var keepAwake = true
    @AppStorage("misbaha.showMeaning") private var showMeaning = true

    var body: some View {
        NavigationStack {
            List {
                PageSection("misbaha.beads") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(BeadMaterial.allCases) { m in
                                Button { material = m } label: {
                                    VStack(spacing: 6) {
                                        MisbahaString(offset: 0.5, material: m, round: 1000)
                                            .frame(width: 92, height: 54)
                                            .clipShape(TileShape(notch: 7))
                                            .background(TileShape(notch: 7).fill(MihrabPalette.night))
                                            .overlay(TileShape(notch: 7).strokeBorder(material == m ? MihrabPalette.gold : .clear, lineWidth: 2))
                                        Text(m.titleKey).font(.caption)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(material == m ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                if misbaha.sequence == nil {
                    PageSection("tasbeeh.target") {
                        Picker("tasbeeh.target", selection: Binding(get: { misbaha.customTarget ?? -1 }, set: { misbaha.setTarget($0 == -1 ? nil : $0) })) {
                            Text(L10n.t("misbaha.recommended", misbaha.preset.target)).tag(-1)
                            ForEach([33, 99, 100, 300, 1000], id: \.self) { Text(TimeText.number($0, settings: SharedStore.shared.settings)).tag($0) }
                            Text("tasbeeh.noTarget").tag(0)
                        }
                    }
                }
                PageSection {
                    Toggle("misbaha.haptics", systemImage: "iphone.radiowaves.left.and.right", isOn: $hapticsOn)
                    Toggle("misbaha.sound", systemImage: "speaker.wave.2", isOn: $soundOn)
                    Toggle("misbaha.keepAwake", systemImage: "sun.max", isOn: $keepAwake)
                    Toggle("misbaha.showMeaning", systemImage: "text.bubble", isOn: $showMeaning)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("misbaha.soundHint")
                        Text("misbaha.widgetHint")
                    }
                }
            }
            .navigationTitle("misbaha.settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("common.done") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}

struct MisbahaStatsSheet: View {
    let misbaha: MisbahaModel
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let week = TasbeehStore.shared.history(days: 14)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        stat(misbaha.todayTotal, "misbaha.today")
                        stat(misbaha.streak, "misbaha.streak")
                        stat(misbaha.lifetime, "misbaha.lifetime")
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(key: "misbaha.last14", systemImage: "chart.bar")
                            Chart(week) { item in
                                BarMark(x: .value("day", item.day, unit: .day), y: .value("count", item.count))
                                    .foregroundStyle(MihrabPalette.goldLeaf)
                            }
                            .chartXAxis { AxisMarks(values: .stride(by: .day, count: 2)) { _ in AxisValueLabel(format: .dateTime.day()) } }
                            .frame(height: 180)
                            .accessibilityLabel(Text("misbaha.last14"))
                        }
                    }
                    Text("misbaha.privacy").font(.footnote).foregroundStyle(MihrabPalette.textSecondary).multilineTextAlignment(.center)
                }
                .padding()
            }
            .mihrabScreen(.worship)
            .navigationTitle("misbaha.stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("common.done") { dismiss() } } }
        }
    }

    private func stat(_ value: Int, _ key: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            Text(TimeText.number(value, settings: model.settings)).font(Theme.display(28)).monospacedDigit()
            Text(key).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(MihrabPalette.surface, in: TileShape(notch: 12))
        .overlay(TileShape(notch: 12).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
        .accessibilityElement(children: .combine)
    }
}
