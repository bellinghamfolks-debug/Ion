import Foundation
import Combine

@MainActor
final class AppContainer: ObservableObject {
    let settings: AppSettings
    let session: UserSession
    let courseRepository: CourseRepositoryProtocol
    let progressRepository: ProgressRepositoryProtocol
    let vocabularyRepository: VocabularyRepositoryProtocol
    let learningMemoryRepository: LearningMemoryRepositoryProtocol
    let tutorRepository: TutorRepositoryProtocol
    let conversationRepository: ConversationRepositoryProtocol
    let voiceCoachRepository: VoiceCoachRepositoryProtocol
    let speechService: SpeechService
    let textToSpeech: TextToSpeechService
    let networkMonitor: NetworkMonitor
    let contentUpdateService: ContentUpdateService
    let audioPackService: AudioPackService
    let reminderService: StudyReminderService
    let backupService: BackupService
    let accountService: AccountService
    let progressSyncService: ProgressSyncService

    init(
        settings: AppSettings,
        session: UserSession,
        courseRepository: CourseRepositoryProtocol,
        progressRepository: ProgressRepositoryProtocol,
        vocabularyRepository: VocabularyRepositoryProtocol,
        learningMemoryRepository: LearningMemoryRepositoryProtocol,
        tutorRepository: TutorRepositoryProtocol,
        conversationRepository: ConversationRepositoryProtocol,
        voiceCoachRepository: VoiceCoachRepositoryProtocol,
        speechService: SpeechService,
        textToSpeech: TextToSpeechService,
        networkMonitor: NetworkMonitor,
        contentUpdateService: ContentUpdateService,
        audioPackService: AudioPackService,
        reminderService: StudyReminderService,
        backupService: BackupService,
        accountService: AccountService,
        progressSyncService: ProgressSyncService
    ) {
        self.settings = settings
        self.session = session
        self.courseRepository = courseRepository
        self.progressRepository = progressRepository
        self.vocabularyRepository = vocabularyRepository
        self.learningMemoryRepository = learningMemoryRepository
        self.tutorRepository = tutorRepository
        self.conversationRepository = conversationRepository
        self.voiceCoachRepository = voiceCoachRepository
        self.speechService = speechService
        self.textToSpeech = textToSpeech
        self.networkMonitor = networkMonitor
        self.contentUpdateService = contentUpdateService
        self.audioPackService = audioPackService
        self.reminderService = reminderService
        self.backupService = backupService
        self.accountService = accountService
        self.progressSyncService = progressSyncService
    }

    static func live() -> AppContainer {
        let store = FileStore()
        let settings = AppSettings(store: store)
        let session = UserSession(store: store)
        session.settings = settings
        let progress = ProgressRepository(store: store)
        ContentFiles.report = { name, error in
            DiagnosticsCenter.shared.log("library", "ملف محتوى لا يُقرأ", ["file": name, "error": String(describing: error).prefix(300).description])
        }
        let vocabulary = VocabularyRepository(store: store)
        let memory = LearningMemoryRepository(store: store)
        let client = APIClient(configuration: .init(baseURL: settings.serverURL))
        let speech = SpeechService()
        let textToSpeech = TextToSpeechService()
        let backup = BackupService(
            session: session,
            settings: settings,
            progressRepository: progress,
            vocabularyRepository: vocabulary,
            learningMemoryRepository: memory
        )
        let account = AccountService()
        let progressSync = ProgressSyncService(account: account, backup: backup)
        return AppContainer(
            settings: settings,
            session: session,
            courseRepository: CourseRepository(loader: BundledContentLoader()),
            progressRepository: progress,
            vocabularyRepository: vocabulary,
            learningMemoryRepository: memory,
            tutorRepository: RoutingTutorRepository(
                remote: RemoteTutorClient(apiClient: client),
                local: LocalTutorEngine(),
                settings: settings
            ),
            conversationRepository: ConversationRepository(store: store),
            voiceCoachRepository: HybridVoiceCoachRepository(
                remote: RemoteVoiceCoachClient(apiClient: client),
                local: LocalVoiceCoachEngine()
            ),
            speechService: speech,
            textToSpeech: textToSpeech,
            networkMonitor: NetworkMonitor(),
            contentUpdateService: ContentUpdateService(apiClient: client),
            audioPackService: AudioPackService(apiClient: client, store: store),
            reminderService: StudyReminderService(),
            backupService: backup,
            accountService: account,
            progressSyncService: progressSync
        )
    }
}
