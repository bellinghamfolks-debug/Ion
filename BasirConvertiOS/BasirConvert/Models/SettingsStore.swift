import Foundation
import Combine

enum BundledServerConfiguration {
    static func current(bundle: Bundle = .main) -> ServerConfiguration {
        ServerConfiguration(
            baseURL: bundle.object(forInfoDictionaryKey: "BasirServerURL") as? String ?? "",
            clientToken: bundle.object(forInfoDictionaryKey: "BasirClientToken") as? String ?? ""
        )
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    private enum Key {
        static let outputMode = "convert_output_mode"
        static let embedVisuals = "convert_embed_visuals"
        static let includeMath = "convert_include_math"
        static let preserveSymbols = "convert_preserve_symbols"
        static let targetLanguage = "translate_target_language"
        static let pdfQuality = "pdf_quality"
        static let optimizePDF = "pdf_optimize_lossless"
        static let pageSelection = "pdf_page_selection"
        static let includeSpeakerNotes = "include_speaker_notes"
        static let includeHiddenSlides = "include_hidden_slides"
        static let preserveLinks = "preserve_links"
        static let wifiOnly = "network_wifi_only"
        static let allowLowData = "network_allow_low_data"
        static let automaticResume = "jobs_automatic_resume"
        static let soundTheme = "operation_sound_theme"
        static let notificationsEnabled = "completion_notifications"
        static let skipBlankPages = "skip_blank_pages"
        static let preferPDFText = "prefer_pdf_text_layer"
        static let concurrentPages = "concurrent_pdf_pages"
        static let rotationCorrection = "pdf_rotation_correction"
        static let preferredModel = "ai_preferred_model"
        static let includeSummary = "convert_include_summary"
        static let pdfReading = "pdf_reading_mode"
        static let translation = "translation_preferences"
        static let summaryLanguage = "summary_language"
        static let appearance = "interface_appearance"
        static let highContrast = "interface_high_contrast"
        static let appLock = "privacy_app_lock"
        static let deleteServerCopy = "privacy_delete_server_copy"
    }

    private let bundledConfiguration: ServerConfiguration
    private let defaults: UserDefaults

    /// Appearance options take effect and persist immediately.
    @Published var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }
    @Published var highContrast: Bool {
        didSet { defaults.set(highContrast, forKey: Key.highContrast) }
    }
    /// Ask for Face ID, Touch ID or the passcode when Basir opens.
    @Published var appLock: Bool {
        didSet { defaults.set(appLock, forKey: Key.appLock) }
    }
    /// Remove the server copy as soon as the verified result is on the phone.
    @Published var deleteServerCopy: Bool {
        didSet { defaults.set(deleteServerCopy, forKey: Key.deleteServerCopy) }
    }

    @Published var collectionEnabled: Bool {
        didSet { defaults.set(collectionEnabled, forKey: AppActivity.enabledKey); if !collectionEnabled { AppActivity.discardPending() } }
    }
    @Published var collectionMetadataOnly: Bool {
        didSet { defaults.set(collectionMetadataOnly, forKey: AppActivity.metadataKey) }
    }
    @Published var outputMode: OutputMode
    @Published var embedVisuals: Bool
    @Published var includeMath: Bool
    @Published var preserveSymbols: Bool
    @Published var targetLanguageCode: String
    @Published var optimizePDF: Bool
    @Published var pdfQuality: PDFQuality
    @Published var pageSelection: String
    @Published var includeSpeakerNotes: Bool
    @Published var includeHiddenSlides: Bool
    @Published var preserveLinks: Bool
    @Published var wifiOnly: Bool
    @Published var allowLowData: Bool
    @Published var automaticResume: Bool
    @Published var soundTheme: SoundTheme
    @Published var notificationsEnabled: Bool
    @Published var skipBlankPages: Bool
    @Published var preferPDFText: Bool
    @Published var concurrentPages: Int
    @Published var rotationCorrection: Int
    @Published var preferredModel: AIModelChoice
    /// Put a summary at the start of every converted file (ت17).
    @Published var includeSummary: Bool
    /// How PDFs are read: every page by AI (the default), or hybrid.
    @Published var pdfReading: PDFReadingMode
    /// How translations are written (Settings › Translation).
    @Published var translation: TranslationPreferences

