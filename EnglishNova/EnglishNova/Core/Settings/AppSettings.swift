import Foundation
import Combine

struct SettingsSnapshot: Codable {
    var interfaceLanguage: AppSettings.InterfaceLanguage
    var dailyGoalMinutes: Int
    var speechRate: Double
    var hapticsEnabled: Bool
    var soundEffectsEnabled: Bool
    var serverURLString: String
    var reminderEnabled: Bool
    var reminderHour: Int
    var reminderMinute: Int
    var autoPlayLessonAudio: Bool
    var reduceLearningPressure: Bool
    var accentVariant: AccentVariant
    var adaptiveCoachEnabled: Bool
    var autoSpeakCoachPrompts: Bool
    var showArabicCoachHints: Bool
    var studyMode: StudyMode
    var selectedLearningPathway: LearningPathwayID
    var weeklyTargetDays: Int
    var revealListeningTranscriptAfterAnswer: Bool
    var tutorProvider: TutorProvider
    var autoSpeakTutorReplies: Bool
    var geminiModel: String
    /// Calendar weekdays (1 is Sunday). Missing in older settings: every day, as it was.
    var studyDays: [Int]?
    var reviewDay: Int?
    var weeklyReview: Bool?

    enum CodingKeys: String, CodingKey {
        case interfaceLanguage, dailyGoalMinutes, speechRate, hapticsEnabled, soundEffectsEnabled, serverURLString
        case reminderEnabled, reminderHour, reminderMinute, autoPlayLessonAudio, reduceLearningPressure
        case accentVariant, adaptiveCoachEnabled, autoSpeakCoachPrompts, showArabicCoachHints
        case studyMode, selectedLearningPathway, weeklyTargetDays, revealListeningTranscriptAfterAnswer
        case tutorProvider, autoSpeakTutorReplies, geminiModel
        case studyDays, reviewDay, weeklyReview
    }

