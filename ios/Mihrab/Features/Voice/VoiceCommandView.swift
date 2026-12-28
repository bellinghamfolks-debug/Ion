import SwiftUI
import SwiftData
import PrayerKit

/// The day in one breath: the date, the next prayer, what was prayed and what is left.
@MainActor
enum DaySummary {
    static func text(settings: SharedSettings, now: Date, context: ModelContext?, tracking: Bool) -> String {
        guard let moment = ScheduleEngine.moment(at: now, settings: settings) else { return L10n.t("intent.noLocation") }
        let zone = moment.timeZone
        var parts = [TimeText.hijri(moment.hijri, settings: settings),
                     L10n.t("day.next", moment.next.localizedName, TimeText.spokenDuration(moment.nextTime.timeIntervalSince(now)))]
        if tracking, let context {
            let tracker = PrayerTracker(context: context, zone: zone)
            let key = DayKey.key(now, zone: zone)
            let entered = Prayer.obligatory.filter { moment.today.time(for: $0) <= now }
            let missing = entered.filter { tracker.status($0, dayKey: key) == nil }
            if !entered.isEmpty {
                parts.append(missing.isEmpty ? L10n.t("day.allLogged")
                             : L10n.t("day.notLogged", missing.map(\.localizedName).joined(separator: L10n.isRightToLeft ? "، " : ", ")))
            }
        }
        if let context {
            let plans = (try? context.fetch(FetchDescriptor<KhatmaPlan>(predicate: #Predicate { $0.completedAt == nil }, sortBy: [SortDescriptor(\.startDate, order: .reverse)]))) ?? []
            if let plan = plans.first {
                let pace = plan.pace(on: now, zone: zone)
                parts.append(pace.leftToday == 0 ? L10n.t("khatma.todayDone") : L10n.t("day.khatmaLeft", pace.leftToday))
            }
        }
        if moment.hijri.isRamadan {
            let fasting = now >= moment.today.fajr && now < moment.today.maghrib
            parts.append(L10n.t(fasting ? "day.iftarAt" : "day.fajrAt",
                                TimeText.time(fasting ? moment.today.maghrib : (now < moment.today.fajr ? moment.today.fajr : moment.tomorrow.fajr), zone: zone, settings: settings)))
        }
        let calendar = settings.hijriCalendar
        if let tomorrow = IslamicOccasions.occasions(on: CivilDate(now, in: zone).adding(days: 1), calendar: calendar).first(where: { $0.kind != .lastTenNights }) {
            parts.append(L10n.t("day.tomorrow", L10n.t("occasion.\(tomorrow.kind.rawValue)")))
        }
        return parts.joined(separator: ". ") + "."
    }
}

/// Carries out a spoken command and returns what to say back.
@MainActor
struct VoiceCommandRunner {
    let model: AppModel
    let router: AppRouter
    let context: ModelContext

    static func parser(store: QuranStore?) -> VoiceCommandParser {
        var names: [Int: [String]] = [:]
        for s in store?.surahs ?? [] { names[s.id] = [s.nameArabic, s.nameTransliterated] }
        return VoiceCommandParser(surahNames: names)
    }

    func run(_ command: VoiceCommand) -> String {
        guard let moment = model.moment else { return L10n.t("intent.noLocation") }
        let zone = model.timeZone, now = Date()
        func open(_ route: Route, _ key: String) -> String { router.push(route); return L10n.t(key) }
        switch command {
        case .timeOf(let p):
            let today = moment.today.time(for: p), passed = today <= now
            let at = passed ? moment.tomorrow.time(for: p) : today
            let time = TimeText.time(today, zone: zone, settings: model.settings)
            return passed ? L10n.t("voice.timePassed", p.localizedName, time, TimeText.time(at, zone: zone, settings: model.settings))
                          : L10n.t("intent.nextPrayer.answer", p.localizedName, time, TimeText.spokenDuration(at.timeIntervalSince(now)))
        case .nextPrayer:
            return L10n.t("intent.nextPrayer.answer", moment.next.localizedName,
                          TimeText.time(moment.nextTime, zone: zone, settings: model.settings), TimeText.spokenDuration(moment.nextTime.timeIntervalSince(now)))
        case .logPrayer(let named):
            // Without a name: the latest prayer whose time has come.
            let entered = Prayer.obligatory.filter { moment.today.time(for: $0) <= now }
            guard let p = named ?? entered.last else { return L10n.t("voice.nothingToLog") }
            guard moment.today.time(for: p) <= now else { return L10n.t("voice.notYet", p.localizedName) }
            PrayerTracker(context: context, zone: zone).set(p, on: now, status: .onTime)
            MisbahaFeedback.shared.done()
            return L10n.t("voice.logged", p.localizedName)
        case .daySummary: return DaySummary.text(settings: model.settings, now: now, context: context, tracking: model.worshipTrackingEnabled)
        case .hijriDate: return TimeText.hijri(moment.hijri, settings: model.settings)
        case .openQibla: return open(.qibla, "qibla.title")
        case .openMisbaha: return open(.tasbeeh, "tasbeeh.title")
        case .openAdhkar(let id): return open(.adhkar(id), "adhkar.\(id)")
        case .openSurah(let n): router.push(.surah(n, ayah: nil)); return surahName(n)
        case .playSurah(let n):
            guard let reciter = model.reciter, let s = model.content.quran?.surahs.first(where: { $0.id == n }) else { return L10n.t("audio.error") }
            router.push(.surah(n, ayah: nil))
            model.audio.play(surah: n, from: 1, to: s.ayahCount, reciter: reciter)
            return ""
        case .continueReading:
            let s = UserDefaults.standard.integer(forKey: "quran.lastSurah"), a = UserDefaults.standard.integer(forKey: "quran.lastAyah")
            router.push(.surah(max(1, s), ayah: a > 0 ? a : nil))
            return surahName(max(1, s))
        case .stopAudio: model.audio.stop(); FullAdhanPlayer.shared.stop(); return L10n.t("voice.stopped")
        case .help: return L10n.t("voice.help")
        }
    }

    private func surahName(_ n: Int) -> String { model.content.quran?.surahs.first { $0.id == n }?.localizedName ?? "" }
}

/// One large button: press, speak, hear the answer.
struct VoiceCommandView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var listener = SpeechListener()
    @State private var heard = ""
    @State private var answer = ""
    @State private var silence: Task<Void, Never>?
    @State private var parser = VoiceCommandParser(surahNames: [:])

    private let examples = ["voice.example.time", "voice.example.log", "voice.example.summary", "voice.example.surah", "voice.example.adhkar", "voice.example.qibla"]

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Button { listener.isListening ? stop() : start() } label: {
                    ZStack {
                        ForEach(0..<3, id: \.self) { i in
                            StarPolygon(points: 8, innerRatio: 0.84)
                                .stroke(MihrabPalette.gold.opacity(listener.isListening ? 0.5 - Double(i) * 0.13 : 0.16), lineWidth: 1.2)
                                .frame(width: 190 + CGFloat(i) * 44, height: 190 + CGFloat(i) * 44)
                                .rotationEffect(.degrees(listener.isListening && !reduceMotion ? 22.5 * Double(i + 1) : 0))
                        }
                        StarPolygon(points: 8, innerRatio: 0.84).fill(listener.isListening ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.surface))
                            .frame(width: 170, height: 170)
                            .shadow(color: MihrabPalette.gold.opacity(0.35), radius: 18, y: 6)
                        Image(systemName: listener.isListening ? "waveform" : "mic.fill").font(.system(size: 54, weight: .medium))
                            .foregroundStyle(listener.isListening ? MihrabPalette.ink : MihrabPalette.goldAdaptive)
                    }
                    .frame(height: 290).frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: listener.isListening)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(listener.isListening ? "voice.stop" : "voice.start"))
                .accessibilityIdentifier("voice.toggle") // l10n-ignore (UI test identifier)