    init(
        defaults: UserDefaults = .standard,
        configuration: ServerConfiguration = BundledServerConfiguration.current()
    ) {
        bundledConfiguration = configuration
        self.defaults = defaults
        collectionEnabled = defaults.object(forKey: AppActivity.enabledKey) as? Bool ?? true
        collectionMetadataOnly = defaults.object(forKey: AppActivity.metadataKey) as? Bool ?? false
        appearance = AppAppearance(rawValue: defaults.string(forKey: Key.appearance) ?? "system") ?? .system
        highContrast = defaults.bool(forKey: Key.highContrast)
        appLock = defaults.bool(forKey: Key.appLock)
        deleteServerCopy = defaults.object(forKey: Key.deleteServerCopy) == nil
            ? true : defaults.bool(forKey: Key.deleteServerCopy)
        outputMode = OutputMode(rawValue: defaults.string(forKey: Key.outputMode) ?? "full") ?? .full
        embedVisuals = defaults.object(forKey: Key.embedVisuals) == nil
            ? true : defaults.bool(forKey: Key.embedVisuals)
        includeMath = defaults.bool(forKey: Key.includeMath)
        preserveSymbols = defaults.object(forKey: Key.preserveSymbols) == nil
            ? true : defaults.bool(forKey: Key.preserveSymbols)
        targetLanguageCode = defaults.string(forKey: Key.targetLanguage) ?? "en"
        optimizePDF = defaults.bool(forKey: Key.optimizePDF)
        pdfQuality = PDFQuality(rawValue: defaults.string(forKey: Key.pdfQuality) ?? "balanced") ?? .balanced
        pageSelection = defaults.string(forKey: Key.pageSelection) ?? ""
        includeSpeakerNotes = defaults.object(forKey: Key.includeSpeakerNotes) == nil
            ? true : defaults.bool(forKey: Key.includeSpeakerNotes)
        includeHiddenSlides = defaults.bool(forKey: Key.includeHiddenSlides)
        preserveLinks = defaults.object(forKey: Key.preserveLinks) == nil
            ? true : defaults.bool(forKey: Key.preserveLinks)
        wifiOnly = defaults.bool(forKey: Key.wifiOnly)
        allowLowData = defaults.bool(forKey: Key.allowLowData)
        automaticResume = defaults.object(forKey: Key.automaticResume) == nil
            ? true : defaults.bool(forKey: Key.automaticResume)
        soundTheme = SoundTheme(rawValue: defaults.string(forKey: Key.soundTheme) ?? "gentle") ?? .gentle
        notificationsEnabled = defaults.object(forKey: Key.notificationsEnabled) == nil
            ? true : defaults.bool(forKey: Key.notificationsEnabled)
        skipBlankPages = defaults.object(forKey: Key.skipBlankPages) == nil
            ? true : defaults.bool(forKey: Key.skipBlankPages)
        preferPDFText = defaults.object(forKey: Key.preferPDFText) == nil
            ? true : defaults.bool(forKey: Key.preferPDFText)
        concurrentPages = max(1, min(3, defaults.object(forKey: Key.concurrentPages) == nil
                                    ? 3 : defaults.integer(forKey: Key.concurrentPages)))
        let savedRotation = defaults.integer(forKey: Key.rotationCorrection)
        rotationCorrection = [0, 90, 180, 270].contains(savedRotation) ? savedRotation : 0

        includeSummary = defaults.bool(forKey: Key.includeSummary)
        pdfReading = PDFReadingMode(rawValue: defaults.string(forKey: Key.pdfReading) ?? "") ?? .full
        translation = defaults.data(forKey: Key.translation)
            .flatMap { try? JSONDecoder().decode(TranslationPreferences.self, from: $0) } ?? .standard
        // A model name stored by an earlier build becomes Automatic.
        let stored = defaults.string(forKey: Key.preferredModel) ?? "auto"
        let storedModel = AIModelChoice(rawValue: stored) ?? .automatic
        preferredModel = storedModel
        if stored != storedModel.rawValue {
            defaults.set(storedModel.rawValue, forKey: Key.preferredModel)
        }
    }