    init(
        interfaceLanguage: AppSettings.InterfaceLanguage,
        dailyGoalMinutes: Int,
        speechRate: Double,
        hapticsEnabled: Bool,
        soundEffectsEnabled: Bool,
        serverURLString: String,
        reminderEnabled: Bool,
        reminderHour: Int,
        reminderMinute: Int,
        autoPlayLessonAudio: Bool,
        reduceLearningPressure: Bool,
        accentVariant: AccentVariant,
        adaptiveCoachEnabled: Bool,
        autoSpeakCoachPrompts: Bool,
        showArabicCoachHints: Bool,
        studyMode: StudyMode,
        selectedLearningPathway: LearningPathwayID,
        weeklyTargetDays: Int,
        revealListeningTranscriptAfterAnswer: Bool,
        tutorProvider: TutorProvider,
        autoSpeakTutorReplies: Bool,
        geminiModel: String,
        studyDays: [Int]? = nil,
        reviewDay: Int? = nil,
        weeklyReview: Bool? = nil
    ) {
        self.interfaceLanguage = interfaceLanguage
        self.dailyGoalMinutes = dailyGoalMinutes
        self.speechRate = speechRate
        self.hapticsEnabled = hapticsEnabled
        self.soundEffectsEnabled = soundEffectsEnabled
        self.serverURLString = serverURLString
        self.reminderEnabled = reminderEnabled
        self.reminderHour = reminderHour
        self.reminderMinute = reminderMinute
        self.autoPlayLessonAudio = autoPlayLessonAudio
        self.reduceLearningPressure = reduceLearningPressure
        self.accentVariant = accentVariant
        self.adaptiveCoachEnabled = adaptiveCoachEnabled
        self.autoSpeakCoachPrompts = autoSpeakCoachPrompts
        self.showArabicCoachHints = showArabicCoachHints
        self.studyMode = studyMode
        self.selectedLearningPathway = selectedLearningPathway
        self.weeklyTargetDays = weeklyTargetDays
        self.revealListeningTranscriptAfterAnswer = revealListeningTranscriptAfterAnswer
        self.tutorProvider = tutorProvider
        self.autoSpeakTutorReplies = autoSpeakTutorReplies
        self.geminiModel = geminiModel
        self.studyDays = studyDays
        self.reviewDay = reviewDay
        self.weeklyReview = weeklyReview
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        interfaceLanguage = try container.decodeIfPresent(AppSettings.InterfaceLanguage.self, forKey: .interfaceLanguage) ?? .arabic
        dailyGoalMinutes = try container.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes) ?? 15
        speechRate = try container.decodeIfPresent(Double.self, forKey: .speechRate) ?? 0.45
        hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        soundEffectsEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEffectsEnabled) ?? true
        serverURLString = try container.decodeIfPresent(String.self, forKey: .serverURLString) ?? ""
        reminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        reminderHour = try container.decodeIfPresent(Int.self, forKey: .reminderHour) ?? 19
        reminderMinute = try container.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? 0
        autoPlayLessonAudio = try container.decodeIfPresent(Bool.self, forKey: .autoPlayLessonAudio) ?? false
        reduceLearningPressure = try container.decodeIfPresent(Bool.self, forKey: .reduceLearningPressure) ?? false
        accentVariant = try container.decodeIfPresent(AccentVariant.self, forKey: .accentVariant) ?? .american
        adaptiveCoachEnabled = try container.decodeIfPresent(Bool.self, forKey: .adaptiveCoachEnabled) ?? true
        autoSpeakCoachPrompts = try container.decodeIfPresent(Bool.self, forKey: .autoSpeakCoachPrompts) ?? true
        showArabicCoachHints = try container.decodeIfPresent(Bool.self, forKey: .showArabicCoachHints) ?? true
        studyMode = try container.decodeIfPresent(StudyMode.self, forKey: .studyMode) ?? .balanced
        selectedLearningPathway = try container.decodeIfPresent(LearningPathwayID.self, forKey: .selectedLearningPathway) ?? .foundations
        weeklyTargetDays = min(7, max(2, try container.decodeIfPresent(Int.self, forKey: .weeklyTargetDays) ?? 5))
        revealListeningTranscriptAfterAnswer = try container.decodeIfPresent(Bool.self, forKey: .revealListeningTranscriptAfterAnswer) ?? true
        tutorProvider = try container.decodeIfPresent(TutorProvider.self, forKey: .tutorProvider) ?? .smart
        autoSpeakTutorReplies = try container.decodeIfPresent(Bool.self, forKey: .autoSpeakTutorReplies) ?? true
        let model = (try container.decodeIfPresent(String.self, forKey: .geminiModel) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        geminiModel = model.isEmpty ? "gemini-1.5-flash" : model
        studyDays = try container.decodeIfPresent([Int].self, forKey: .studyDays)
        reviewDay = try container.decodeIfPresent(Int.self, forKey: .reviewDay)
        weeklyReview = try container.decodeIfPresent(Bool.self, forKey: .weeklyReview)
    }
}

@MainActor
final class AppSettings: ObservableObject {
    enum InterfaceLanguage: String, Codable, CaseIterable, Identifiable {
        case arabic = "ar"
        case english = "en"
        var id: String { rawValue }
        var title: String { self == .arabic ? "العربية" : "English" }
    }

    /// Known before the settings are read, so that the first screen already runs in the right direction.
    @Published var interfaceLanguage: InterfaceLanguage = UserDefaults.standard.string(forKey: "ui.language").flatMap(InterfaceLanguage.init) ?? .arabic {
        didSet {
            Localizer.shared.isEnglish = interfaceLanguage == .english
            // Mirror to UserDefaults so Localizer knows the language synchronously
            // at the next launch, before the async settings load completes.
            UserDefaults.standard.set(interfaceLanguage.rawValue, forKey: "ui.language")
            persist()
        }
    }
    @Published var dailyGoalMinutes: Int = 15 { didSet { persist() } }
    @Published var speechRate: Double = 0.45 { didSet { persist() } }
    @Published var hapticsEnabled: Bool = true {
        didSet {
            syncFeedbackEngine()
            persist()
        }
    }
    @Published var soundEffectsEnabled: Bool = true {
        didSet {
            syncFeedbackEngine()
            persist()
        }
    }
    @Published var serverURLString: String = UserDefaults.standard.string(forKey: ServerEndpoint.defaultsKey) ?? "" { didSet { ServerEndpoint.save(serverURLString); persist() } }
    @Published var reminderEnabled = false { didSet { persist() } }
    @Published var reminderHour = 19 { didSet { persist() } }
    @Published var reminderMinute = 0 { didSet { persist() } }
    @Published var autoPlayLessonAudio = false { didSet { persist() } }
    @Published var reduceLearningPressure = false { didSet { persist() } }
    @Published var accentVariant: AccentVariant = .american { didSet { persist() } }
    @Published var adaptiveCoachEnabled = true { didSet { persist() } }
    @Published var autoSpeakCoachPrompts = true { didSet { persist() } }
    @Published var showArabicCoachHints = true { didSet { persist() } }
    @Published var studyMode: StudyMode = .balanced { didSet { persist() } }
    @Published var selectedLearningPathway: LearningPathwayID = .foundations { didSet { persist() } }
    @Published var weeklyTargetDays = 5 { didSet { persist() } }
    /// The days of the week with study in them, chosen by the learner. Nil until chosen: every day.
    @Published private(set) var studyDays: Set<Int>? { didSet { persist() } }
    /// The light day of the week. Nil: a sensible one is chosen.
    @Published var reviewDay: Int? { didSet { persist() } }
    @Published var weeklyReview = true { didSet { persist() } }
    @Published var revealListeningTranscriptAfterAnswer = true { didSet { persist() } }
    @Published var tutorProvider: TutorProvider = .smart { didSet { persist() } }
    @Published var autoSpeakTutorReplies = true { didSet { persist() } }
    @Published var geminiModel = "gemini-1.5-flash" { didSet { persist() } }
    /// Reflects whether a Gemini key exists in the Keychain (the key itself is
    /// never published or written to settings.json).
    @Published private(set) var hasGeminiAPIKey = false