                if !heard.isEmpty { Text(verbatim: "«\(heard)»").font(.title3).multilineTextAlignment(.center).foregroundStyle(MihrabPalette.textSecondary) }
                if !answer.isEmpty { Text(verbatim: answer).font(Theme.display(24)).multilineTextAlignment(.center).foregroundStyle(MihrabPalette.textPrimary) }
                if let problem = listener.problem { ListeningProblemView(problem: problem) }
                ListeningPrivacyNote(language: L10n.speechLanguage)
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(key: "voice.examples", systemImage: "text.quote")
                        ForEach(examples, id: \.self) { key in
                            Button { handle(L10n.t(key)) } label: { Text(LocalizedStringKey(key)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                        }
                        Text("voice.siriHint").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
            }
            .padding()
        }
        .mihrabScreen(.home)
        .navigationTitle("voice.title")
        .trackScreen("voice")
        .onAppear { parser = VoiceCommandRunner.parser(store: model.content.quran) }
        .onDisappear { silence?.cancel(); listener.stop() }
        .accessibilityAction(.magicTap) { listener.isListening ? stop() : start() }
    }

    private func start() {
        heard = ""; answer = ""
        SpeechService.shared.stop()
        let hints = Prayer.allCases.map(\.localizedName) + examples.map { L10n.t($0) } + (model.content.quran?.surahs.map(\.localizedName) ?? [])
        Task {
            // VoiceOver is still saying the button's name; let it finish before the microphone opens.
            if UIAccessibility.isVoiceOverRunning { try? await Task.sleep(for: .milliseconds(900)) }
            await listener.start(language: L10n.speechLanguage, hints: hints) { text, isFinal in
                guard !text.isEmpty else { return }
                heard = text
                silence?.cancel()
                if isFinal { handle(text); return }
                // A second of quiet after the last word means the sentence is over.
                silence = Task {
                    try? await Task.sleep(for: .milliseconds(1100))
                    guard !Task.isCancelled else { return }
                    handle(heard)
                }
            }
            if listener.isListening { MisbahaFeedback.shared.tick() }
        }
    }

    private func stop() {
        silence?.cancel()
        let text = heard
        listener.stop()
        if !text.isEmpty { handle(text) }
    }

    private func handle(_ text: String) {
        silence?.cancel()
        listener.stop()
        heard = text
        if let command = parser.parse(text) {
            AnalyticsService.shared.count("voice_command")
            answer = VoiceCommandRunner(model: model, router: router, context: context).run(command)
        } else { answer = L10n.t("voice.notUnderstood") }
        if !answer.isEmpty { SpeechService.shared.say(answer) }
    }
}