    var targetLanguage: SupportedLanguage {
        SupportedLanguage.language(code: targetLanguageCode)
    }

    var configuration: ServerConfiguration { bundledConfiguration }
    var isConfigured: Bool { bundledConfiguration.isConfigured }

    /// Settings switches kept outside this store, with their recommended values.
    static let recommendedAppSwitches: [String: Bool] = [
        "prefer_compact_result": true,
        "keep_screen_awake_download": true,
        "announce_download_progress": true,
        "progress_announcements": true,
        "share_starts_conversion": true,
    ]

    /// "Reset to recommended settings": conversion, network, sound and
    /// notification choices go back to Basir's defaults. Language, look,
    /// app lock, privacy and translation choices are kept.
    func resetToRecommended() {
        let suite = "basir.recommended.\(UUID().uuidString)"
        guard let empty = UserDefaults(suiteName: suite) else { return }
        defer { empty.removePersistentDomain(forName: suite) }
        let recommended = SettingsStore(defaults: empty, configuration: bundledConfiguration)
        outputMode = recommended.outputMode
        embedVisuals = recommended.embedVisuals
        includeMath = recommended.includeMath
        preserveSymbols = recommended.preserveSymbols
        optimizePDF = recommended.optimizePDF
        pdfQuality = recommended.pdfQuality
        pageSelection = recommended.pageSelection
        includeSpeakerNotes = recommended.includeSpeakerNotes
        includeHiddenSlides = recommended.includeHiddenSlides
        preserveLinks = recommended.preserveLinks
        wifiOnly = recommended.wifiOnly
        allowLowData = recommended.allowLowData
        automaticResume = recommended.automaticResume
        soundTheme = recommended.soundTheme
        notificationsEnabled = recommended.notificationsEnabled
        skipBlankPages = recommended.skipBlankPages
        preferPDFText = recommended.preferPDFText
        concurrentPages = recommended.concurrentPages
        rotationCorrection = recommended.rotationCorrection
        preferredModel = recommended.preferredModel
        includeSummary = recommended.includeSummary
        pdfReading = recommended.pdfReading
        for (key, value) in Self.recommendedAppSwitches { defaults.set(value, forKey: key) }
        defaults.set(0, forKey: "task_history_days")
        save(defaults: defaults)
    }

    func save(defaults: UserDefaults = .standard) {
        defaults.set(outputMode.rawValue, forKey: Key.outputMode)
        defaults.set(embedVisuals, forKey: Key.embedVisuals)
        defaults.set(includeMath, forKey: Key.includeMath)
        defaults.set(preserveSymbols, forKey: Key.preserveSymbols)
        defaults.set(targetLanguageCode, forKey: Key.targetLanguage)
        defaults.set(pdfQuality.rawValue, forKey: Key.pdfQuality)
        defaults.set(optimizePDF, forKey: Key.optimizePDF)
        defaults.set(pageSelection.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Key.pageSelection)
        defaults.set(includeSpeakerNotes, forKey: Key.includeSpeakerNotes)
        defaults.set(includeHiddenSlides, forKey: Key.includeHiddenSlides)
        defaults.set(preserveLinks, forKey: Key.preserveLinks)
        defaults.set(wifiOnly, forKey: Key.wifiOnly)
        defaults.set(allowLowData, forKey: Key.allowLowData)
        defaults.set(automaticResume, forKey: Key.automaticResume)
        defaults.set(soundTheme.rawValue, forKey: Key.soundTheme)
        defaults.set(notificationsEnabled, forKey: Key.notificationsEnabled)
        defaults.set(skipBlankPages, forKey: Key.skipBlankPages)
        defaults.set(preferPDFText, forKey: Key.preferPDFText)
        defaults.set(max(1, min(3, concurrentPages)), forKey: Key.concurrentPages)
        defaults.set(rotationCorrection, forKey: Key.rotationCorrection)
        defaults.set(preferredModel.serverModelID, forKey: Key.preferredModel)
        defaults.set(includeSummary, forKey: Key.includeSummary)
        defaults.set(pdfReading.rawValue, forKey: Key.pdfReading)
        defaults.set(try? JSONEncoder().encode(translation), forKey: Key.translation)
    }
}