    private let store: FileStore
    private let keychain: KeychainStore
    private let geminiKeyAccount = "gemini.apiKey"
    private let key = "settings.json"
    private var isLoading = false
    private var loading: Task<Void, Never>?

    init(store: FileStore, keychain: KeychainStore = KeychainStore()) {
        self.store = store
        self.keychain = keychain
        self.hasGeminiAPIKey = keychain.exists(geminiKeyAccount)
        syncFeedbackEngine()
        loading = Task { await load() }
    }

    // MARK: - Gemini API key (encrypted, on-device only)

    /// Stores the key in the Keychain. Passing blank clears it.
    func setGeminiAPIKey(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            clearGeminiAPIKey()
            return
        }
        try? keychain.setString(trimmed, for: geminiKeyAccount)
        hasGeminiAPIKey = keychain.exists(geminiKeyAccount)
    }

    func clearGeminiAPIKey() {
        keychain.delete(geminiKeyAccount)
        hasGeminiAPIKey = false
    }

    /// Reads the stored key for use by the tutor router. Returns nil if unset.
    func geminiAPIKey() -> String? {
        guard let value = keychain.string(for: geminiKeyAccount)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    var serverURL: URL? { URL(string: serverURLString.trimmingCharacters(in: .whitespacesAndNewlines)) }

    var effectiveDailyGoalMinutes: Int {
        selectedLearningPathway == .academicIELTS
            ? max(IELTSBandSixEngine.minimumDailyMinutes, dailyGoalMinutes)
            : dailyGoalMinutes
    }

    /// Waits for the saved settings to be read.
    func ready() async { await loading?.value }

    var week: StudyWeek {
        let days = studyDays ?? Set(1...7)
        return StudyWeek(days: days, review: weeklyReview ? (reviewDay ?? StudyWeek.standardReview(days)) : nil)
    }

    func chooseDays(_ days: Set<Int>) {
        let valid = days.intersection(1...7)
        guard !valid.isEmpty else { return }
        studyDays = valid
        weeklyTargetDays = max(2, valid.count)
        if let reviewDay, valid.count < 5, !valid.contains(reviewDay) { self.reviewDay = nil }
    }

    func selectLearningPathway(_ pathway: LearningPathwayID) {
        selectedLearningPathway = pathway
        guard pathway == .academicIELTS else { return }
        dailyGoalMinutes = max(IELTSBandSixEngine.minimumDailyMinutes, dailyGoalMinutes)
        weeklyTargetDays = max(6, weeklyTargetDays)
        if let studyDays, studyDays.count < 6 { chooseDays(StudyWeek.standardDays(6)) }
        studyMode = .exam
        reduceLearningPressure = false
    }

    var reminderDate: Date {
        Calendar.current.date(from: DateComponents(hour: reminderHour, minute: reminderMinute)) ?? .now
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        guard let snapshot: SettingsSnapshot = try? await store.read(SettingsSnapshot.self, from: key) else { return }
        apply(snapshot)
    }

    func exportSnapshot() -> SettingsSnapshot {
        SettingsSnapshot(
            interfaceLanguage: interfaceLanguage,
            dailyGoalMinutes: dailyGoalMinutes,
            speechRate: speechRate,
            hapticsEnabled: hapticsEnabled,
            soundEffectsEnabled: soundEffectsEnabled,
            serverURLString: serverURLString,
            reminderEnabled: reminderEnabled,
            reminderHour: reminderHour,
            reminderMinute: reminderMinute,
            autoPlayLessonAudio: autoPlayLessonAudio,
            reduceLearningPressure: reduceLearningPressure,
            accentVariant: accentVariant,
            adaptiveCoachEnabled: adaptiveCoachEnabled,
            autoSpeakCoachPrompts: autoSpeakCoachPrompts,
            showArabicCoachHints: showArabicCoachHints,
            studyMode: studyMode,
            selectedLearningPathway: selectedLearningPathway,
            weeklyTargetDays: weeklyTargetDays,
            revealListeningTranscriptAfterAnswer: revealListeningTranscriptAfterAnswer,
            tutorProvider: tutorProvider,
            autoSpeakTutorReplies: autoSpeakTutorReplies,
            geminiModel: geminiModel,
            studyDays: studyDays?.sorted(),
            reviewDay: reviewDay,
            weeklyReview: weeklyReview
        )
    }

    func importSnapshot(_ snapshot: SettingsSnapshot) async {
        isLoading = true
        apply(snapshot)
        isLoading = false
        persist()
    }

    private func apply(_ snapshot: SettingsSnapshot) {
        interfaceLanguage = snapshot.interfaceLanguage
        dailyGoalMinutes = min(240, max(5, snapshot.dailyGoalMinutes))
        speechRate = min(0.58, max(0.30, snapshot.speechRate))
        hapticsEnabled = snapshot.hapticsEnabled
        soundEffectsEnabled = snapshot.soundEffectsEnabled
        serverURLString = Self.sanitizedServerURL(snapshot.serverURLString)
        reminderEnabled = snapshot.reminderEnabled
        reminderHour = min(23, max(0, snapshot.reminderHour))
        reminderMinute = min(59, max(0, snapshot.reminderMinute))
        autoPlayLessonAudio = snapshot.autoPlayLessonAudio
        reduceLearningPressure = snapshot.reduceLearningPressure
        accentVariant = snapshot.accentVariant
        adaptiveCoachEnabled = snapshot.adaptiveCoachEnabled
        autoSpeakCoachPrompts = snapshot.autoSpeakCoachPrompts
        showArabicCoachHints = snapshot.showArabicCoachHints
        studyMode = snapshot.studyMode
        selectedLearningPathway = snapshot.selectedLearningPathway
        weeklyTargetDays = min(7, max(2, snapshot.weeklyTargetDays))
        let days = Set(snapshot.studyDays ?? []).intersection(1...7)
        studyDays = days.isEmpty ? nil : days
        reviewDay = snapshot.reviewDay.flatMap { (1...7).contains($0) ? $0 : nil }
        weeklyReview = snapshot.weeklyReview ?? true
        if selectedLearningPathway == .academicIELTS {
            dailyGoalMinutes = max(IELTSBandSixEngine.minimumDailyMinutes, dailyGoalMinutes)
            weeklyTargetDays = max(6, weeklyTargetDays)
            studyMode = .exam
            reduceLearningPressure = false
        }
        revealListeningTranscriptAfterAnswer = snapshot.revealListeningTranscriptAfterAnswer
        tutorProvider = snapshot.tutorProvider
        autoSpeakTutorReplies = snapshot.autoSpeakTutorReplies
        let model = snapshot.geminiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        geminiModel = model.isEmpty ? "gemini-1.5-flash" : model
        syncFeedbackEngine()
    }

    private static func sanitizedServerURL(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https", url.host != nil else { return "" }
        return trimmed
    }

    private func syncFeedbackEngine() {
        FeedbackSoundEngine.shared.configure(
            soundEffectsEnabled: soundEffectsEnabled,
            hapticsEnabled: hapticsEnabled
        )
    }

    private func persist() {
        guard !isLoading else { return }
        let snapshot = exportSnapshot()
        Task { try? await store.write(snapshot, to: key) }
    }
}
